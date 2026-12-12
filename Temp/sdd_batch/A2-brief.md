# 任务书 A2：net_service 通用鉴权请求出口

## 定位
项目 Godot 4.5 客户端，网络底座服务 net_service（服务号 &"net"）。当前只有 login/get_save/put_save 三个端点。二期邮箱/排行/广播都是 HTTP 端点，需要一个共用 token/状态/重试的通用出口，避免届时改骨架或造第二套传输。本任务给 net_service 加一个通用 request 透传方法。

## 你独占的文件（只改这个，别碰其它）
- `Assets/Scripts/Net/net_service.gd`
- 新探针 `tests/_netA_generic_request_probe.gd` + `tests/_netA_generic_request_probe.tscn`

## 精确规格
在 net_service.gd 加一个公开方法（放在 put_save 之后、clear_auth 之前）：
```gdscript
## 通用鉴权请求出口（总纲 A2）：二期邮箱/排行/广播等 HTTP 端点共用 token/状态/重试。
## 返回 transport 归一壳 {ok, code, data?|error?}；未鉴权返回 not_authed。错误是否上报由调用方定。
func request(method: int, path: String, body: Variant = null) -> Dictionary:
	if not is_authed():
		return _not_authed("request")
	var res: Dictionary = await _transport.request(method, path, body)
	_note_result(res)
	return res
```
要点：
- 复用现有 `_transport.request`（它已注入 token、做 GET 重试、归一）。不要自己拼 URL、不要新建 transport。
- `_note_result(res)` 维护 online/offline 状态机（已有方法）。
- **不要**调 `_emit_error`（通用口的错误由调用方决定上不上报，避免双重 NETWORK_ERROR）。
- 不改 login/get_save/put_save 任何现有行为。不加新常量。

## 验收探针（写好但不跑，主会话统一跑）
仿照 `tests/_netC_account_probe.gd` 的桩写法（FakeTransport/FakeKernel extends Node，带 services/events）。FakeTransport 实现 configure/set_token/request，记录 calls。
断言至少：
1. 未鉴权调 request → `{ok:false, error:"not_authed"}`，transport.calls 为空。
2. 先 login 成功（fake transport 回 200 壳）→ request(GET,"/mail") → fake 回 `{ok:true,code:200,data:{list:[]}}` → res.ok true，transport.calls 末条 method==GET path=="/mail"。
3. request 带 body：POST "/mail/claim" body={id:"m1"} → transport 收到该 body。
4. 状态机：fake transport 回 code 0 → net.state()=="offline"；回 code 200 → state 回到 online/authed。
5. login/get_save/put_save 仍正常（回归一条 login 成功）。
探针 .tscn 仿 `tests/_netC_account_probe.tscn`（root Node + script）。结尾 print RESULT pass/fail，get_tree().quit(0 if fail==0 else 1)。

## 硬约束（违反即返工）
- 禁止任何 git 操作（add/commit/push/只读 git 都不要）。
- 禁止运行 Godot/headless/编辑器（用户编辑器开着，并行冲突）。探针写好不跑。
- 只改你独占的文件。禁碰 kernel.gd/const_define.gd/topics.gd/boot.gd/modules.json/module_catalog.gd 及其它路的文件。
- 不擅自加功能，严格按规格。GDScript 用 Tab 缩进，与现有文件一致。
- 不要再派子 agent。

## 报告契约
把完整报告写到 `Temp/sdd_batch/A2-report.md`：改了哪些文件路径、每处改动摘要、探针断言清单、自验思路（不跑）、疑虑。
最终消息只回：状态（DONE/DONE_WITH_CONCERNS/NEEDS_CONTEXT/BLOCKED）+ 一句话测试摘要 + 疑虑。