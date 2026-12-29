"""Stop 收工总检钩子：对客户端与服务端本轮触碰文件执行磁盘复核、无头语法/编译校验与测试闭环核查."""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

from gate_rules import SERVER_REPO_ROOT, validate_disk_file

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
GODOT_CONSOLE_CANDIDATES = (
    Path(r"C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe"),
    Path(r"C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64.exe"),
)


def emit(decision: str, reason: str = "") -> None:
    payload: dict[str, str] = {"decision": decision}
    if reason:
        payload["reason"] = reason
    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.flush()


def find_godot_binary() -> Path | None:
    for cand in GODOT_CONSOLE_CANDIDATES:
        if cand.is_file():
            return cand
    return None


def state_file_path(payload: dict) -> Path | None:
    art_dir = payload.get("artifactDirectoryPath")
    if isinstance(art_dir, str) and art_dir.strip():
        return Path(art_dir) / "scratch" / ".gate_turn_state.json"
    return REPO_ROOT / "Temp" / ".agent_gate" / ".gate_turn_state.json"


def clear_state(path: Path | None) -> None:
    if path is not None and path.is_file():
        try:
            path.unlink()
        except OSError:
            pass


def run_godot_compile_check(godot_bin: Path, rel_paths: list[str]) -> list[str]:
    """调用 tools/VerifyChangedAssets.gd 在完整 Autoload 环境下校验脚本和场景可无错编译加载."""
    verifier = REPO_ROOT / "tools" / "VerifyChangedAssets.gd"
    if not verifier.is_file() or not rel_paths:
        return []

    res_args = [f"res://{p}" for p in rel_paths]
    cmd = [
        str(godot_bin),
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        "tools/VerifyChangedAssets.gd",
        "--",
        *res_args,
    ]
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=22,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return ["Godot 无头编译门禁执行超时（>22s），请手动检查是否存在启动死循环。"]
    except OSError as exc:
        return [f"无法启动 Godot 无头校验：{exc}"]

    if proc.returncode == 0:
        return []

    combined = (proc.stdout + "\n" + proc.stderr).splitlines()
    err_lines = [
        line.strip()
        for line in combined
        if (
            "SCRIPT ERROR" in line
            or "Parse Error" in line
            or "Compile Error" in line
            or "ERROR:" in line
            or "[VERIFY_ASSET] FAIL" in line
        )
    ]
    if not err_lines:
        err_lines = [line.strip() for line in combined[-10:] if line.strip()]
    return err_lines[:10]


def run_node_syntax_check(srv_rel_paths: list[str]) -> list[str]:
    """对修改过的 XunHuanServer JS 文件执行 node --check 语法校验."""
    node_bin = shutil.which("node")
    if not node_bin or not SERVER_REPO_ROOT.is_dir():
        return []
    errors: list[str] = []
    for rel in srv_rel_paths:
        full = SERVER_REPO_ROOT / rel
        if not full.is_file() or not rel.endswith((".js", ".mjs")):
            continue
        try:
            proc = subprocess.run(
                [node_bin, "--check", str(full)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=8,
                check=False,
            )
            if proc.returncode != 0:
                msg = (proc.stderr or proc.stdout).strip().splitlines()
                summary = " | ".join(line.strip() for line in msg[:3])
                errors.append(f"[XunHuanServer] Node 语法错误 {rel}: {summary}")
        except Exception as exc:
            errors.append(f"[XunHuanServer] 无法校验 {rel}: {exc}")
    return errors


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

    if payload.get("terminationReason") != "NO_TOOL_CALL":
        emit("allow")
        return

    exec_num = int(payload.get("executionNum") or 0)
    continuation_active = bool(payload.get("continuationActive"))
    if exec_num >= 2:
        clear_state(state_file_path(payload))
        emit("allow")
        return

    st_path = state_file_path(payload)
    if st_path is None or not st_path.is_file():
        emit("allow")
        return

    try:
        state = json.loads(st_path.read_text(encoding="utf-8-sig"))
    except (OSError, json.JSONDecodeError):
        emit("allow")
        return

    conv_id = str(payload.get("conversationId") or "default")
    if not isinstance(state, dict) or state.get("conversationId") != conv_id:
        emit("allow")
        return

    touched: list[str] = [
        p for p in state.get("touchedFiles", []) if isinstance(p, str)
    ]
    srv_touched: list[str] = [
        p for p in state.get("touchedServerFiles", []) if isinstance(p, str)
    ]
    if not touched and not srv_touched:
        clear_state(st_path)
        emit("allow")
        return

    issues: list[str] = []

    # 1. 客户端与服务端磁盘文件静态规范复核
    for rel in touched:
        full = REPO_ROOT / rel
        if full.is_file():
            issues.extend(validate_disk_file(full, REPO_ROOT))
    for srel in srv_touched:
        sfull = SERVER_REPO_ROOT / srel
        if sfull.is_file():
            issues.extend(validate_disk_file(sfull, REPO_ROOT))

    # 2. Godot 4.5.2 无头真实编译装载门禁
    compile_targets = [
        rel
        for rel in touched
        if (rel.startswith("Assets/") or rel.startswith("Addons/"))
        and (rel.endswith(".gd") or rel.endswith(".tscn"))
        and (REPO_ROOT / rel).is_file()
    ]
    godot_bin = find_godot_binary()
    if compile_targets and godot_bin is not None:
        compile_errors = run_godot_compile_check(godot_bin, compile_targets)
        for ce in compile_errors:
            issues.append(f"Godot 无头编译失败: {ce}")

    # 3. 服务端 Node 语法校验
    if srv_touched:
        issues.extend(run_node_syntax_check(srv_touched))

    # 4. 运行时改动未跑探针/单测拦截（首次收工拦截一次）
    if (
        bool(state.get("runtimeGdTouched"))
        and not bool(state.get("probeExecuted"))
        and not continuation_active
    ):
        issues.append(
            "本轮修改了 `Assets/Scripts/` 运行时脚本，但尚未运行任何功能验收探针（如对应模块的 `res://tests/*Probe.tscn` 或 `res://tests/Smoke.tscn`）。"
        )
    if (
        bool(state.get("serverRuntimeTouched"))
        and not bool(state.get("serverTestExecuted"))
        and not continuation_active
    ):
        issues.append(
            "本轮修改了 `XunHuanServer/src/` 服务端代码，但尚未在服务端目录执行 `npm test` 或对应 `node test/*_test.js` 验证。"
        )

    if issues:
        bullet_list = "\n".join(f"- {msg}" for msg in issues[:10])
        emit(
            "continue",
            f"【收工验收门禁未通过】请先完成以下修复与实证后再向用户汇报：\n{bullet_list}",
        )
        return

    clear_state(st_path)
    emit("allow")


if __name__ == "__main__":
    main()
