"""发布配置门禁与去硬编码校验（R10 / 清单 1.4）。

纯只读脚本：只读取配置与 GDScript 文本，不创建/修改/删除任何文件，仅用 Python 标准库。
退出码：0 = 通过；1 = 存在门禁问题；2 = 输入文件缺失/JSON 非法等读取错误。
"""
import argparse
import ipaddress
import json
import os
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

DEFAULT_SCRIPTS_REL = "Assets/Scripts"
DEFAULT_CONFIG_REL = "Assets/Config/game.json"
DEFAULT_PRESETS_REL = "export_presets.cfg"

# 客户端平台段必须显式为 false 的开关（PlatformBridge 中 mockLogin 缺省即为 true，故不能缺省放行）.
REQUIRED_FALSE_PLATFORM_KEYS = (
    "forceMockLogin",
    "mockLogin",
    "adForceMock",
    "adMockFallback",
)
# 若存在则必须为 false 的平台调试键 .
OPTIONAL_FALSE_PLATFORM_KEYS = ("adDebug", "ad_debug")
REQUIRED_FALSE_DEBUG_KEYS = ("offlineTest", "craftTestSeed")
AD_UNIT_ID_KEYS = ("rewardAdUnitId", "interstitialAdUnitId", "bannerAdUnitId")

# 校验规则正则：拦截广告位占位 ID（连续 4 个及以上 x/X、短纯数字如 90001、连续重复数字、test/demo/mock 前缀） .
AD_PLACEHOLDER_RE = re.compile(r"x{4,}", re.IGNORECASE)
AD_SHORT_DIGITS_RE = re.compile(r"^\d{1,7}$")
AD_REPEAT_DIGITS_RE = re.compile(r"^(\d)\1{4,}$")
AD_TEST_PREFIX_RE = re.compile(r"^(?:test|demo|mock|sample|placeholder)", re.IGNORECASE)

# 校验规则：内网/环回主机名与临时隧道域名后缀（仅作拦截规则，非业务地址） .
LOCAL_HOST_EXACT = frozenset({"localhost", "0.0.0.0", "::", "::1"})
TEMP_TUNNEL_SUFFIXES = (
    "trycloudflare.com",
    "ngrok.io",
    "ngrok-free.app",
    "ngrok.app",
    "localtunnel.me",
)

# 脚本硬编码扫描规则正则：
# 1) 带具体主机名的 http/https/ws/wss URL（主机为空的前缀判断如 begins_with("http://") 放行）；
# 2) 环回/内网/隧道地址关键字；
# 3) 常见云厂商域名与专有 SDK 标识（仅作去云绑定校验规则，不代表项目使用这些服务）.
SCRIPT_URL_RE = re.compile(r"(?:https?|wss?)://[^\s\"'`)\]}<>，。；]*", re.IGNORECASE)
SCRIPT_DEV_RULES = (
    ("环回主机 localhost", re.compile(r"\blocalhost\b", re.IGNORECASE)),
    ("环回地址 127.0.0.1", re.compile(r"(?<!\d)127\.0\.0\.1(?!\d)")),
    ("未指定地址 0.0.0.0", re.compile(r"(?<!\d)0\.0\.0\.0(?!\d)")),
    ("临时隧道域名 trycloudflare.com", re.compile(r"trycloudflare\.com", re.IGNORECASE)),
    ("临时隧道关键字 ngrok", re.compile(r"ngrok", re.IGNORECASE)),
)
SCRIPT_CLOUD_PATTERNS = (
    "myqcloud.com",
    "aliyuncs.com",
    "volces.com",
    "cos.ap-",
    "tencentcloud",
    "aliyun-sdk",
    "volcengine",
)
SCRIPT_CLOUD_RULES = tuple(
    ("云厂商域名/专有 SDK 字样 " + _pat, re.compile(re.escape(_pat), re.IGNORECASE))
    for _pat in SCRIPT_CLOUD_PATTERNS
)

PRESET_SECTION_RE = re.compile(r"^preset\.(\d+)$")


class ReleaseConfigError(Exception):
    """输入配置文件缺失或格式非法时抛出，对应进程退出码 2 ."""

    def __init__(self, message, target=""):
        super().__init__(message)
        self.target = target


def DisplayPath(filePath, root):
    """尽量返回相对项目根目录的正斜杠路径；跨盘符时回退为绝对路径 ."""
    _p = Path(filePath).resolve()
    try:
        return _p.relative_to(Path(root).resolve()).as_posix()
    except ValueError:
        try:
            return Path(os.path.relpath(_p, Path(root).resolve())).as_posix()
        except ValueError:
            return _p.as_posix()


def LoadJsonObject(filePath, root):
    """读取 JSON 对象，缺失/非法 JSON/顶层非对象统一抛 ReleaseConfigError ."""
    _p = Path(filePath)
    _label = DisplayPath(_p, root)
    if not _p.is_file():
        raise ReleaseConfigError(f"配置文件不存在：{_label}", _label)
    try:
        _text = _p.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as _exc:
        raise ReleaseConfigError(f"配置文件读取失败：{_label}（{_exc}）", _label) from _exc
    try:
        _data = json.loads(_text)
    except json.JSONDecodeError as _exc:
        raise ReleaseConfigError(
            f"JSON 非法：{_label} 第 {_exc.lineno} 行第 {_exc.colno} 列：{_exc.msg}", _label
        ) from _exc
    if not isinstance(_data, dict):
        raise ReleaseConfigError(f"JSON 顶层必须是对象：{_label}", _label)
    return _data


def ResolvePath(pathArg, root, defaultRel=None):
    """显式传入的路径若是相对路径则相对 root 解析，未传则用 root/defaultRel ."""
    if pathArg is None:
        return Path(root) / defaultRel
    _p = Path(pathArg)
    return _p if _p.is_absolute() else Path(root) / _p


def MakeIssue(category, target, message):
    return {"category": category, "target": target, "message": message}


def FindForbiddenHostReason(host):
    """若 host 属于环回/内网/临时隧道域名则返回原因字符串，否则返回空串 ."""
    if not host:
        return ""
    _h = host.strip().lower().rstrip(".")
    if _h in LOCAL_HOST_EXACT or _h.endswith(".localhost"):
        return f"主机 {_h} 属于本地环回/未指定地址，禁止用于发布"
    try:
        _ip = ipaddress.ip_address(_h)
    except ValueError:
        _ip = None
    if _ip is not None and (
        _ip.is_private or _ip.is_loopback or _ip.is_link_local or _ip.is_unspecified
    ):
        return f"主机 {_h} 属于环回/私网内网地址（10/8 / 172.16-31 / 192.168 / 127 等），禁止用于发布"
    for _suffix in TEMP_TUNNEL_SUFFIXES:
        if _h == _suffix or _h.endswith("." + _suffix):
            return f"主机 {_h} 命中临时隧道域名后缀 {_suffix}，禁止用于发布"
    return ""


def CheckUrlReasons(value, expectedScheme, enforceScheme):
    """校验 URL 协议与开发/临时/内网主机禁用规则，返回原因列表 ."""
    if not isinstance(value, str) or not value.strip():
        return ["URL 必须是非空字符串"]
    _text = value.strip()
    _reasons = []
    if re.search(r"\s", _text):
        _reasons.append("URL 内部含空白字符")
    try:
        _parts = urlsplit(_text)
    except ValueError as _exc:
        return [f"URL 解析失败（{_exc}）"]
    _scheme = (_parts.scheme or "").lower()
    if enforceScheme and _scheme != expectedScheme:
        _reasons.append(f"协议必须为 {expectedScheme}://，当前协议为 {_scheme or '缺失'}")
    if not _scheme or not _parts.hostname:
        _reasons.append("URL 缺少合法协议或主机名")
    elif _parts.hostname:
        _hostReason = FindForbiddenHostReason(_parts.hostname)
        if _hostReason:
            _reasons.append(_hostReason)
    return _reasons


def CheckAdUnitId(value, fieldPath, sourceLabel, issues):
    if value is None or value == "":
        return
    if not isinstance(value, str):
        issues.append(
            MakeIssue(
                "clientConfig",
                f"{sourceLabel}:{fieldPath}",
                f"{fieldPath} 必须为字符串广告位 ID：当前值={value!r}",
            )
        )
        return
    _text = value.strip()
    if (
        AD_PLACEHOLDER_RE.search(_text)
        or AD_SHORT_DIGITS_RE.match(_text)
        or AD_REPEAT_DIGITS_RE.match(_text)
        or AD_TEST_PREFIX_RE.match(_text)
    ):
        issues.append(
            MakeIssue(
                "clientConfig",
                f"{sourceLabel}:{fieldPath}",
                f"{fieldPath} 疑似占位/测试广告位 ID：当前值={value!r}",
            )
        )


def CheckUpdateSection(data, sourceLabel, issues):
    _update = data.get("update")
    if _update is None:
        _update = {}
    if not isinstance(_update, dict):
        issues.append(
            MakeIssue(
                "clientConfig",
                f"{sourceLabel}:update",
                "update 段必须为 JSON 对象",
            )
        )
        return
    _enabled = _update.get("enabled") is True
    _manifest = _update.get("manifestUrl", "")
    if _enabled:
        _reasons = CheckUrlReasons(_manifest, "https", True)
        if _reasons:
            issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:update.manifestUrl",
                    f"update.enabled 为 true 时 update.manifestUrl 必须非空且为合法 https:// 正式地址：当前值={_manifest!r}；原因：{'；'.join(_reasons)}",
                )
            )
        if "channel" in _update and _update["channel"] is not None:
            _channel = str(_update["channel"]).strip().lower()
            if _channel in ("dev", "local", "test"):
                issues.append(
                    MakeIssue(
                        "clientConfig",
                        f"{sourceLabel}:update.channel",
                        f"update.channel 禁止为 dev/local/test（不区分大小写），当前值={_update['channel']!r}",
                    )
                )
    elif _manifest is not None and _manifest != "":
        # enabled=false 时 manifestUrl 即使非空也不允许残留开发/临时/内网主机 .
        _reasons = []
        if not isinstance(_manifest, str):
            _reasons.append("URL 必须为字符串")
        else:
            try:
                _parts = urlsplit(_manifest.strip())
            except ValueError as _exc:
                _reasons.append(f"URL 解析失败（{_exc}）")
                _parts = None
            if _parts is not None:
                if not _parts.hostname:
                    _reasons.append("URL 缺少主机名")
                else:
                    _hostReason = FindForbiddenHostReason(_parts.hostname)
                    if _hostReason:
                        _reasons.append(_hostReason)
        if _reasons:
            issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:update.manifestUrl",
                    f"update.enabled 为 false 但 update.manifestUrl 残留非法开发/临时/内网地址：当前值={_manifest!r}；原因：{'；'.join(_reasons)}",
                )
            )


def CheckGameConfig(data, sourceLabel):
    """校验主配置 game.json，逐项收集全部问题 ."""
    _issues = []
    _platform = data.get("platform")
    if not isinstance(_platform, dict):
        _issues.append(
            MakeIssue("clientConfig", f"{sourceLabel}:platform", "platform 段缺失或不是 JSON 对象")
        )
        _platform = {}
    for _key in REQUIRED_FALSE_PLATFORM_KEYS:
        _field = f"platform.{_key}"
        if _platform.get(_key) is not False:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:{_field}",
                    f"{_field} 必须为 false（关闭 Mock 登录/广告），当前值={_platform.get(_key, '<缺失>')!r}",
                )
            )
    for _key in OPTIONAL_FALSE_PLATFORM_KEYS:
        _field = f"platform.{_key}"
        if _key in _platform and _platform[_key] is not False:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:{_field}",
                    f"{_field} 若存在必须为 false，当前值={_platform[_key]!r}",
                )
            )
    for _key in AD_UNIT_ID_KEYS:
        if _key in _platform:
            CheckAdUnitId(_platform[_key], f"platform.{_key}", sourceLabel, _issues)

    _platformCdn = _platform.get("cdnBaseUrl")
    if _platformCdn is not None and _platformCdn != "":
        _reasons = CheckUrlReasons(_platformCdn, "https", True)
        if _reasons:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:platform.cdnBaseUrl",
                    f"platform.cdnBaseUrl 非空时必须是合法 https:// 且非开发/临时/内网地址：当前值={_platformCdn!r}；原因：{'；'.join(_reasons)}",
                )
            )

    _debug = data.get("debug")
    if not isinstance(_debug, dict):
        _debug = {}
    for _key in REQUIRED_FALSE_DEBUG_KEYS:
        _field = f"debug.{_key}"
        if _debug.get(_key) is not False:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:{_field}",
                    f"{_field} 必须为 false（关闭调试开关），当前值={_debug.get(_key, '<缺失>')!r}",
                )
            )

    _network = data.get("network")
    if not isinstance(_network, dict):
        _network = {}
    _baseUrl = _network.get("baseUrl")
    if _baseUrl is None or _baseUrl == "":
        _issues.append(
            MakeIssue(
                "clientConfig",
                f"{sourceLabel}:network.baseUrl",
                "network.baseUrl 必填，必须是合法 https:// 正式地址，当前缺失或为空",
            )
        )
    else:
        _reasons = CheckUrlReasons(_baseUrl, "https", True)
        if _reasons:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:network.baseUrl",
                    f"network.baseUrl 必须是合法 https:// 且非开发/临时/内网主机：当前值={_baseUrl!r}；原因：{'；'.join(_reasons)}",
                )
            )

    _wsUrl = _network.get("wsUrl")
    if _wsUrl is not None and _wsUrl != "":
        _reasons = CheckUrlReasons(_wsUrl, "wss", True)
        if _reasons:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:network.wsUrl",
                    f"network.wsUrl 非空时必须是合法 wss:// 且非开发/临时/内网主机：当前值={_wsUrl!r}；原因：{'；'.join(_reasons)}",
                )
            )

    _cdnUrl = data.get("cdnBaseUrl")
    if _cdnUrl is not None and _cdnUrl != "":
        _reasons = CheckUrlReasons(_cdnUrl, "https", True)
        if _reasons:
            _issues.append(
                MakeIssue(
                    "clientConfig",
                    f"{sourceLabel}:cdnBaseUrl",
                    f"cdnBaseUrl 非空时必须是合法 https:// 且非开发/临时/内网主机：当前值={_cdnUrl!r}；原因：{'；'.join(_reasons)}",
                )
            )

    CheckUpdateSection(data, sourceLabel, _issues)
    return _issues


def CheckPlatformOverlay(data, sourceLabel):
    """校验平台覆盖配置（ConfigDB 将平铺键合并进 gameConfig.platform，故只查覆盖文件里出现的键）."""
    _issues = []
    _nested = data.get("platform")
    _nested = _nested if isinstance(_nested, dict) else {}

    def _entries(key):
        _out = []
        if key in data:
            _out.append(data[key])
        if key in _nested:
            _out.append(_nested[key])
        return _out

    for _key in REQUIRED_FALSE_PLATFORM_KEYS + OPTIONAL_FALSE_PLATFORM_KEYS:
        for _val in _entries(_key):
            if _val is not False:
                _field = f"platform.{_key}"
                _issues.append(
                    MakeIssue(
                        "clientConfig",
                        f"{sourceLabel}:{_field}",
                        f"平台覆盖配置 {_field} 开启后必须为 false，当前覆盖值={_val!r}",
                    )
                )
    for _key in AD_UNIT_ID_KEYS:
        for _val in _entries(_key):
            CheckAdUnitId(_val, f"platform.{_key}", sourceLabel, _issues)
    for _val in _entries("cdnBaseUrl"):
        if _val is not None and _val != "":
            _reasons = CheckUrlReasons(_val, "https", True)
            if _reasons:
                _issues.append(
                    MakeIssue(
                        "clientConfig",
                        f"{sourceLabel}:platform.cdnBaseUrl",
                        f"平台覆盖配置 cdnBaseUrl 非空时必须是合法 https:// 且非开发/临时/内网主机：当前值={_val!r}；原因：{'；'.join(_reasons)}",
                    )
                )
    return _issues


def ParseGodotCfg(text):
    """解析 Godot INI 文本，兼容重复键与分号注释，返回 {section: {key: value}} ."""
    _sections = {}
    _current = None
    for _rawLine in text.splitlines():
        _line = _rawLine.strip()
        if not _line or _line.startswith(";") or _line.startswith("#"):
            continue
        if _line.startswith("[") and _line.endswith("]"):
            _current = _line[1:-1].strip()
            _sections.setdefault(_current, {})
            continue
        if _current is None or "=" not in _line:
            continue
        _key, _rawVal = _line.split("=", 1)
        _key = _key.strip()
        _val = _rawVal.strip()
        if len(_val) >= 2 and _val[0] == '"' and _val[-1] == '"':
            _val = _val[1:-1].replace('\\"', '"').replace("\\\\", "\\")
        _sections[_current][_key] = _val
    return _sections


def CheckExportPresets(presetsPath, root):
    _p = Path(presetsPath)
    _label = DisplayPath(_p, root)
    if not _p.is_file():
        raise ReleaseConfigError(f"导出配置文件不存在：{_label}", _label)
    try:
        _text = _p.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as _exc:
        raise ReleaseConfigError(f"导出配置读取失败：{_label}（{_exc}）", _label) from _exc
    _sections = ParseGodotCfg(_text)
    _presetNums = sorted(
        int(_m.group(1))
        for _name in _sections
        for _m in [PRESET_SECTION_RE.match(_name)]
        if _m is not None
    )
    _issues = []
    if not _presetNums:
        _issues.append(
            MakeIssue(
                "exportPreset",
                _label,
                "export_presets.cfg 中未找到任何 [preset.N] 配置段",
            )
        )
        return _issues

    for _num in _presetNums:
        _presetBody = _sections.get(f"preset.{_num}", {})
        _optionsBody = _sections.get(f"preset.{_num}.options", {})
        _merged = dict(_presetBody)
        _merged.update(_optionsBody)

        _includeFilter = _merged.get("include_filter", "")
        if "*.json" not in _includeFilter:
            _issues.append(
                MakeIssue(
                    "exportPreset",
                    f"{_label}:preset.{_num}.include_filter",
                    f"preset.{_num} include_filter 必须包含 *.json，当前值={_includeFilter!r}",
                )
            )
        _remoteOn = str(_merged.get("douyin_debug/remote_debugger_on", "")).strip().lower()
        if _remoteOn == "true":
            _issues.append(
                MakeIssue(
                    "exportPreset",
                    f"{_label}:preset.{_num}.options.douyin_debug/remote_debugger_on",
                    f"preset.{_num} douyin_debug/remote_debugger_on 不得为 true，当前值={_merged.get('douyin_debug/remote_debugger_on')!r}",
                )
            )
        _remoteUrl = _merged.get("douyin_debug/remote_debugger_url", "")
        if _remoteUrl is None or str(_remoteUrl).strip() != "":
            _issues.append(
                MakeIssue(
                    "exportPreset",
                    f"{_label}:preset.{_num}.options.douyin_debug/remote_debugger_url",
                    f"preset.{_num} douyin_debug/remote_debugger_url 必须为空，当前值={_remoteUrl!r}",
                )
            )
    return _issues


def StripLineComment(line):
    """去掉 GDScript 行内注释，保留引号内的 #（支持单/双引号与反斜杠转义）."""
    _quote = None
    _i = 0
    _n = len(line)
    while _i < _n:
        _ch = line[_i]
        if _quote is not None:
            if _ch == "\\":
                _i += 2
                continue
            if _ch == _quote:
                _quote = None
        elif _ch in ('"', "'"):
            _quote = _ch
        elif _ch == "#":
            return line[:_i]
        _i += 1
    return line


def CheckScriptsDir(scriptsDir, root):
    _dir = Path(scriptsDir)
    _label = DisplayPath(_dir, root)
    if not _dir.is_dir():
        raise ReleaseConfigError(f"客户端脚本目录不存在：{_label}", _label)
    _issues = []
    for _file in sorted(_dir.rglob("*.gd")):
        if not _file.is_file():
            continue
        _rel = DisplayPath(_file, root)
        try:
            _content = _file.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeDecodeError) as _exc:
            raise ReleaseConfigError(f"脚本读取失败：{_rel}（{_exc}）", _rel) from _exc
        for _lineNo, _rawLine in enumerate(_content.splitlines(), start=1):
            if _rawLine.lstrip().startswith("#"):
                continue
            _code = StripLineComment(_rawLine)
            if not _code.strip():
                continue
            for _match in SCRIPT_URL_RE.finditer(_code):
                _urlText = _match.group(0)
                _hostPart = re.split(r"[/?#]", _urlText.split("://", 1)[1], maxsplit=1)[0]
                if not _hostPart:
                    # 空主机写法（如 begins_with("http://")）仅作协议前缀判断，放行 .
                    continue
                _issues.append(
                    MakeIssue(
                        "scriptHardcode",
                        f"{_rel}:{_lineNo}",
                        f"硬编码带主机名的 URL（{_match.group(0)}），应改用配置中的 network/cdnBaseUrl",
                    )
                )
            for _desc, _pattern in SCRIPT_DEV_RULES + SCRIPT_CLOUD_RULES:
                _hit = _pattern.search(_code)
                if _hit is not None:
                    _issues.append(
                        MakeIssue(
                            "scriptHardcode",
                            f"{_rel}:{_lineNo}",
                            f"命中去硬编码规则：{_desc}（匹配文本 {_hit.group(0)!r}）",
                        )
                    )
    return _issues


def CheckWorldDebugGate(scriptsDir, root):
    """检查 WorldHudBridge.TryDebugCommand 是否包含 OS.is_debug_build() 调试隔离门禁 ."""
    _target = Path(scriptsDir) / "Adventure" / "WorldHudBridge.gd"
    if not _target.is_file():
        return []
    _rel = DisplayPath(_target, root)
    _text = _target.read_text(encoding="utf-8-sig")
    _m = re.search(r"(?m)^func\s+TryDebugCommand\s*\([^)]*\).*?(?=^func\s|\Z)", _text, re.S)
    if _m is None:
        return []
    if "OS.is_debug_build()" not in _m.group(0):
        return [
            MakeIssue(
                "scriptHardcode",
                f"{_rel}:TryDebugCommand",
                "WorldHudBridge.TryDebugCommand 缺少 OS.is_debug_build() 正式包隔离门禁",
            )
        ]
    return []


def ParseEnvFile(envPath, root):
    _p = Path(envPath)
    _label = DisplayPath(_p, root)
    if not _p.is_file():
        raise ReleaseConfigError(f"服务端 env 文件不存在：{_label}", _label)
    try:
        _text = _p.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as _exc:
        raise ReleaseConfigError(f"服务端 env 读取失败：{_label}（{_exc}）", _label) from _exc
    _out = {}
    for _raw in _text.splitlines():
        _line = _raw.strip()
        if not _line or _line.startswith("#") or "=" not in _line:
            continue
        _k, _v = _line.split("=", 1)
        _out[_k.strip()] = _v.strip().strip('"').strip("'")
    return _out


def _IsPlaceholderEnv(val):
    _s = str(val or "").strip()
    return (not _s) or bool(re.match(r"^change[-_ ]?me", _s, re.I))


def CheckServerEnv(envPath, root):
    """校验服务端生产 env 关键安全开关 ."""
    _env = ParseEnvFile(envPath, root)
    _label = DisplayPath(envPath, root)
    _issues = []
    for _key in ("MOCK_LOGIN", "SMS_DEV_ECHO", "CHAT_AUDIT_FAIL_OPEN"):
        if _env.get(_key) != "0":
            _issues.append(
                MakeIssue(
                    "serverEnv",
                    f"{_label}:{_key}",
                    f"生产 env {_key} 必须为 '0'，当前值={_env.get(_key, '<缺失>')!r}",
                )
            )
    _tok = _env.get("TOKEN_SECRET", "")
    if _IsPlaceholderEnv(_tok) or len(_tok) < 32:
        _issues.append(
            MakeIssue("serverEnv", f"{_label}:TOKEN_SECRET", "TOKEN_SECRET 必须为 >=32 字符的非占位随机值")
        )
    _pep = _env.get("REALNAME_PEPPER", "")
    if _IsPlaceholderEnv(_pep) or len(_pep) < 16 or (_pep and _pep == _tok):
        _issues.append(
            MakeIssue("serverEnv", f"{_label}:REALNAME_PEPPER", "REALNAME_PEPPER 必须为 >=16 字符的非占位独立值")
        )
    if _IsPlaceholderEnv(_env.get("METRICS_TOKEN", "")):
        _issues.append(
            MakeIssue("serverEnv", f"{_label}:METRICS_TOKEN", "METRICS_TOKEN 必须为非占位值")
        )
    return _issues


def run_checks(
    root=None,
    configPath=None,
    platformConfigPath=None,
    noPlatformConfig=False,
    exportPresetsPath=None,
    noExportPresets=False,
    scriptsDir=None,
    noScriptsScan=False,
    serverEnvPath=None,
):
    """执行全部启用的门禁校验，返回 {ok, issueCount, issues} .

    输入配置文件缺失或 JSON 非法时抛出 ReleaseConfigError .
    """
    _root = Path(root).resolve() if root is not None else Path(__file__).resolve().parent.parent
    _configPath = ResolvePath(configPath, _root, DEFAULT_CONFIG_REL)
    _issues = []

    _mainData = LoadJsonObject(_configPath, _root)
    _issues.extend(CheckGameConfig(_mainData, DisplayPath(_configPath, _root)))

    if not noPlatformConfig:
        if platformConfigPath is not None:
            _overlayPath = ResolvePath(platformConfigPath, _root)
            _overlayData = LoadJsonObject(_overlayPath, _root)
            _issues.extend(
                CheckPlatformOverlay(_overlayData, DisplayPath(_overlayPath, _root))
            )
        else:
            # 扫描全部平台覆盖配置，避免切平台时漏检占位广告位或 mock 开关 .
            _platDir = _root / "Assets" / "Config" / "platform"
            if _platDir.is_dir():
                for _candidate in sorted(_platDir.glob("*.json")):
                    if _candidate.is_file():
                        _overlayData = LoadJsonObject(_candidate, _root)
                        _issues.extend(
                            CheckPlatformOverlay(_overlayData, DisplayPath(_candidate, _root))
                        )

    if not noExportPresets:
        _presetsPath = ResolvePath(exportPresetsPath, _root, DEFAULT_PRESETS_REL)
        _issues.extend(CheckExportPresets(_presetsPath, _root))

    if not noScriptsScan:
        _scriptsPath = ResolvePath(scriptsDir, _root, DEFAULT_SCRIPTS_REL)
        _issues.extend(CheckScriptsDir(_scriptsPath, _root))
        _issues.extend(CheckWorldDebugGate(_scriptsPath, _root))

    if serverEnvPath is not None:
        _issues.extend(CheckServerEnv(ResolvePath(serverEnvPath, _root), _root))

    return {"ok": not _issues, "issueCount": len(_issues), "issues": _issues}


def BuildParser():
    _parser = argparse.ArgumentParser(description="发布配置门禁与去硬编码校验（只读）")
    _parser.add_argument(
        "--root",
        default=None,
        help="项目根目录，默认脚本所在 tools/ 的上一级目录",
    )
    _parser.add_argument(
        "--config",
        default=None,
        help="主配置文件路径，默认 <root>/Assets/Config/game.json",
    )
    _parser.add_argument(
        "--platform-config",
        default=None,
        help="可选平台覆盖配置路径，缺省时自动查找 <root>/Assets/Config/platform/<platform.backend>.json",
    )
    _parser.add_argument(
        "--no-platform-config",
        action="store_true",
        help="跳过平台覆盖配置加载与校验",
    )
    _parser.add_argument(
        "--export-presets",
        default=None,
        help="导出配置路径，默认 <root>/export_presets.cfg",
    )
    _parser.add_argument(
        "--no-export-presets",
        action="store_true",
        help="跳过 export_presets.cfg 校验",
    )
    _parser.add_argument(
        "--scripts-dir",
        default=None,
        help="客户端脚本目录，默认 <root>/Assets/Scripts",
    )
    _parser.add_argument(
        "--no-scripts-scan",
        action="store_true",
        help="跳过 .gd 脚本去硬编码扫描",
    )
    _parser.add_argument(
        "--server-env",
        default=None,
        help="可选服务端生产 .env 路径，校验 MOCK_LOGIN/SMS_DEV_ECHO/CHAT_AUDIT_FAIL_OPEN 及密钥强度",
    )
    _parser.add_argument(
        "--json",
        action="store_true",
        help="以 JSON 输出 {ok, issueCount, issues}",
    )
    return _parser


def Main(argv=None):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    _args = BuildParser().parse_args(argv)
    try:
        _result = run_checks(
            root=_args.root,
            configPath=_args.config,
            platformConfigPath=_args.platform_config,
            noPlatformConfig=_args.no_platform_config,
            exportPresetsPath=_args.export_presets,
            noExportPresets=_args.no_export_presets,
            scriptsDir=_args.scripts_dir,
            noScriptsScan=_args.no_scripts_scan,
            serverEnvPath=_args.server_env,
        )
    except ReleaseConfigError as _err:
        _errIssues = [
            MakeIssue("inputError", _err.target, str(_err))
        ]
        if _args.json:
            print(
                json.dumps(
                    {"ok": False, "issueCount": len(_errIssues), "issues": _errIssues},
                    ensure_ascii=False,
                    indent=2,
                )
            )
        else:
            print(f"[ERROR] {_err}", file=sys.stderr)
        return 2

    if _args.json:
        print(json.dumps(_result, ensure_ascii=False, indent=2))
    elif _result["ok"]:
        print("[PASS] 发布配置门禁通过：0 个问题。")
        print("  已检查范围：主配置/平台覆盖配置/export_presets.cfg/GDScript 去硬编码扫描（按启用项）。")
    else:
        print(f"[FAIL] 发布配置门禁未通过：共 {_result['issueCount']} 个问题。")
        for _item in _result["issues"]:
            print(f"  [{_item['category']}] {_item['target']} -> {_item['message']}")
    return 0 if _result["ok"] else 1


if __name__ == "__main__":
    sys.exit(Main())
