"""PreToolUse 门禁钩子：在写盘、导出构建或执行高危命令前进行物理拦截与权限确认."""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

from gate_rules import (
    normalize_rel_path,
    normalize_server_rel_path,
    validate_file_change,
)

REPO_ROOT = Path(__file__).resolve().parent.parent.parent

# 灾难性不可逆命令黑名单（直接 deny）
HARD_DENY_CMD_PATTERNS = (
    (
        "严禁执行 `git reset --hard` 抹除工作区未提交修改",
        re.compile(r"\bgit\b[^\n;|&]*\breset\b[^\n;|&]*--hard\b", re.IGNORECASE),
    ),
    (
        "严禁执行 `git clean -f` 清空未跟踪文件",
        re.compile(r"\bgit\b[^\n;|&]*\bclean\b[^\n;|&]*-[a-zA-Z]*f", re.IGNORECASE),
    ),
    (
        "严禁执行全量 `git checkout -- .` / `git restore .` 回滚工作区改动",
        re.compile(
            r"\bgit\b[^\n;|&]*\b(?:checkout\s+--|restore)\s+(?:\.|Assets|Addons|Modules|src)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "严禁执行强制推送 `git push --force`",
        re.compile(
            r"\bgit\b[^\n;|&]*\bpush\b[^\n;|&]*(?:--force\b|-f\b)", re.IGNORECASE
        ),
    ),
    (
        "严禁递归删除核心源码或文档目录（Assets / Addons / Modules / docs / tests / tools / src）",
        re.compile(
            r"(?:\brm\s+-[rfRF]+\b|\bRemove-Item\b[^\n;|&]*-Recurse\b|\b(?:rd|rmdir)\s+/s\b)[^\n;|&]*\b(?:Assets|Addons|Modules|docs|tests|tools|XunHuanServer)\b",
            re.IGNORECASE,
        ),
    ),
)

# 导出打包命令匹配（提炼自独立审查 P3-6：把 tools/CheckReleaseConfig.py 焊死在导出前）
GODOT_EXPORT_RELEASE_CMD_RE = re.compile(
    r"\bGodot[^\n;|&]*--export-(?:release|pack)\b", re.IGNORECASE
)
GODOT_TRIM_PRESET_EXPORT_RE = re.compile(
    r"--export-(?:release|debug|pack)\s+[\"'][^\"']*(?:2d-trim|web_2d_trim)",
    re.IGNORECASE,
)

# 需人工确认的敏感命令（返回 ask）
ASK_CMD_PATTERNS = (
    (
        "即将执行 Git 提交/推送或删分支操作，请确认范围无误。",
        re.compile(
            r"\bgit\b[^\n;|&]*\b(?:commit|push|branch\s+-D)\b", re.IGNORECASE
        ),
    ),
)

RENAME_GD_CMD_RE = re.compile(
    r"\b(?:git\s+mv|Move-Item|Rename-Item|ren|mv)\b[^\n;|&]*\.(?:gd|tscn)\b",
    re.IGNORECASE,
)


def emit(decision: str, reason: str = "") -> None:
    payload: dict[str, str] = {"decision": decision}
    if reason:
        payload["reason"] = reason
    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.flush()


def is_godot_gui_editor_running() -> bool:
    """检测是否有非 console 无头模式的 Godot 编辑器 GUI 正在运行."""
    try:
        proc = subprocess.run(
            ["tasklist", "/FO", "CSV", "/NH"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="ignore",
            timeout=3,
            check=False,
        )
        for line in proc.stdout.splitlines():
            low = line.lower()
            if "godot" in low and ".exe" in low and "console" not in low:
                return True
    except Exception:
        pass
    return False


def run_release_config_gate() -> tuple[bool, str]:
    """在执行正式导出打包前自动运行 tools/CheckReleaseConfig.py."""
    checker = REPO_ROOT / "tools" / "CheckReleaseConfig.py"
    if not checker.is_file():
        return True, ""
    try:
        proc = subprocess.run(
            [sys.executable, str(checker), "--root", str(REPO_ROOT)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
            check=False,
        )
    except Exception as exc:
        return False, f"运行 CheckReleaseConfig.py 异常：{exc}"
    if proc.returncode == 0:
        return True, ""
    out = (proc.stdout + "\n" + proc.stderr).strip()
    lines = out.splitlines()[:12]
    return False, "\n".join(lines)


def simulate_edit(
    target_path: Path, args: dict
) -> tuple[str | None, str | None, str | None]:
    """模拟 write_file / edit_file 写入后的完整文本."""
    old_text: str | None = None
    if target_path.is_file():
        try:
            old_text = target_path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeDecodeError):
            return None, None, None

    if "Content" in args and isinstance(args.get("Content"), str):
        content = args["Content"]
        if args.get("Append") is True and old_text is not None:
            return old_text, old_text + content, None
        return old_text, content, None

    if old_text is None:
        return None, None, None

    updated = old_text
    edits = args.get("Edits")
    if isinstance(edits, list) and edits:
        for item in edits:
            if not isinstance(item, dict):
                continue
            t = item.get("Target")
            r = item.get("Replacement")
            if isinstance(t, str) and isinstance(r, str) and t in updated:
                updated = updated.replace(t, r)
        return old_text, updated, None

    target = args.get("Target")
    replacement = args.get("Replacement")
    if isinstance(target, str) and isinstance(replacement, str):
        if target in updated:
            updated = updated.replace(target, replacement)
        return old_text, updated, None

    return old_text, None, None


def handle_command(cmd_line: str) -> None:
    for reason, pat in HARD_DENY_CMD_PATTERNS:
        if pat.search(cmd_line):
            emit("deny", f"【边界门禁拦截】{reason}")
            return

    if GODOT_TRIM_PRESET_EXPORT_RE.search(cmd_line):
        emit(
            "deny",
            "【导出门禁拦截】禁止使用 `web_2d_trim / 2d-trim` 预设导出真机或发布包（该模板剥离字体渲染会导致手机文字全部乱码），请改用 `tt-minigame-web`（preset.0）。",
        )
        return

    # [独立审查 P3-6] 正式导出前强制跑通 CheckReleaseConfig.py
    if GODOT_EXPORT_RELEASE_CMD_RE.search(cmd_line):
        ok, report = run_release_config_gate()
        if not ok:
            emit(
                "deny",
                f"【发布配置门禁未通过（P3-6）】检测到开发态 Mock / localhost / 临时隧道域名残留，已阻止导出正式包：\n{report}",
            )
            return

    if RENAME_GD_CMD_RE.search(cmd_line) and is_godot_gui_editor_running():
        emit(
            "ask",
            "检测到 Godot 编辑器正在后台打开：此时移动或重命名 .gd / .tscn 可能导致编辑器回写冲掉 .uid 引用，建议先关闭编辑器或确认继续。",
        )
        return

    for reason, pat in ASK_CMD_PATTERNS:
        if pat.search(cmd_line):
            emit("ask", reason)
            return

    emit("allow")


def handle_file_mutation(args: dict) -> None:
    raw_path = args.get("Path") or args.get("TargetFile")
    if not isinstance(raw_path, str) or not raw_path.strip():
        emit("allow")
        return

    target_path = Path(raw_path)
    if not target_path.is_absolute():
        target_path = (REPO_ROOT / target_path).resolve()

    rel = normalize_rel_path(target_path, REPO_ROOT)
    srv_rel = normalize_server_rel_path(target_path)
    if rel is None and srv_rel is None:
        emit("allow")
        return

    old_text, new_text, _ = simulate_edit(target_path, args)
    if new_text is not None:
        violations = validate_file_change(target_path, new_text, old_text, REPO_ROOT)
        if violations:
            detail = "\n".join(f"  - {v}" for v in violations[:8])
            emit(
                "deny",
                f"【代码与架构门禁未通过】写入被拒绝，请修正以下问题后重试：\n{detail}",
            )
            return

    if rel in ("project.godot", "export_presets.cfg"):
        emit(
            "ask",
            f"正在修改核心引擎/导出配置文件 `{rel}`，请确认该配置变更已获授权。",
        )
        return

    emit("allow")


def main() -> None:
    raw = sys.stdin.buffer.read().decode("utf-8-sig", errors="replace").strip()
    if not raw:
        emit("allow")
        return
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError:
        emit("allow")
        return

    tool_call = payload.get("toolCall") or {}
    args = tool_call.get("args") or {}
    if not isinstance(args, dict):
        emit("allow")
        return

    if isinstance(args.get("CommandLine"), str):
        handle_command(args["CommandLine"])
        return

    if "Path" in args or "TargetFile" in args:
        handle_file_mutation(args)
        return

    emit("allow")


if __name__ == "__main__":
    main()
