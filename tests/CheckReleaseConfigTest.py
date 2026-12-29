"""CheckReleaseConfig.py 自测脚本，直接 python tests/CheckReleaseConfigTest.py 运行 ."""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True

REPO_ROOT = Path(__file__).resolve().parent.parent
GATE_SCRIPT = REPO_ROOT / "tools" / "CheckReleaseConfig.py"
REAL_SCRIPTS_DIR = REPO_ROOT / "Assets" / "Scripts"

sys.path.insert(0, str(REPO_ROOT / "tools"))
import CheckReleaseConfig  # noqa: E402


def RunGateCli(argsList):
    """以独立子进程运行门禁脚本并返回 CompletedProcess ."""
    _env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    return subprocess.run(
        [sys.executable, str(GATE_SCRIPT)] + [str(_a) for _a in argsList],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=_env,
    )


def WriteTextFile(filePath, content):
    _p = Path(filePath)
    _p.parent.mkdir(parents=True, exist_ok=True)
    _p.write_text(content, encoding="utf-8")


def WriteJsonFile(filePath, data):
    WriteTextFile(filePath, json.dumps(data, ensure_ascii=False, indent=2))


def BuildReleaseGameConfig():
    """构造可通过门禁的正式 game.json 配置 ."""
    return {
        "gameId": "xh_tactics",
        "platformId": "douyin",
        "cdnBaseUrl": "https://cdn.example-cdn.net/xh",
        "update": {
            "enabled": True,
            "required": False,
            "manifestUrl": "https://cdn.example-cdn.net/xh/manifest.json",
            "channel": "release",
        },
        "network": {
            "baseUrl": "https://api.example-cdn.net",
            "wsUrl": "wss://api.example-cdn.net/ws",
        },
        "platform": {
            "backend": "douyin",
            "rewardAdUnitId": "adunit-prod-0001a2b3",
            "interstitialAdUnitId": "adunit-prod-0002c4d5",
            "bannerAdUnitId": "adunit-prod-0003e6f7",
            "mockLogin": False,
            "forceMockLogin": False,
            "adMockFallback": False,
            "adForceMock": False,
            "adDebug": False,
        },
        "debug": {
            "offlineTest": False,
            "craftTestSeed": False,
        },
    }


def BuildReleasePlatformOverlay():
    return {
        "backend": "douyin",
        "mockLogin": False,
        "forceMockLogin": False,
        "adMockFallback": False,
        "adForceMock": False,
        "rewardAdUnitId": "adunit-prod-0001a2b3",
        "cdnBaseUrl": "",
    }


def WriteReleaseWorkspace(rootDir):
    """在临时目录写入正式 game.json / platform/douyin.json / export_presets.cfg ."""
    _root = Path(rootDir)
    WriteJsonFile(_root / "Assets" / "Config" / "game.json", BuildReleaseGameConfig())
    WriteJsonFile(
        _root / "Assets" / "Config" / "platform" / "douyin.json",
        BuildReleasePlatformOverlay(),
    )
    _presets = (
        "[preset.0]\n"
        'name="release-web"\n'
        'platform="tt-minigame"\n'
        'include_filter="*.json, Assets/Config/platform/*.json"\n'
        "\n"
        "[preset.0.options]\n"
        "douyin_debug/remote_debugger_on=false\n"
        'douyin_debug/remote_debugger_url=""\n'
    )
    WriteTextFile(_root / "export_presets.cfg", _presets)


class CheckReleaseConfigTest(unittest.TestCase):
    def testDevRepoRejected(self):
        """用例 1：真实开发态仓库必须非 0 退出且列出指定开发配置项，脚本扫描 0 误报 ."""
        _proc = RunGateCli(["--root", str(REPO_ROOT), "--json"])
        self.assertNotEqual(_proc.returncode, 0, msg=_proc.stdout + _proc.stderr)
        _report = json.loads(_proc.stdout)
        self.assertFalse(_report["ok"])
        self.assertEqual(_report["issueCount"], len(_report["issues"]))
        self.assertGreater(_report["issueCount"], 0)

        _targets = [str(_i["target"]) for _i in _report["issues"]]
        _messages = [str(_i["message"]) for _i in _report["issues"]]
        _allText = "\n".join(_targets + _messages)

        for _field in (
            "platform.forceMockLogin",
            "platform.mockLogin",
            "network.baseUrl",
            "cdnBaseUrl",
            "update.manifestUrl",
            "debug.craftTestSeed",
        ):
            self.assertIn(_field, _allText)

        self.assertTrue(
            any(
                "network.baseUrl" in _t and "127.0.0.1" in (_t + " " + _m)
                for _t, _m in zip(_targets, _messages)
            ),
            msg="network.baseUrl 违规需体现 127.0.0.1：\n" + _allText,
        )
        self.assertTrue(
            any(
                "cdnBaseUrl" in _t and "trycloudflare.com" in (_t + " " + _m)
                for _t, _m in zip(_targets, _messages)
            ),
            msg="cdnBaseUrl 违规需体现 trycloudflare.com：\n" + _allText,
        )

        _scriptIssues = [
            _i for _i in _report["issues"] if _i["category"] == "scriptHardcode"
        ]
        self.assertEqual(_scriptIssues, [], msg=f"Assets/Scripts 不应有去硬编码违规：{_scriptIssues}")

        # 同时直接调用 run_checks 校验导出函数契约 .
        _direct = CheckReleaseConfig.run_checks(root=str(REPO_ROOT))
        self.assertFalse(_direct["ok"])
        self.assertEqual(
            [_i for _i in _direct["issues"] if _i["category"] == "scriptHardcode"],
            [],
        )

        # 人类可读文本模式也应非 0 退出 .
        _textProc = RunGateCli(["--root", str(REPO_ROOT)])
        self.assertNotEqual(_textProc.returncode, 0)
        self.assertIn("platform.forceMockLogin", _textProc.stdout)
        self.assertIn("debug.craftTestSeed", _textProc.stdout)

    def testReleaseConfigPasses(self):
        """用例 2：模拟正式配置 + 真实 Assets/Scripts 跑子进程严格返回 0 且 0 问题 ."""
        with tempfile.TemporaryDirectory() as _tmp:
            WriteReleaseWorkspace(_tmp)
            _proc = RunGateCli(
                [
                    "--root",
                    _tmp,
                    "--scripts-dir",
                    str(REAL_SCRIPTS_DIR),
                ]
            )
            self.assertEqual(_proc.returncode, 0, msg=_proc.stdout + _proc.stderr)

            _jsonProc = RunGateCli(
                [
                    "--root",
                    _tmp,
                    "--scripts-dir",
                    str(REAL_SCRIPTS_DIR),
                    "--json",
                ]
            )
            self.assertEqual(_jsonProc.returncode, 0, msg=_jsonProc.stdout + _jsonProc.stderr)
            _report = json.loads(_jsonProc.stdout)
            self.assertEqual(
                _report,
                {"ok": True, "issueCount": 0, "issues": []},
            )

            # 显式传路径参数同样可通过，并验证跳过开关可用 .
            _explicitProc = RunGateCli(
                [
                    "--root",
                    _tmp,
                    "--config",
                    str(Path(_tmp) / "Assets" / "Config" / "game.json"),
                    "--platform-config",
                    str(Path(_tmp) / "Assets" / "Config" / "platform" / "douyin.json"),
                    "--export-presets",
                    str(Path(_tmp) / "export_presets.cfg"),
                    "--scripts-dir",
                    str(REAL_SCRIPTS_DIR),
                    "--json",
                ]
            )
            self.assertEqual(_explicitProc.returncode, 0, msg=_explicitProc.stdout)
            self.assertEqual(json.loads(_explicitProc.stdout)["issueCount"], 0)

    def testHardcodeAndExportCaught(self):
        """用例 3：硬编码 URL/云域名/127.0.0.1 与异常导出配置全部精准拦下 ."""
        with tempfile.TemporaryDirectory() as _tmp:
            WriteReleaseWorkspace(_tmp)
            _presets = (
                "[preset.0]\n"
                'include_filter="*.tscn, Assets/Scripts/*.gd"\n'
                "\n"
                "[preset.0.options]\n"
                "douyin_debug/remote_debugger_on=true\n"
                'douyin_debug/remote_debugger_url="ws://192.168.1.50:6007"\n'
            )
            WriteTextFile(Path(_tmp) / "export_presets.cfg", _presets)

            # 1 注释行 / 5 协议前缀 / 6 引号内 # + 行尾注释均不应误报 .
            _gdLines = [
                "# 注释里写 https://comment.example.com myqcloud.com 127.0.0.1 不拦截",
                'var _apiUrl = "https://api.example.com/v1"',
                'var _cosHost = "myqcloud.com"',
                'var _loopback = "127.0.0.1"',
                'if _apiUrl.begins_with("https://"):',
                'var _colorHex = "#ff0000" # 行尾注释里的 https://tail.example.com 不拦截',
            ]
            _gdPath = Path(_tmp) / "Assets" / "Scripts" / "Net" / "BadSample.gd"
            WriteTextFile(_gdPath, "\n".join(_gdLines) + "\n")

            _proc = RunGateCli(["--root", _tmp, "--json"])
            self.assertNotEqual(_proc.returncode, 0, msg=_proc.stdout)
            self.assertEqual(_proc.returncode, 1, msg=_proc.stdout)
            _report = json.loads(_proc.stdout)
            _issues = _report["issues"]
            _allText = "\n".join(f"{_i['target']} {_i['message']}" for _i in _issues)

            self.assertTrue(
                any(
                    _i["category"] == "exportPreset"
                    and "include_filter" in _i["target"]
                    and "preset.0" in _i["target"]
                    for _i in _issues
                ),
                msg=f"应拦下缺 *.json 的 include_filter：{_allText}",
            )
            self.assertTrue(
                any(
                    _i["category"] == "exportPreset"
                    and "remote_debugger_on" in _i["target"]
                    for _i in _issues
                ),
                msg=f"应拦下 remote_debugger_on=true：{_allText}",
            )
            self.assertTrue(
                any(
                    _i["category"] == "exportPreset"
                    and "remote_debugger_url" in _i["target"]
                    for _i in _issues
                ),
                msg=f"应拦下非空 remote_debugger_url：{_allText}",
            )

            _scriptIssues = [
                _i for _i in _issues if _i["category"] == "scriptHardcode"
            ]
            for _lineNo, _keyword in ((2, "api.example.com"), (3, "myqcloud.com"), (4, "127.0.0.1")):
                self.assertTrue(
                    any(
                        _i["target"].endswith(f"BadSample.gd:{_lineNo}")
                        and _keyword in _i["message"]
                        for _i in _scriptIssues
                    ),
                    msg=f"第 {_lineNo} 行 {_keyword} 未精准定位：{_scriptIssues}",
                )
            for _cleanLine in (1, 5, 6):
                self.assertFalse(
                    any(_i["target"].endswith(f"BadSample.gd:{_cleanLine}") for _i in _scriptIssues),
                    msg=f"第 {_cleanLine} 行不应误报：{_scriptIssues}",
                )

    def testUpdateDisabledAndPlaceholderAdUnit(self):
        """用例 4：update.enabled=false 空 manifestUrl 放行；占位广告 ID 与残留开发地址拦截 ."""
        with tempfile.TemporaryDirectory() as _tmp:
            WriteReleaseWorkspace(_tmp)
            _cfgPath = Path(_tmp) / "Assets" / "Config" / "game.json"

            _cfg = BuildReleaseGameConfig()
            _cfg["update"] = {"enabled": False, "manifestUrl": ""}
            WriteJsonFile(_cfgPath, _cfg)
            _procOff = RunGateCli(
                ["--root", _tmp, "--scripts-dir", str(REAL_SCRIPTS_DIR), "--json"]
            )
            self.assertEqual(_procOff.returncode, 0, msg=_procOff.stdout + _procOff.stderr)
            self.assertEqual(json.loads(_procOff.stdout)["issueCount"], 0)

            # update.enabled=false 但 manifestUrl 残留临时隧道/环回地址时仍须拦截 .
            _cfg["update"]["manifestUrl"] = "https://demo.trycloudflare.com/manifest.json"
            WriteJsonFile(_cfgPath, _cfg)
            _procResidual = RunGateCli(
                ["--root", _tmp, "--scripts-dir", str(REAL_SCRIPTS_DIR), "--json"]
            )
            self.assertNotEqual(_procResidual.returncode, 0)
            self.assertTrue(
                any(
                    "update.manifestUrl" in _i["target"]
                    for _i in json.loads(_procResidual.stdout)["issues"]
                )
            )

            # 占位广告位 ID adunit-xxxxxxxxxxxxxxxx 必须被拦下 .
            _cfg["update"] = {"enabled": False, "manifestUrl": ""}
            _cfg["platform"]["rewardAdUnitId"] = "adunit-xxxxxxxxxxxxxxxx"
            WriteJsonFile(_cfgPath, _cfg)
            _procAd = RunGateCli(
                ["--root", _tmp, "--scripts-dir", str(REAL_SCRIPTS_DIR), "--json"]
            )
            self.assertEqual(_procAd.returncode, 1, msg=_procAd.stdout)
            _adIssues = [
                _i
                for _i in json.loads(_procAd.stdout)["issues"]
                if "platform.rewardAdUnitId" in _i["target"]
            ]
            self.assertTrue(_adIssues, msg="adunit-xxxxxxxxxxxxxxxx 占位符未被拦截")
            self.assertIn("adunit-xxxxxxxxxxxxxxxx", _adIssues[0]["message"])

            # 短纯数字占位广告位 "90001" 必须被拦下 .
            _cfg["platform"]["rewardAdUnitId"] = "90001"
            WriteJsonFile(_cfgPath, _cfg)
            _procShortAd = RunGateCli(
                ["--root", _tmp, "--scripts-dir", str(REAL_SCRIPTS_DIR), "--json"]
            )
            self.assertEqual(_procShortAd.returncode, 1, msg=_procShortAd.stdout)
            self.assertTrue(
                any(
                    "platform.rewardAdUnitId" in _i["target"]
                    for _i in json.loads(_procShortAd.stdout)["issues"]
                ),
                msg="短数字测试广告位 90001 未被拦截",
            )

            # 全平台 overlay 扫描：非当前 backend 的 wechat.json 含占位符也必须拦下 .
            _cfg["platform"]["rewardAdUnitId"] = "adunit-prod-0001a2b3"
            WriteJsonFile(_cfgPath, _cfg)
            WriteJsonFile(
                Path(_tmp) / "Assets" / "Config" / "platform" / "wechat.json",
                {"backend": "wechat", "rewardAdUnitId": "adunit-xxxxxxxxxxxxxxxx"},
            )
            _procAllOv = RunGateCli(
                ["--root", _tmp, "--scripts-dir", str(REAL_SCRIPTS_DIR), "--json"]
            )
            self.assertEqual(_procAllOv.returncode, 1, msg=_procAllOv.stdout)
            self.assertTrue(
                any(
                    "wechat.json" in _i["target"]
                    for _i in json.loads(_procAllOv.stdout)["issues"]
                ),
                msg="全平台 overlay 扫描漏检 wechat.json",
            )

            # --server-env 校验：拦截 CHAT_AUDIT_FAIL_OPEN=1 与占位密钥 .
            _envPath = Path(_tmp) / "server.env"
            WriteTextFile(
                _envPath,
                "MOCK_LOGIN=0\nSMS_DEV_ECHO=0\nCHAT_AUDIT_FAIL_OPEN=1\n"
                "TOKEN_SECRET=change-me\nREALNAME_PEPPER=short\nMETRICS_TOKEN=\n",
            )
            _procEnv = RunGateCli(
                ["--root", _tmp, "--no-scripts-scan", "--no-platform-config", "--server-env", str(_envPath), "--json"]
            )
            self.assertEqual(_procEnv.returncode, 1, msg=_procEnv.stdout)
            _envTargets = "\n".join(_i["target"] for _i in json.loads(_procEnv.stdout)["issues"])
            for _k in ("CHAT_AUDIT_FAIL_OPEN", "TOKEN_SECRET", "REALNAME_PEPPER", "METRICS_TOKEN"):
                self.assertIn(_k, _envTargets)

            # 附带验证：配置缺失/非法 JSON 返回退出码 2 .
            WriteTextFile(_cfgPath, "{not valid json")
            _procBadJson = RunGateCli(["--root", _tmp, "--no-scripts-scan"])
            self.assertEqual(_procBadJson.returncode, 2, msg=_procBadJson.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
