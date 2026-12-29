"""PostToolUse 改动追踪器：记录客户端与独立服务端本轮改动文件与已执行的验证探针."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from gate_rules import normalize_rel_path, normalize_server_rel_path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
CLIENT_TRACKED_EXTS = (".gd", ".tscn", ".json", ".cfg")
SERVER_TRACKED_EXTS = (".js", ".mjs", ".json")

CLIENT_PROBE_CMD_RE = re.compile(
    r"(?:Godot[^\n]*?(?:tests[/\\][^\s\"']+|\bSmoke\.tscn\b)|CheckReleaseConfig\.py|CheckHardMetrics\.gd|CheckArchitectureGates\.py|CheckReleaseConfigTest\.py)",
    re.IGNORECASE,
)
SERVER_TEST_CMD_RE = re.compile(
    r"(?:\bnpm\s+(?:test|run\s+test[:\w-]*)\b|\bnode\s+[^\n]*?test[/\\][^\s\"']+\.js\b)",
    re.IGNORECASE,
)


def emit_empty() -> None:
    sys.stdout.write("{}")
    sys.stdout.flush()


def state_file_path(payload: dict) -> Path | None:
    art_dir = payload.get("artifactDirectoryPath")
    if isinstance(art_dir, str) and art_dir.strip():
        base = Path(art_dir) / "scratch"
    else:
        base = REPO_ROOT / "Temp" / ".agent_gate"
    try:
        base.mkdir(parents=True, exist_ok=True)
        return base / ".gate_turn_state.json"
    except OSError:
        return None


def load_state(path: Path, conv_id: str) -> dict:
    if path.is_file():
        try:
            data = json.loads(path.read_text(encoding="utf-8-sig"))
            if isinstance(data, dict) and data.get("conversationId") == conv_id:
                return data
        except (OSError, json.JSONDecodeError):
            pass
    return {
        "conversationId": conv_id,
        "touchedFiles": [],
        "touchedServerFiles": [],
        "runtimeGdTouched": False,
        "probeExecuted": False,
        "serverRuntimeTouched": False,
        "serverTestExecuted": False,
    }


def save_state(path: Path, state: dict) -> None:
    try:
        path.write_text(
            json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8"
        )
    except OSError:
        pass


def main() -> None:
    raw = sys.stdin.buffer.read().decode("utf-8-sig", errors="replace").strip()
    if not raw:
        emit_empty()
        return
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError:
        emit_empty()
        return

    if payload.get("error"):
        emit_empty()
        return

    conv_id = str(payload.get("conversationId") or "default")
    st_path = state_file_path(payload)
    if st_path is None:
        emit_empty()
        return

    tool_call = payload.get("toolCall") or {}
    args = tool_call.get("args") or {}
    if not isinstance(args, dict):
        emit_empty()
        return

    state = load_state(st_path, conv_id)
    changed = False

    raw_path = args.get("Path") or args.get("TargetFile")
    if isinstance(raw_path, str) and raw_path.strip() and (
        "Content" in args or "Target" in args or "Edits" in args
    ):
        rel = normalize_rel_path(raw_path, REPO_ROOT)
        srv_rel = normalize_server_rel_path(raw_path)
        if (
            rel
            and rel.lower().endswith(CLIENT_TRACKED_EXTS)
            and not rel.startswith(".agents/")
        ):
            touched: list[str] = state.setdefault("touchedFiles", [])
            if rel not in touched:
                touched.append(rel)
            if rel.startswith("Assets/Scripts/") and rel.lower().endswith(".gd"):
                state["runtimeGdTouched"] = True
                state["probeExecuted"] = False
            changed = True
        elif srv_rel and srv_rel.lower().endswith(SERVER_TRACKED_EXTS):
            srv_touched: list[str] = state.setdefault("touchedServerFiles", [])
            if srv_rel not in srv_touched:
                srv_touched.append(srv_rel)
            if srv_rel.startswith("src/") and srv_rel.lower().endswith(".js"):
                state["serverRuntimeTouched"] = True
                state["serverTestExecuted"] = False
            changed = True

    cmd_line = args.get("CommandLine")
    if isinstance(cmd_line, str):
        if CLIENT_PROBE_CMD_RE.search(cmd_line):
            state["probeExecuted"] = True
            changed = True
        if SERVER_TEST_CMD_RE.search(cmd_line):
            state["serverTestExecuted"] = True
            changed = True

    if changed:
        save_state(st_path, state)

    emit_empty()


if __name__ == "__main__":
    main()
