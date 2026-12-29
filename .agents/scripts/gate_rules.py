"""《循环》（XunHuanGD + XunHuanServer）自动化边界门禁规则库（含《网络模块独立审查》防伪插座规则）."""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

SERVER_REPO_ROOT = Path(r"E:\GodotProject\WebGameGD\XunHuanServer")

MAX_GD_LINES = 3000
LEGACY_OVERLONG_LIMIT_ALLOWANCE = 20
LEGACY_OVERLONG_FILES = frozenset(
    {
        "Assets/Scripts/Adventure/MapGenJob.gd",
        "Assets/Scripts/Adventure/MapGenerator.gd",
        "Assets/Scripts/Adventure/sim/WorldSim.gd",
    }
)

# 备份文件后缀黑名单（Temp/ 目录除外）
BACKUP_NAME_RE = re.compile(
    r"(?:\.bak(?:[_.-].*)?|\.orig|_backup(?:\.[^.]+)?|~)$", re.IGNORECASE
)

# 去硬编码规则（与 tools/CheckReleaseConfig.py 保持同源口径）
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
    "ali-oss",
    "cos-nodejs-sdk",
)
SCRIPT_CLOUD_RULES = tuple(
    (f"云厂商域名/专有 SDK 字样 {_pat}", re.compile(re.escape(_pat), re.IGNORECASE))
    for _pat in SCRIPT_CLOUD_PATTERNS
)

# 异步调用必带 await 规则（与 tests/AsyncAwaitLintProbe.gd 同源）
ASYNC_CALL_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*Async)\(")
# 拦截用 call_deferred("*Async") 逃避协程传递与错误回滚（提炼自独立审查 P0-4）
DEFERRED_ASYNC_ESCAPE_RE = re.compile(
    r"\bcall_deferred\s*\(\s*[\"'][A-Za-z_][A-Za-z0-9_]*Async[\"']"
)

# 拦截使用重启归零的 ticks_msec / ticks_usec 拼装 requestId / uid（提炼自独立审查 P0-4#3 & P2-5）
TICKS_ID_ABUSE_RE = re.compile(
    r"(?:requestId|reqId|_reqId|uid|_uid|NextRequestId)[^\n]*\bget_ticks_(?:m|u)sec\s*\("
    r"|\bget_ticks_(?:m|u)sec\s*\([^\n]*(?:requestId|reqId|_reqId|uid|_uid)",
    re.IGNORECASE,
)

# 拦截业务层散读 gameConfig.platformId（提炼自独立审查 P2-6：应统一走 Platform.PlatformName()）
PLATFORM_ID_DIRECT_READ_RE = re.compile(
    r'(?:\.get\s*\(\s*["\']platformId["\']|\[\s*["\']platformId["\']\s*\])'
)

# 拦截 Adventure 业务层新增对 WorldSim 的直接写调用（提炼自独立审查 P2-3：应走 Authority().ApplyCommand）
DIRECT_SIM_MUTATION_RE = re.compile(
    r"\bsim\s*\.\s*(?:Spawn|Despawn|Set[A-Z]\w*|Add[A-Z]\w*|Remove[A-Z]\w*|Clear[A-Z]?\w*|Reset[A-Z]?\w*|Advance[A-Z]?\w*|Step[A-Z]?\w*|Write[A-Z]\w*|Mark[A-Z]\w*)\s*\("
)
WORLD_SESSION_LEAKY_SIM_RE = re.compile(r"^\t*func\s+Sim\s*\(")

# 拦截存档名册/上传层重新塞入 battlefield 或在纯序列化中写状态（提炼自独立审查 P0-1 & P3-5）
SAVE_BATTLEFIELD_LEAK_RE = re.compile(r'["\']battlefield["\']')
SERIALIZER_IMPURE_CALL_RE = re.compile(
    r"\b(?:storeActiveCharacter|saveCharacterState|MarkDirty|Flush|FlushAsync)\s*\("
)

# 战棋核心确定性禁词（与 tests/NetReplayProbe.gd 同源：放行 rng.randf() 成员调用，拦截裸全局）
BATTLE_NONDETERMINISTIC_RULES = (
    (
        "裸全局随机函数 randf/randi/randfn/rand*_range/randomize",
        re.compile(
            r"(?<![.\w])(?:randf|randi|randfn|randf_range|randi_range|randomize)\s*\("
        ),
    ),
    ("非确定性系统时钟 Time.*", re.compile(r"(?<![.\w])Time\s*\.")),
    ("非确定性系统环境 OS.*", re.compile(r"(?<![.\w])OS\s*\.")),
)

# 服务端（XunHuanServer）零信任与合规防退化规则（提炼自独立审查 P0-2 / P1-5 / P1-7）
SERVER_UNTRUSTED_PLATFORM_RE = re.compile(
    r"""(?:headers\s*\[\s*['"]x-client-platform['"]\s*\]|searchParams\.get\s*\(\s*['"]platform['"]\s*\)|extractPlatform\s*\()"""
)
SERVER_REGION_AUDIT_BYPASS_RE = re.compile(r"""region_bypass""")
# 拦截在 URL Query 中拼接明文 token（提炼自独立审查 P1-7：防反代/Nginx 访问日志泄密）
URL_QUERY_TOKEN_LEAK_RE = re.compile(r"""[?&]token=""", re.IGNORECASE)
# 拦截新增 get_method_list() 动态参数个数反射兼容脏补丁（提炼自独立审查 P3-3：应同步更新测试桩签名）
REFLECTION_SHIM_ABUSE_RE = re.compile(r"""\bget_method_list\s*\(""")
PURE_SERIALIZER_FUNC_RE = re.compile(
    r"^(?:UploadBody|UploadBodyKeySizes|CanonicalJson|ToDict|Serialize\w*|Encode\w*|BuildEnvelope)$"
)

# GDScript 声明与命名规则
FUNC_DECL_RE = re.compile(r"^\t*(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
CONST_DECL_RE = re.compile(r"^\t*const\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]*)?=")
CLASS_NAME_RE = re.compile(r"^[ \t]*class_name\s+([A-Za-z_][A-Za-z0-9_]*)")
KERNEL_CALL_RE = re.compile(r"(?<![A-Za-z0-9_])Kernel\b")

# Godot 4 引擎原生虚拟回调与系统覆写豁免表
GODOT_VIRTUAL_CALLBACKS = frozenset(
    {
        "_init",
        "_static_init",
        "_ready",
        "_enter_tree",
        "_exit_tree",
        "_process",
        "_physics_process",
        "_input",
        "_shortcut_input",
        "_unhandled_input",
        "_unhandled_key_input",
        "_gui_input",
        "_draw",
        "_notification",
        "_to_string",
        "_get_configuration_warnings",
        "_get_minimum_size",
        "_has_point",
        "_can_drop_data",
        "_drop_data",
        "_get_drag_data",
        "_make_custom_tooltip",
        "_structured_text_parser",
        "_get",
        "_set",
        "_get_property_list",
        "_property_can_revert",
        "_property_get_revert",
        "_validate_property",
        "_iter_init",
        "_iter_next",
        "_iter_get",
    }
)

BASE_CLASS_NAME_EXEMPT_PREFIXES = (
    "Assets/Scripts/Core/",
    "Assets/Scripts/Autoload/",
)
KERNEL_EXEMPT_PREFIXES = (
    "Assets/Scripts/Core/",
    "Assets/Scripts/Autoload/",
    "Assets/Scripts/Boot/",
    "Assets/Scripts/Net/",
)
PLATFORM_ID_EXEMPT_PREFIXES = (
    "Assets/Scripts/Core/platform/",
    "Assets/Scripts/Core/data/ConfigDB.gd",
)
ADVENTURE_SIM_WRITE_EXEMPT_PREFIXES = (
    "Assets/Scripts/Adventure/sim/",
    "Assets/Scripts/Core/authority/",
)
REQUIRED_EXPORT_EXCLUDES = ("tests/*", "docs/*", "tools/*", "Temp/*")
PRESET_SECTION_RE = re.compile(r"^preset\.(\d+)$")


def normalize_rel_path(file_path: str | Path, repo_root: Path) -> str | None:
    """将输入路径转换为相对客户端仓库根目录的正斜杠路径；不在客户端仓库内则返回 None."""
    try:
        p = Path(file_path)
        if not p.is_absolute():
            p = (repo_root / p).resolve()
        else:
            p = p.resolve()
        return p.relative_to(repo_root.resolve()).as_posix()
    except (OSError, ValueError):
        return None


def normalize_server_rel_path(file_path: str | Path) -> str | None:
    """若路径位于独立服务端仓 XunHuanServer 内，返回相对服务端根的正斜杠路径."""
    if not SERVER_REPO_ROOT.is_dir():
        return None
    try:
        p = Path(file_path).resolve()
        return p.relative_to(SERVER_REPO_ROOT.resolve()).as_posix()
    except (OSError, ValueError):
        return None


def strip_gd_comment(line: str) -> str:
    """剥离 GDScript 行尾注释，保留字符串字面量内的 #."""
    quote = None
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if quote is not None:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = None
        elif ch in ('"', "'"):
            quote = ch
        elif ch == "#":
            return line[:i]
        i += 1
    return line


def strip_js_line_comment(line: str) -> str:
    """剥离 JS 单行 // 注释，保留引号内的 //（如 https://）."""
    quote = None
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if quote is not None:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = None
        elif ch in ('"', "'", "`"):
            quote = ch
        elif ch == "/" and i + 1 < n and line[i + 1] == "/":
            return line[:i]
        i += 1
    return line


def parse_const_map(text: str) -> dict[str, str]:
    """提取脚本顶层常量名 -> 表达式文本，用于检测跨源常量漂移."""
    out: dict[str, str] = {}
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        raw = strip_gd_comment(lines[i]).strip()
        m = re.match(r"^const\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]*)?=(.*)$", raw)
        if not m:
            i += 1
            continue
        name = m.group(1)
        val = m.group(2).strip()
        balance = sum(1 if c in "([{" else -1 if c in ")]}" else 0 for c in val)
        j = i + 1
        while balance > 0 and j < len(lines):
            cont = strip_gd_comment(lines[j]).strip()
            val += " " + cont
            balance += sum(1 if c in "([{" else -1 if c in ")]}" else 0 for c in cont)
            j += 1
        out[name] = val
        i = j
    return out


def parse_godot_cfg(text: str) -> dict[str, dict[str, str]]:
    sections: dict[str, dict[str, str]] = {}
    current: str | None = None
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith(";") or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1].strip()
            sections.setdefault(current, {})
            continue
        if current is None or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        v = v.strip()
        if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
            v = v[1:-1].replace('\\"', '"').replace("\\\\", "\\")
        sections[current][k] = v
    return sections


def validate_export_presets_text(text: str) -> list[str]:
    errors: list[str] = []
    sections = parse_godot_cfg(text)
    preset_nums = sorted(
        int(m.group(1))
        for name in sections
        for m in [PRESET_SECTION_RE.match(name)]
        if m is not None
    )
    if not preset_nums:
        errors.append("export_presets.cfg 未找到任何 [preset.N] 段。")
        return errors

    for num in preset_nums:
        merged = {}
        merged.update(sections.get(f"preset.{num}", {}))
        merged.update(sections.get(f"preset.{num}.options", {}))

        inc = merged.get("include_filter", "")
        if "*.json" not in inc:
            errors.append(
                f"export_presets.cfg [preset.{num}] include_filter 必须包含 *.json（当前={inc!r}）。"
            )
        exc = merged.get("exclude_filter", "")
        for req in REQUIRED_EXPORT_EXCLUDES:
            if req not in exc:
                errors.append(
                    f"export_presets.cfg [preset.{num}] exclude_filter 不可移除 {req}（防超 20MB 包体上限）。"
                )
        if str(merged.get("douyin_debug/remote_debugger_on", "")).strip().lower() == "true":
            errors.append(
                f"export_presets.cfg [preset.{num}.options] 禁止开启 douyin_debug/remote_debugger_on=true。"
            )
        if str(merged.get("douyin_debug/remote_debugger_url", "")).strip() != "":
            errors.append(
                f"export_presets.cfg [preset.{num}.options] douyin_debug/remote_debugger_url 必须保持为空。"
            )
        if (
            merged.get("douyin_optimize/export_template", "") == "web_2d_trim"
            and str(merged.get("runnable", "")).strip().lower() == "true"
        ):
            errors.append(
                f"export_presets.cfg [preset.{num}] web_2d_trim 会剥离字体渲染导致手机全乱码，严禁设为 runnable=true。"
            )
    return errors


def validate_server_js(
    srv_rel: str,
    new_text: str,
    old_text: str | None,
) -> list[str]:
    """校验独立服务端 XunHuanServer/src/**/*.js 的零信任、合规与去云绑定红线."""
    errors: list[str] = []
    if not srv_rel.startswith("src/") or not srv_rel.endswith(".js"):
        return errors

    old_line_set = set(old_text.splitlines()) if old_text is not None else set()
    is_config_file = srv_rel == "src/config.js"

    for idx, raw_line in enumerate(new_text.splitlines(), start=1):
        trimmed = raw_line.strip()
        if not trimmed or trimmed.startswith("//") or trimmed.startswith("*"):
            continue
        code = strip_js_line_comment(raw_line).strip()
        if not code:
            continue

        # 1. 全量禁云厂商专有 SDK
        for desc, pat in SCRIPT_CLOUD_RULES:
            hit = pat.search(code)
            if hit is not None:
                errors.append(
                    f"[XunHuanServer] {srv_rel}:{idx}: 严禁绑定单一云厂商专有域名/SDK（{desc}: {hit.group(0)!r}），请使用标准协议或通用 HTTP/S3 配置注入。"
                )

        # 2. 增量防退化：禁轻信客户端自报 platform / 禁 region_bypass 跳过审核 / 禁业务文件硬编码环回地址
        if raw_line not in old_line_set:
            if SERVER_UNTRUSTED_PLATFORM_RE.search(code):
                errors.append(
                    f"[XunHuanServer] {srv_rel}:{idx}: 零信任红线拦截（P0-2）—— 严禁从客户端请求头或 URL 参数读取 platform 决定审核/权限，必须按已验签 token 从服务端身份表反查。"
                )
            if SERVER_REGION_AUDIT_BYPASS_RE.search(code):
                errors.append(
                    f"[XunHuanServer] {srv_rel}:{idx}: 合规红线拦截（P0-2）—— 严禁以 region_bypass 直接跳过内容审核，应由服务端 REQUIRE_CONTENT_AUDIT 与可插拔审核器统一控制。"
                )
            if URL_QUERY_TOKEN_LEAK_RE.search(code):
                errors.append(
                    f"[XunHuanServer] {srv_rel}:{idx}: 鉴权安全拦截（P1-7）—— 严禁在 URL Query 中传递 `?token=`（会被 Nginx 访问日志明文记录），长连接请走建连首帧 auth 信封。"
                )
            if not is_config_file:
                for desc, pat in SCRIPT_DEV_RULES:
                    hit = pat.search(code)
                    if hit is not None and desc != "未指定地址 0.0.0.0":
                        errors.append(
                            f"[XunHuanServer] {srv_rel}:{idx}: 服务端业务代码禁止硬编码 {desc}（应统一由 src/config.js 环境变量注入）。"
                        )
        if len(errors) >= 12:
            break

    return errors


def validate_gd_script(
    rel_path: str,
    new_text: str,
    old_text: str | None,
    repo_root: Path,
) -> list[str]:
    """校验 Assets/Scripts 下的 .gd 文件：全量零容忍不变量 + 增量新增行防伪插座规范."""
    errors: list[str] = []
    new_lines = new_text.splitlines()
    old_lines = old_text.splitlines() if old_text is not None else []
    old_line_set = set(old_lines)

    if not rel_path.startswith("Assets/Scripts/"):
        return errors

    # 1. 文件行数上限守卫
    if rel_path in LEGACY_OVERLONG_FILES:
        base_limit = max(len(old_lines), MAX_GD_LINES) + LEGACY_OVERLONG_LIMIT_ALLOWANCE
        if old_text is not None and len(new_lines) > base_limit:
            errors.append(
                f"{rel_path}: 存量超长文件严禁继续堆大（原 {len(old_lines)} 行 -> 现 {len(new_lines)} 行），请将新增职责拆分为独立子脚本。"
            )
    elif len(new_lines) > MAX_GD_LINES:
        errors.append(
            f"{rel_path}: 单文件行数 {len(new_lines)} 超过硬上限 {MAX_GD_LINES} 行，请拆分模块职责。"
        )

    is_authority = "/authority/" in rel_path
    is_battle_core = rel_path.startswith("Assets/Scripts/Battle/core/")
    is_world_session_base = rel_path == "Assets/Scripts/Core/authority/WorldSession.gd"
    is_adventure_non_sim = rel_path.startswith(
        "Assets/Scripts/Adventure/"
    ) and not rel_path.startswith(ADVENTURE_SIM_WRITE_EXEMPT_PREFIXES)
    is_save_upload_layer = rel_path in (
        "Assets/Scripts/Core/save/SaveStore.gd",
        "Assets/Scripts/Core/save/CharacterRoster.gd",
    )
    allow_class_name = rel_path.startswith(BASE_CLASS_NAME_EXEMPT_PREFIXES)
    allow_kernel = rel_path.startswith(KERNEL_EXEMPT_PREFIXES)
    allow_platform_id = rel_path.startswith(PLATFORM_ID_EXEMPT_PREFIXES)

    current_func_name = ""
    added_spend_currency_async = False
    added_grant_item_async = False
    prev_code_trimmed = ""

    for idx, raw_line in enumerate(new_lines, start=1):
        # 2. 全量零容忍：Tab 缩进（行首连续空白不得出现空格）
        if raw_line:
            leading_ws = len(raw_line) - len(raw_line.lstrip(" \t"))
            if leading_ws > 0 and " " in raw_line[:leading_ws]:
                errors.append(
                    f"{rel_path}:{idx}: 缩进违规（检测到前导空格），全项目 .gd 强制仅使用 Tab 制表符缩进。"
                )
                if len(errors) >= 12:
                    break

        stripped = raw_line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        code = strip_gd_comment(raw_line)
        code_trimmed = code.strip()
        if not code_trimmed:
            continue

        m_top_func = FUNC_DECL_RE.match(code)
        if m_top_func and not code.startswith("\t"):
            current_func_name = m_top_func.group(1)

        # 3. 全量零容忍：去硬编码 URL / 本地环回 / 隧道 / 云厂商专有域名
        for match in SCRIPT_URL_RE.finditer(code):
            url_text = match.group(0)
            host_part = re.split(r"[/?#]", url_text.split("://", 1)[1], maxsplit=1)[0]
            if host_part:
                errors.append(
                    f"{rel_path}:{idx}: 严禁硬编码带主机名的 URL（{url_text}），请统一从 Assets/Config/game.json 读取。"
                )
        for desc, pat in SCRIPT_DEV_RULES + SCRIPT_CLOUD_RULES:
            hit = pat.search(code)
            if hit is not None:
                errors.append(
                    f"{rel_path}:{idx}: 命中去硬编码红线「{desc}」（{hit.group(0)!r}），请改为配置注入。"
                )

        # 4. 全量零容忍：*Async( 调用必带 await（Core/authority 除外）
        if not is_authority:
            if not (
                code_trimmed.startswith("func ")
                or code_trimmed.startswith("static func ")
                or code_trimmed.startswith("signal ")
            ):
                m_async = ASYNC_CALL_RE.search(code_trimmed)
                if m_async is not None:
                    has_await = ("await " in code_trimmed) or prev_code_trimmed.endswith(
                        "await"
                    )
                    if not has_await:
                        errors.append(
                            f"{rel_path}:{idx}: 调用异步权威/服务方法 {m_async.group(1)}() 缺少 `await`（P0-4 真协程门禁）。"
                        )

        # 5. 全量零容忍：战棋核心 Battle/core/*.gd 100% 确定性守卫
        if is_battle_core:
            for desc, pat in BATTLE_NONDETERMINISTIC_RULES:
                if pat.search(code) is not None:
                    errors.append(
                        f"{rel_path}:{idx}: Battle/core 确定性红线拦截（{desc}），请改用带种子的 rng 实例以确保战斗结算包可重放。"
                    )

        # 6. 增量规范：仅针对本轮新增/修改的代码行执行命名、解耦与防伪插座检查
        is_added_or_modified = raw_line not in old_line_set
        if is_added_or_modified:
            if m_top_func or FUNC_DECL_RE.match(code):
                fn_match = m_top_func or FUNC_DECL_RE.match(code)
                assert fn_match is not None
                fn_name = fn_match.group(1)
                if fn_name not in GODOT_VIRTUAL_CALLBACKS:
                    if "_" in fn_name or not fn_name[0].isupper():
                        errors.append(
                            f"{rel_path}:{idx}: 方法命名违规 `{fn_name}` —— 除引擎虚拟回调外，方法名必须为无下划线的大写驼峰 PascalCase。"
                        )

            m_const = CONST_DECL_RE.match(code)
            if m_const:
                c_name = m_const.group(1)
                if not re.fullmatch(r"[A-Z][A-Z0-9_]*", c_name):
                    errors.append(
                        f"{rel_path}:{idx}: 常量命名违规 `{c_name}` —— 常量必须使用全大写加下划线 UPPER_SNAKE_CASE。"
                    )

            if not allow_class_name and CLASS_NAME_RE.match(code):
                errors.append(
                    f"{rel_path}:{idx}: 业务模块禁止新增全局 `class_name` 注册（仅 Core/Autoload 与 Addons 允许）。"
                )

            if not allow_kernel and KERNEL_CALL_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 业务模块严禁新增对 `Kernel` 的直接代码耦合，请改走 EventBus + Topics 或 XxxMgr.Instance。"
                )

            # [独立审查 P0-4] 禁止用 call_deferred("*Async") 逃避协程链路
            if DEFERRED_ASYNC_ESCAPE_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 防伪插座拦截（P0-4）—— 严禁新增 `call_deferred(\"*Async\")` 逃避协程等待（会吞掉失败结果与回滚），请将上游调用链改为真 `await`。"
                )

            # [独立审查 P0-4] 记录业务层是否自行拼装“扣款 + 发物”非原子多步请求
            if not is_authority and not rel_path.startswith("Assets/Scripts/Data/"):
                if "SpendCurrencyAsync(" in code:
                    added_spend_currency_async = True
                if "GrantItemAsync(" in code or "GrantInstanceAsync(" in code:
                    added_grant_item_async = True

            # [独立审查 P0-4#3 & P2-5] 禁用进程重启归零的 ticks_msec/usec 构造 requestId 或持久化 uid
            if TICKS_ID_ABUSE_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: ID 安全拦截（P0-4/P2-5）—— `get_ticks_msec/usec()` 每次进程启动归零，严禁用于拼装 requestId 或物品 uid（应使用 Crypto 随机 nonce + 命名空间序号）。"
                )

            # [独立审查 P2-6] 禁止在业务层直接读 gameConfig["platformId"]
            if not allow_platform_id and PLATFORM_ID_DIRECT_READ_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 平台判定单源拦截（P2-6）—— 严禁直接读取配置中的 `platformId`（game.json 默认写死），请统一调用 `Platform.PlatformName()`。"
                )

            # [独立审查 P2-3] WorldSession 基类禁暴露 Sim()；Adventure 禁新增直写 sim.
            if is_world_session_base and WORLD_SESSION_LEAKY_SIM_RE.match(code):
                errors.append(
                    f"{rel_path}:{idx}: 插座封装拦截（P2-3）—— `WorldSession` 抽象基类严禁暴露 `Sim()` 把本地实现锁进接口（`Sim()` 只准留在 `LocalWorldSession`）。"
                )
            if is_adventure_non_sim and DIRECT_SIM_MUTATION_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 世界权威接缝拦截（P2-3）—— 严禁新增对 `sim.` 的直接状态写调用，请改为经 `Authority().ApplyCommand(...)` 派发命令。"
                )

            # [独立审查 P1-7] 禁止在客户端 URL Query 拼接 ?token=
            if URL_QUERY_TOKEN_LEAK_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 鉴权安全拦截（P1-7）—— 严禁在 URL 中拼接 `?token=`（防反代日志泄露且统一三端鉴权），WS 鉴权请走首帧 auth 信封。"
                )

            # [独立审查 P3-3] 禁止用 get_method_list() 反射参数个数兼容旧测试桩
            if REFLECTION_SHIM_ABUSE_RE.search(code) and not rel_path.startswith("Addons/"):
                errors.append(
                    f"{rel_path}:{idx}: 代码洁净度拦截（P3-3）—— 严禁在运行时使用 `get_method_list()` 反射参数个数做旧桩兼容，请直接同步更新调用方与测试替身签名。"
                )

            # [独立审查 P0-1 & P3-5] 通用纯序列化守卫 + D4 白名单守卫
            if PURE_SERIALIZER_FUNC_RE.match(current_func_name) and SERIALIZER_IMPURE_CALL_RE.search(code):
                errors.append(
                    f"{rel_path}:{idx}: 纯序列化拦截（P0-1/P3-5）—— `{current_func_name}()` 必须保持为无副作用纯函数，严禁在内部触发状态改写或存档刷新。"
                )
            if is_save_upload_layer:
                if (
                    current_func_name
                    in (
                        "UploadBody",
                        "CharacterStateKeys",
                        "characterStateKeys",
                        "CaptureCharacterState",
                        "captureCharacterState",
                    )
                    and SAVE_BATTLEFIELD_LEAK_RE.search(code)
                ):
                    errors.append(
                        f"{rel_path}:{idx}: D4 白名单拦截（P0-1）—— 严禁将跑局状态 `battlefield` 混入云存档或角色快照上传键列表。"
                    )

        prev_code_trimmed = code_trimmed
        if len(errors) >= 12:
            break

    if added_spend_currency_async and added_grant_item_async:
        errors.append(
            f"{rel_path}: 经济权威事务拦截（P0-4）—— 检测到在业务层同时新增 `SpendCurrencyAsync` 与 `GrantItem/InstanceAsync` 多步编排（弱网/断线会导致扣钱不发货或退款失败），请收口为 `DataAuthority` 单一意图事务（如 `PurchaseAsync` / `CraftAsync` / `ClaimRewardAsync`）。"
        )

    # 7. 跨边界常量单源防漂移（ConstDefine.gd vs AdventureModelDefine.gd）
    const_a = "Assets/Scripts/Core/define/ConstDefine.gd"
    const_b = "Assets/Scripts/Adventure/AdventureModelDefine.gd"
    if rel_path in (const_a, const_b):
        other_rel = const_b if rel_path == const_a else const_a
        other_path = repo_root / other_rel
        if other_path.is_file():
            try:
                other_text = other_path.read_text(encoding="utf-8-sig")
                map_new = parse_const_map(new_text)
                map_other = parse_const_map(other_text)
                dup_names = sorted(set(map_new.keys()) & set(map_other.keys()))
                if dup_names:
                    errors.append(
                        f"{rel_path}: 与 {other_rel} 存在重复常量定义 {dup_names[:5]}，跨模块常量只准保留在 ConstDefine.gd 单源。"
                    )
            except OSError:
                pass

    return errors


def validate_file_change(
    file_path: str | Path,
    new_text: str,
    old_text: str | None,
    repo_root: Path,
) -> list[str]:
    """统一校验客户端或服务端单文件变更，返回违规原因列表（空列表表示通过）."""
    srv_rel = normalize_server_rel_path(file_path)
    if srv_rel is not None:
        if not srv_rel.startswith("test/") and BACKUP_NAME_RE.search(
            os.path.basename(srv_rel)
        ):
            return [f"[XunHuanServer] {srv_rel}: 严禁在服务端工程内创建 .bak 备份文件。"]
        if srv_rel.lower().endswith(".json"):
            try:
                json.loads(new_text)
            except json.JSONDecodeError as exc:
                return [
                    f"[XunHuanServer] {srv_rel}: JSON 语法非法（第 {exc.lineno} 行第 {exc.colno} 列：{exc.msg}）。"
                ]
            return []
        return validate_server_js(srv_rel, new_text, old_text)

    rel = normalize_rel_path(file_path, repo_root)
    if rel is None:
        return []

    # 备份文件拦截（Temp/ 除外）
    if not rel.startswith("Temp/") and not rel.startswith(".agents/"):
        fname = os.path.basename(rel)
        if BACKUP_NAME_RE.search(fname):
            return [
                f"{rel}: 严禁在工程目录内创建 .bak / 备份副本文件（如需临时对照请放入 Temp/）。"
            ]

    # JSON 合法性硬门禁
    if rel.lower().endswith(".json"):
        try:
            json.loads(new_text)
        except json.JSONDecodeError as exc:
            return [
                f"{rel}: JSON 语法非法（第 {exc.lineno} 行第 {exc.colno} 列：{exc.msg}），严禁坏 JSON 落盘。"
            ]
        return []

    # 导出预设门禁
    if rel == "export_presets.cfg":
        return validate_export_presets_text(new_text)

    # GDScript 规范门禁
    if rel.lower().endswith(".gd"):
        if old_text is None and rel.startswith("Assets/Scripts/"):
            stem = Path(rel).stem
            if "_" in stem or (stem and not stem[0].isupper()):
                return [
                    f"{rel}: 新增脚本文件名 `{stem}.gd` 违规 —— Assets/Scripts 下脚本文件名必须为无下划线的大写驼峰 PascalCase。"
                ]
        return validate_gd_script(rel, new_text, old_text, repo_root)

    return []


def validate_disk_file(file_path: str | Path, repo_root: Path) -> list[str]:
    """对磁盘上已落盘的文件做完整性复核（供 Stop 门禁拦截脚本绕过写文件的改动）."""
    p = Path(file_path)
    if not p.is_absolute():
        p = repo_root / p
    if not p.is_file():
        return []
    try:
        content = p.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as exc:
        return [f"{p.name}: 文件读取或 UTF-8 解码失败（{exc}）。"]
    return validate_file_change(p, content, content, repo_root)
