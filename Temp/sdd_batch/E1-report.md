# E1 报告：权威插座 + 状态命令协议 + 本地/远程开关

状态：DONE（探针已写好，未运行 —— 按任务书由主会话统一跑）

## 改动文件

1. 新建 `Assets/Scripts/Core/authority/authority_model_define.gd`（`class_name AuthorityModel`）
   - 模式：`AUTH_LOCAL = "local"`、`AUTH_REMOTE = "remote"`。
   - 命令 kinds（视图→权威）：`CMD_MOVE = "move"`、`CMD_INTERACT = "interact"`、`CMD_USE_SKILL = "use_skill"`、`CMD_TICK = "tick"`。
   - 事件 kinds（权威→视图）：`EVENT_STATE_CHANGED = "state_changed"`、`EVENT_OBJECT_ADDED = "object_added"`、`EVENT_OBJECT_REMOVED = "object_removed"`。
   - 状态键：`STATE_HERO = "hero"`、`STATE_OBJECTS = "objects"`、`STATE_CLOCK = "clock"`、`STATE_FOG = "fog"`。
   - `static func mode_from_flags(flags: Dictionary, key: String) -> String`（:31-35）：`str()` 取值，仅 `"remote"` 返回 remote，其余（缺键/非法/空串）一律 local。

2. 新建 `Assets/Scripts/Core/authority/world_authority.gd`（`class_name WorldAuthority`，`extends RefCounted`，scene-free）
   - 信号：`events_out(events: Array)`、`state_changed(state: Dictionary)`（:11-12）。
   - `apply_command(_cmd)` → `{"ok": false, "error": "not_implemented"}`（:15-16）；`get_state()` → `{}`（:19-20）；`tick(_dt)` → `[]`（:23-24）。
   - `authority_mode()` → `AUTH_LOCAL`（:27-28）。
   - **与任务书伪代码的差异（1 处）**：define 的引用写成 `const Protocol := preload("res://Assets/Scripts/Core/authority/authority_model_define.gd")`（:8-9），返回 `Protocol.AUTH_LOCAL`，而非全局 `AuthorityModel.AUTH_LOCAL`。原因：本机 `.godot/global_script_class_cache.cfg` mtime 21:52，早于本批新脚本（23:2x）；headless 直跑不刷新全局类缓存，按全局类名引用新 `class_name` 会在解析期失败（A3 探针全程路径 preload/路径 extends 即为此）。行为与逐字写法完全等价，define 仍保留 `class_name AuthorityModel` 供后续按名使用。

3. 新建 `Assets/Scripts/Core/authority/local_world_authority.gd`（`class_name LocalWorldAuthority`）
   - `extends "res://Assets/Scripts/Core/authority/world_authority.gd"`，只覆写 `authority_mode()` → `AUTH_LOCAL`；apply_command/get_state/tick 与两个信号全部继承基类形状。

4. 新建 `Assets/Scripts/Core/authority/remote_world_authority.gd`（`class_name RemoteWorldAuthority`）
   - 同上继承基类，只覆写 `authority_mode()` → `AUTH_REMOTE`；注释标明将来命令走 `net.request`（A2 通用请求出口）、状态/事件走 `WsTransport`（A3 长连接）推送，本轮不建连不请求。

5. `Assets/Config/data/feature_flags.json` 追加两个键（旧四键原值保留、顺序不变）：
   ```json
   {
     "chat_enabled": false,
     "rank_enabled": false,
     "mail_enabled": false,
     "achievement_online": false,
     "world_authority": "local",
     "battle_authority": "local"
   }
   ```

6. 新探针 `tests/_netE_authority_probe.gd` + `tests/_netE_authority_probe.tscn`
   - 仿 `_netA_flags_probe` / `_netA_ws_socket_probe`：`preload` 路径 + `FakeAuthority extends "res://.../world_authority.gd"` 内类；结尾 `print("[NETE_AUTHORITY] RESULT pass=%d fail=%d")` + `get_tree().quit(...)`。
   - 断言全绿时共 **48 条**（分组见下）。

## 探针断言清单（全部通过时共 48 条）

### 用例 1：协议常量（5 条）
AUTH_LOCAL / AUTH_REMOTE 值；四个命令 kind；三个事件 kind；四个状态键。

### 用例 2：基类形状（5 条）
默认 `authority_mode() == local`；两信号存在；`apply_command` 返回 `ok=false + error=not_implemented`；`get_state()` 空 Dictionary；`tick(0.016)` 空 Array。

### 用例 3：本地块形状（6 条）
`is_instance_of(local, WorldAuthorityScript)` 继承成立；mode=local；同名信号保留；apply_command not_implemented；get_state 空；tick 空。

### 用例 4：远端块形状（6 条）
同用例 3 口径，mode=remote。

### 用例 5：mode_from_flags（6 条）
有键 `"remote"` → remote；有键 `"local"` → local；缺键 → local；`"cloud"` → local；`""` → local；只认指定 key（`battle_authority=remote` 不影响 `world_authority` 判定）。

### 用例 6：feature_flags 经 gateway（15 条）
`Kernel.assets.load_json("data/feature_flags.json", {})` 返回 Dictionary（1）；两新键存在、值为 `"local"`、经 `mode_from_flags` 仍为 local（2×3=6）；旧四键存在且仍为 false（4×2=8）。

### 用例 7：信号形状（5 条）
FakeAuthority 覆写 `apply_command` 发 `state_changed`、覆写 `tick` 发 `events_out`；订阅方各收到 1 次、载荷类型正确（Dictionary / Array），tick 返回值与事件数组一致。

## 自验思路（未运行，仅静态核对）

- JSON 有效性：node `JSON.parse` 通过，六键齐全，旧四键仍在且为 false，两新键为 `"local"`。
- 缩进：四个 `.gd` 与本探针 `grep -P "^ +"` 无命中，全部 Tab；JSON 2 空格、LF。
- 语法静态核对：`for key in [...]`、静态方法 `ScriptConst.static_func(...)`、`is_instance_of(value, ScriptConst)`、内类路径 extends 均与既有探针（`_netA_ws_socket_probe.gd`）同款用法。
- 未运行验证：按硬约束没有启动 Godot/headless/编辑器，探针实际通过与否以主会话运行为准。
- 运行命令：`Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netE_authority_probe.tscn`

## 未做 / 边界

- 未接视图、未搬任何逻辑：authority 三脚本无 Node、无场景、无 Kernel/模块/服务引用，不读写 world_view/fog/clock。
- 未改动禁碰文件：world_view / battle_service / kernel / const_define / topics / boot / modules / catalog / save_store / net / social / fog / clock 均零改动；feature_flags.json 只追加两键。
- 新脚本目录尚无 `.gd.uid`（本批禁跑 Godot，引擎首次导入会自行生成，与 A6 同状况）。

## 疑虑

1. **全局类缓存时序**：新增 `class_name AuthorityModel / WorldAuthority / LocalWorldAuthority / RemoteWorldAuthority` 尚未写入 `.godot/global_script_class_cache.cfg`。本批所有引用（含探针）都走路径 preload/路径 extends，**现在直跑没问题**；但 E2/E4 若按全局类名 `new()` 或 `extends WorldAuthority`，需先让编辑器扫描一次（打开工程或 `--headless --editor --quit`）再跑 headless，否则解析失败。是否在总验收前统一刷新一次缓存，请主会话定夺。
2. 本轮 `mode_from_flags` 只提供读取 helper，未把开关接到任何构造/装配点（任务书要求"只立形状"）。二期真正选块（local/remote 由谁 new）仍需 E2/E4 落点，届时"缺键默认 local"与"非法值回 local"的静默回退意味着拼错 remote 不会报错，建议装配处加一条日志。
3. 探针用例 6 断言旧四键仍为 false 是"本批未改其值"的时点断言；若后续批次按二期需要翻开任一旧开关，该断言会失败（属 E1 时点断言，非长期回归）。
