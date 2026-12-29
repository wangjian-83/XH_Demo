"""全仓架构与防伪插座主动体检工具（整合客户端 + 独立服务端《网络模块独立审查》门禁）.

用法：
  python tools/CheckArchitectureGates.py          # 检查全仓零容忍不变量与防退化指标
  python tools/CheckArchitectureGates.py --json   # 输出 JSON 结构化结果
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GATE_SCRIPTS_DIR = REPO_ROOT / ".agents" / "scripts"
sys.path.insert(0, str(GATE_SCRIPTS_DIR))

import gate_rules  # noqa: E402

# 锁定 Adventure 目录下直接调用 sim.<method>( 的历史基线，只减不增。
ADVENTURE_SIM_CALL_BASELINE = 104
SIM_CALL_RE = re.compile(r"\bsim\.\w+\s*\(")


def scan_workspace() -> dict:
    issues: list[str] = []
    scanned_gd = 0
    scanned_json = 0
    scanned_srv_js = 0

    # 1. export_presets.cfg
    presets = REPO_ROOT / "export_presets.cfg"
    if presets.is_file():
        issues.extend(gate_rules.validate_disk_file(presets, REPO_ROOT))

    # 2. Assets/Scripts/**/*.gd 全量零容忍基线
    scripts_dir = REPO_ROOT / "Assets" / "Scripts"
    if scripts_dir.is_dir():
        for gd in sorted(scripts_dir.rglob("*.gd")):
            scanned_gd += 1
            issues.extend(gate_rules.validate_disk_file(gd, REPO_ROOT))

    # 3. Assets/Config/**/*.json & Addons/**/*.json 语法合法性
    for cfg_root in (REPO_ROOT / "Assets" / "Config", REPO_ROOT / "Addons"):
        if cfg_root.is_dir():
            for jf in sorted(cfg_root.rglob("*.json")):
                scanned_json += 1
                issues.extend(gate_rules.validate_disk_file(jf, REPO_ROOT))

    # 4. 独立服务端 XunHuanServer/src/**/*.js（若同机存在）
    srv_src = gate_rules.SERVER_REPO_ROOT / "src"
    if srv_src.is_dir():
        for js in sorted(srv_src.rglob("*.js")):
            scanned_srv_js += 1
            issues.extend(gate_rules.validate_disk_file(js, REPO_ROOT))

    # 5. 检查是否存在违规 .bak 残留（Assets / Addons）
    for clean_root in (REPO_ROOT / "Assets", REPO_ROOT / "Addons"):
        if clean_root.is_dir():
            for f in clean_root.rglob("*"):
                if f.is_file() and gate_rules.BACKUP_NAME_RE.search(f.name):
                    rel = f.relative_to(REPO_ROOT).as_posix()
                    issues.append(f"{rel}: 发现残留备份文件，应移出正式资产目录（可移至 Temp/ 或清理）。")

    # 6. 锁定 Adventure/ 下直接调用 sim.<method>( 基线，禁止新增直调（须走 ApplyCommand / Authority）。
    adv_dir = REPO_ROOT / "Assets" / "Scripts" / "Adventure"
    sim_calls = 0
    if adv_dir.is_dir():
        for gd in adv_dir.rglob("*.gd"):
            try:
                text = gd.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            for line in text.splitlines():
                stripped = line.split("#", 1)[0]
                sim_calls += len(SIM_CALL_RE.findall(stripped))
    if sim_calls > ADVENTURE_SIM_CALL_BASELINE:
        issues.append(
            f"Assets/Scripts/Adventure: sim.<method>() 直接调用数上升 ({sim_calls} > 基线 {ADVENTURE_SIM_CALL_BASELINE})，新增状态写入请走 WorldAuthority.ApplyCommand。"
        )

    return {
        "ok": len(issues) == 0,
        "scannedGd": scanned_gd,
        "scannedJson": scanned_json,
        "scannedServerJs": scanned_srv_js,
        "adventureSimCalls": sim_calls,
        "issueCount": len(issues),
        "issues": issues,
    }


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="《循环》全仓架构与防伪插座门禁扫描")
    parser.add_argument("--json", action="store_true", help="输出 JSON 格式")
    args = parser.parse_args()

    result = scan_workspace()
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        status = "PASS" if result["ok"] else "FAIL"
        print(
            f"[{status}] 架构与防伪插座门禁扫描：.gd={result['scannedGd']} | .json={result['scannedJson']} | server .js={result['scannedServerJs']} | 问题数={result['issueCount']}"
        )
        for item in result["issues"]:
            print(f"  - {item}")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
