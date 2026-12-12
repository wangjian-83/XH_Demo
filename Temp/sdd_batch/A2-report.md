# A2 报告：net_service 通用鉴权请求出口

状态：DONE（探针已写好，未运行 —— 按任务书由主会话统一跑）

## 改动文件

1. `Assets/Scripts/Net/net_service.gd`
   - 在 `put_save` 之后、`clear_auth` 之前新增公开方法 `request(method: int, path: String, body: Variant = null) -> Dictionary`。
   - 实现与任务书逐字一致：
     - 未鉴权 → `return _not_authed("request")`（不触达 transport）。
     - 已鉴权 → `await _transport.request(method, path, body)`，随后 `_note_result(res)` 维护 online/offline 状态机，原样返回 transport 归一壳 `{ok, code, data?|error?}`。
   - 未调用 `_emit_error`（通用口错误交由调用方决定是否上报）；未新建 transport、未拼 URL。
   - 未改 login/get_save/put_save/clear_auth/is_authed/auth_uid 任何现有行；未加常量；未触碰其它文件。

2. 新探针 `tests/_netA_generic_request_probe.gd`
   - 结构仿 `_netC_account_probe.gd`：`FakeTransport extends Node`（实现 `configure/set_token/request`，`request` 记录 `calls=[{method,path,body}]` 并按队列回放 `responses`）、`FakeKernel extends Node`（带 `services/events`）、`FakeEvents extends RefCounted`（记录 `dispatch(topic,payload)`）。
   - 每个用例独立 `_make()`：new NetService + `setup(kernel, {network:{base_url,request_timeout}}, fake_transport)`，不依赖真服务器/Kernel.boot()。
   - 结尾 `print("[NETA_GENERIC_REQUEST] RESULT pass=%d fail=%d")` + `get_tree().quit(0 if _fail == 0 else 1)`。

3. 新探针 `tests/_netA_generic_request_probe.tscn`
   - 仿 `_netC_account_probe.tscn`：root `Node` + `ext_resource` 指向探针脚本（`load_steps=2`）。

## 探针断言清单（共 38 条）

### 用例 1：未鉴权调 request（6 条）
1. 返回失败（`ok=false`）
2. `error == "not_authed"`
3. `code == 0`
4. `transport.calls` 为空（不发包）
5. `net.state() == "offline"`（未鉴权不改状态）
6. `_not_authed` 派发一次 NETWORK_ERROR 且 `op == "request"`（说明：这是 `_not_authed` 既有行为，非通用口自行上报）

### 用例 2：login 后 request(GET "/mail")（12 条）
1. 回归：login 成功
2. login 后 `is_authed() == true`
3. login 的 token 已注入 fake transport（"tok_a"）
4. login 后 `state() == "authed"`
5. `request` 返回 `ok == true`
6. `code == 200`
7. `data` 透传（`{list: []}`，list 是 Array）
8. login + request 共 2 条 transport 调用
9. transport.calls 末条 `method == GET`
10. 末条 `path == "/mail"`
11. 末条 `body == null`（GET 无 body）
12. 成功请求全程不派发 NETWORK_ERROR

### 用例 3：request 带 body（5 条）
1. POST "/mail/claim" 返回 ok
2. 共 2 条调用（login + claim）
3. 末条 `method == POST`
4. 末条 `path == "/mail/claim"`
5. 末条 body 原样透传 `{id:"m1"}`

### 用例 4：状态机（6 条）
1. 前置 login 后 authed
2. fake 回 `code 0` → request 返回的失败壳原样透传
3. `state() == "offline"`
4. fake 回 `code 200` → 请求成功
5. `state()` 回到 `"authed"`（已鉴权时 offline 恢复走 authed）
6. NETWORK_STATE 派发序列恰为 `authed → offline → authed`

### 用例 5：通用口错误不上报（3 条）
1. 500 错误壳原样返回（`ok=false, error="http_500", code=500`）
2. NETWORK_ERROR 派发数不增加（证明 `request` 未调 `_emit_error`）
3. 5xx 仍在线（`state() == "authed"`，不落 offline）

### 用例 6：login/get_save/put_save 回归（6 条）
1. login 成功且 uid 透传 1000000000001
2. get_save 成功且 save_rev=3
3. put_save 成功且 save_rev=4
4. 三端点共 3 条调用
5. get_save 走 GET /save
6. put_save 走 PUT /save

## 自验思路（未运行，仅静态核对）

- 规格一致性：新增方法逐字复制任务书代码块，插入位置在 `put_save`（net_service.gd:105）与 `clear_auth`（net_service.gd:118）之间；文件内无同名 `request` 定义，`Node` 基类也无 `request` 方法，无覆盖告警风险。
- 传输复用：确认 `Transport.request(method, path, body=null)` 签名（transport.gd:46）与调用参数一致；其内部已注入 token、只对 GET 重试、归一壳，完全复用。
- 错误口径：通读 `request` 实现，仅在未鉴权分支经由 `_not_authed` 触达 `_emit_error`；transport 结果路径只调 `_note_result`（code 0→offline，否则 offline→online/authed，只在变化时派发），未调 `_emit_error`。
- 探针：桩写法、`await net.call(...)` 调用方式、`_check`/PASS/FAIL 输出与 `_netC_account_probe.gd`、`_netA_transport_probe.gd` 一致（后两者在本仓库已跑通）；FakeTransport.request 与真实 transport 同为 `(int, String, Variant) -> Dictionary`；fake 返回普通 Dictionary 被 `await` 时按 Godot 4 语义立即返回（transport.gd 内 `await _request.call(...)` 已有同样模式）。
- 缩进：新探针已检查无空格缩进，全部使用 Tab。
- 未运行验证：按任务书硬约束，没有启动 Godot/headless/编辑器，探针实际通过与否以主会话运行为准。

## 疑虑

1. `request` 未鉴权分支走 `_not_authed("request")` 仍会派发 `NETWORK_ERROR(op=request)`——这是任务书给定代码的既有语义（`_not_authed` 自带 `_emit_error`），且探针已按此断言。若产品口径希望"未鉴权也完全静默"，需要另写不派发的分支，但那就偏离了任务书逐字规格，故未改。
2. 新探针目录下尚无 `tests/_netA_generic_request_probe.gd.uid`，Godot 首次导入会自行生成，属正常（既有的 .uid 都由编辑器生成）。
3. `request` 直接透传 transport 壳，不含 `save_rev` 等业务字段；调用方（二期邮箱/排行/广播）按壳自行解析 `data`，符合"通用出口"定位。
