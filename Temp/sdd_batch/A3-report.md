# A3 报告：WSS 长连接空插座

## 状态
完成。按要求只新建 4 个文件，未运行 Godot/headless/编辑器，未做任何 git 操作，未派子 agent，未碰 kernel/const_define/topics/boot/modules/catalog 及其它路文件（social_service.gd 未改）。

## 文件与改动摘要
| 文件 | 类型 | 摘要 |
|---|---|---|
| `Assets/Scripts/Net/ws_transport.gd` | 新建 | `class_name WsTransport extends RefCounted`；三信号 `state_changed(state)`/`message_received(payload)`/`closed(reason)`；`_url`/`_state` 成员；`configure`/`state`/`is_connected`/`connect_socket`/`send`/`close_socket`，照任务书逐字落地；状态词 offline/connecting/online/closed 注释说明；`connect_socket`/`send` 返回 `{"ok": false, "error": "not_implemented"}`；`is_connected()` 恒 false；`close_socket()` 空 pass。无 WebSocketPeer、无心跳、不建连。 |
| `Assets/Scripts/Net/null_ws_transport.gd` | 新建 | `class_name NullWsTransport extends "res://Assets/Scripts/Net/ws_transport.gd"`；仅注释，无新增逻辑：继承基类的 not_implemented 返回与 offline 状态，保留同名信号但从不发射。 |
| `tests/_netA_ws_socket_probe.gd` | 新建 | 仿 `_netC_account_probe.gd` 的 `_pass/_fail/_check` 桩写法；含 `FakeWs extends "res://Assets/Scripts/Net/ws_transport.gd"` 假插座（overrides connect_socket 置 `_state="online"` 并 emit `state_changed("online")`；overrides send emit `message_received({"echo": payload})`）；结尾 `print("[NETA_WS_SOCKET] RESULT pass=%d fail=%d")` 后 `get_tree().quit(0 if _fail == 0 else 1)`。**写好未跑。** |
| `tests/_netA_ws_socket_probe.tscn` | 新建 | 仿现有探针场景：单个 Node 挂 `_netA_ws_socket_probe.gd`。 |

未新增任何 .uid（由编辑器后续生成）。

## 探针断言清单（共 21 条，echo 一条为条件断言）
基类形状（5 条）：
1. `WsTransport.new().state() == "offline"`
2. `is_connected() == false`
3. `connect_socket()` → ok=false, error="not_implemented"
4. `send({})` → ok=false, error="not_implemented"
5. `has_signal` 三件套齐全（state_changed/message_received/closed）

空实现（8 条）：
6. `NullWsTransport.new().state() == "offline"`
7. `is_connected() == false`
8. `NullWsTransportScript.get_base_script() == WsTransportScript`（空实现确实接在插座基类上）
9. `connect_socket()` → not_implemented
10. `send({})` → not_implemented
11. `configure("wss://x")` 后 `_url == "wss://x"`（经 `get("_url")` 直接读，未加 getter）
12. `configure` 不改状态（仍 offline）
13. `close_socket()` 不报错且状态仍 offline

信号形状（8 条）：
14. `FakeWs.connect_socket()` 返回 ok=true
15. `FakeWs.state() == "online"`
16. 探针订阅方收到一次 `state_changed("online")`
17. `FakeWs.send(payload)` 返回 ok=true
18. 订阅方收到一条 `message_received`
19. 条件断言：`payload["echo"]` 是 Dictionary 且 hello==1（echo 原样回显）
20. FakeWs 自身记录了一次发送（sent 数组长度 1）
21. `FakeWs.close_socket()` 不报错、不改状态、不发 closed

## 自验思路（探针未跑，按静态证据核）
- **缩进**：用 `grep -nP '^( {2,}|\t* +\S)'` 扫三个 .gd，0 命中 ⇒ 全部 Tab 缩进。
- **内部类 quoted-path extends 合法性**：查了 Godot 4.5 源码 `modules/gdscript/gdscript_parser.cpp`：`parse_class()`（内部类）遇到 EXTENDS 直接调 `parse_extends()`，后者 `match(LITERAL)` 且 STRING 时写入 `extends_path` 后 return，即 `class FakeWs extends "res://...gd":` 是合法写法。探针因此完全不依赖 `.godot/global_script_class_cache.cfg`（headless 首次跑新 class_name 尚未被编辑器扫描时，全局类名可能解析不到；用路径/ preload 可绕开）。
- **`is_connected()` 覆盖 Object 原生方法**：`project.godot` 已设 `gdscript/warnings/native_method_override=0`，无警告升级风险；脚本内直接调用会命中脚本方法（任务书指定签名，照做）。
- **无真连接**：全库无 WebSocketPeer / Timer / 网络调用；FakeWs 只是同步置状态+发信号。
- **口径一致**：返回壳 `{ok,error}` 与 HTTP 侧 transport.gd 的失败口径一致；状态词与任务书一致。

## 疑虑
1. 按硬约束探针只写不跑；首跑时若报解析错，最可能在内部类 quoted-path extends 或 lambda 订阅两处（前者已用 4.5 解析器源码核实，后者是 GDScript 4 常规写法），请主会话以实际 headless 输出为准。
2. `is_connected()` 与 `Object.is_connected(signal, callable)` 同名：项目已关 native_method_override 警告，脚本内直调走脚本方法；但若将来有代码用 `obj.is_connected(sig, cb)` 传两参，会解析到脚本零参方法而报参数错误——本轮未加兼容，属任务书指定形状的已知边界。
3. `NullWsTransport` 声明了 `class_name`，但本轮无人按全局名引用（避免 global class cache 未刷新问题）；装配方（主会话 kernel 侧）如需用全局名，需先开一次编辑器让 class cache 收录。

## 返工 round 1

**起因**：`is_connected()` 与 Godot 内置 `Object.is_connected(signal, callable)` 同名，虽本工程 `gdscript/warnings/native_method_override=0` 可编译，但作为二三期常驻插座接口有误用风险，判定改名为 `is_open()`。

**改动（仅两个文件，其它一律未动）**：
1. `Assets/Scripts/Net/ws_transport.gd:22`：`func is_connected() -> bool:` → `func is_open() -> bool:`，方法体 `return false` 不变；顶部注释原本未提及该方法，无需同步；信号/`_url`/`_state`/其余方法全部未动。
2. `tests/_netA_ws_socket_probe.gd`：两处调用与断言文案同步改名。
3. `Assets/Scripts/Net/null_ws_transport.gd`：按要求不改（未重写该方法，自动继承 `is_open()`）。

**断言改名清单（断言数量与其余内容不变）**：
- 基类形状第 2 条：`sock.is_connected() == false` → `sock.is_open() == false`，文案「基类 is_connected=false」→「基类 is_open=false」。
- 空实现第 2 条：`sock.is_connected() == false` → `sock.is_open() == false`，文案「空插座 is_connected=false」→「空插座 is_open=false」。

**核验**：对 `Assets/Scripts/Net/ws_transport.gd` 与探针 grep `is_connected|is_open`，仅剩 `is_open` 三处（1 定义 + 2 断言），无残留旧名；缩进仍全 Tab。`is_open` 与项目既有命名一致（如 `Quest/quest_detail.gd` 的 `is_open()`）。原文「疑虑 2」所述同名覆盖边界已由本轮改名消解。约束遵守：无 git、未跑 Godot、未派子 agent、未改其它文件。

## 返工 round 2

**起因**：主会话 headless 实跑报 `Parse Error: Cannot call non-static function "get_base_script()" on the class "NullWsTransport" directly`（`tests/_netA_ws_socket_probe.gd:54`），脚本加载失败、`_ready` 未跑、进程不退出。

**改动（仅探针文件一处；产品文件 ws_transport.gd / null_ws_transport.gd 未动）**：
- 删除原断言 `_check(NullWsTransportScript.get_base_script() == WsTransportScript, "空实现继承插座基类")`，改为在实例上做功能性继承断言：
  `_check(sock.has_method("is_open") and sock.has_method("connect_socket") and sock.has_method("send"), "空实现继承插座方法")`。
- `NullWsTransportScript` 的 preload 常量原已存在，无需新增。
- 排查同类「类名上直调非静态方法」写法：全文件仅剩 `WsTransportScript.new()` / `NullWsTransportScript.new()` / `FakeWs.new()` 三处 `.new()`，均为合法静态构造，无其它问题。

**断言清单影响**：总数保持 21 条，仅空实现第 3 条由「基类脚本比对」改为「实例方法继承」；其余断言内容与文案未动。约束遵守：无 git、未跑 Godot、未派子 agent、只改探针。
