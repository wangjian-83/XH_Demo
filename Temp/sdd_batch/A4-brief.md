# 任务书 A4+B3：token 失效自动重登 + 存档超限/失败提示

## 定位
项目 Godot 4.5 客户端。存档只在服务器（D1）。两个问题：
- A4：登录态 7 天过期或服务端重启后，save_store 收到 invalid_token 只是每 20 秒傻重试、永远传不上。要让它自动重新登录再重试。
- B3：存档超 256KB 或上传失败，玩家毫无感知。要给玩家看得见提示（走 UI_TOAST 事件，提示界面 tscn 由用户做，你只发事件）。

## 你独占的文件
- `Assets/Scripts/Core/save/save_store.gd`
- `Assets/Scripts/Core/platform/account_service.gd`（仅在需要干净重登入口时改；优先不改）
- 新探针 `tests/_netB_relogin_probe.gd` + `.tscn`

## 先读懂现状（务必先 Read 这两个文件全文）
save_store.gd 关键：`_upload_once()` 发 backend.upload(save_rev,body)，按 resp.error 分支：ok→清 dirty；rev_conflict→拉云覆盖；rate_limited→queued；其它→原样返回。`_upload_driver()` 拿结果后按 error 排下次窗口（too_large 停、queued 排 5s、其它排 20s）。`flush()` 同步受理。backend 是 RemoteBackend（调 net.put_save）。
account_service.gd：`login()` 已存在，跑 tt.login→net.login，成功存 uid/token；`_login_running` 防并发。

## 精确规格 A4（自动重登）
在 save_store.gd 加私有方法：
```gdscript
## token 失效时调账号服务重新登录（总纲 A4）。成功返回 true，调用方再重试一次上传。
func _try_relogin() -> bool:
	if not is_instance_valid(Kernel) or Kernel.services == null:
		return false
	if not Kernel.services.has(&"account"):
		return false
	var account: Variant = Kernel.services.require(&"account")
	if account == null or not account.has_method("login"):
		return false
	var res: Dictionary = await account.call("login")
	return bool(res.get("ok", false))
```
在 `_upload_once()` 里，backend.upload 返回失败后、现有 rev_conflict/rate_limited 分支**之后**、最终 `return {ok:false,error...}` **之前**，插入 invalid_token/not_authed 分支：
```gdscript
	if error == "invalid_token" or error == "not_authed":
		var relogged := await _try_relogin()
		if relogged:
			var retry: Dictionary = await backend.upload(save_rev, body)
			if bool(retry.get("ok", false)):
				save_rev = int(retry.get("save_rev", save_rev + 1))
				if _change_seq == seq:
					dirty = false
				written.emit(REMOTE_PATH)
				return {"ok": true, "uploaded": true, "save_rev": save_rev, "relogged": true}
			return {"ok": false, "error": str(retry.get("error", "invalid_token")), "save_rev": save_rev}
		return {"ok": false, "error": "invalid_token", "save_rev": save_rev}
```
要点：
- `seq`/`body` 用 _upload_once 里已有的局部变量（seq 在发请求前已取）。重试复用同一 body/save_rev。
- **不要动** rev_conflict / rate_limited / too_large 现有分支。
- 重登只重试一次，不无限循环。重登失败返回 invalid_token，_upload_driver 会排 20s 后再来（那时可能已恢复）。
- account_service.gd 原则上不改（login() 已够用）。若你发现 login() 在已 authed 状态下不能重入，才最小修改并说明。

## 精确规格 B3（玩家提示）
UI_TOAST payload 约定（主会话定的新约定，无现成消费者）：`{"text": String, "kind": "info"|"warn"|"error"}`。
- too_large：在 `flush()` 和 `_upload_once()` 里现有 `push_error("存档超过 256KB...")` 处，追加：
  `Kernel.events.dispatch(Topics.UI_TOAST, {"text": "存档过大，无法上传，请清理背包", "kind": "error"})`
  （用 is_instance_valid(Kernel) 与 Kernel.events!=null 守卫）。
- 上传失败提示（防刷屏）：加一个 `var _upload_was_ok := true`。在 `_upload_driver()` 拿到 result 后：若 result.ok 为 false 且 error 不是 too_large（too_large 已单独提示）且 `_upload_was_ok==true`，发一次 `{"text":"存档上传失败，正在重试","kind":"warn"}` 并置 `_upload_was_ok=false`；若 result.ok 为 true 置回 true。这样只在"由好变坏"时提示一次，不每 20 秒刷。

## 验收探针（写好不跑）
仿 `tests/_netC_account_probe.gd`。可用真 Kernel autoload（headless 场景探针有 Kernel），临时往 Kernel.services 注册假 &"account"，探针结束 unregister。SaveStore 实例的 backend 可直接赋值假后端。
FakeBackend(RefCounted)：available()->true；load_remote()->{ok:true,...}；upload(rev,body) 按脚本返回（第一次 invalid_token，第二次 ok）。
FakeAccount(RefCounted)：login() 记录调用次数，返回 {ok:true,uid:1,token:"t"}。
断言至少：
1. 自动重登：backend 首传 invalid_token、重试 ok → _upload_once 返回 ok:true,relogged:true；FakeAccount.login 调一次；dirty 清。
2. 重登失败：FakeAccount.login 回 ok:false → _upload_once 返回 error invalid_token，不无限重试。
3. rev_conflict/rate_limited 分支不被破坏（各造一条假响应断言原行为）。
4. too_large：构造超 256KB 的 data → flush() 返回 false，且订阅 Kernel.events UI_TOAST 收到 kind=="error" 一条。
5. 失败提示防刷屏：连续两次失败只发一次 warn；成功后再失败再发一次。
探针 .tscn 仿现有。结尾 print RESULT，quit。

## 硬约束（违反即返工）
- 禁 git；禁跑 Godot/headless/编辑器；探针写好不跑。
- 只改你独占文件。禁碰 kernel/const_define/topics/boot/modules/catalog 及其它路文件（boot.gd 的 check_session 接线由主会话做，你不要改 boot）。
- 不擅自加功能。GDScript Tab 缩进。不再派子 agent。

## 报告契约
完整报告写 `Temp/sdd_batch/A4-report.md`。最终消息只回：状态 + 一句话摘要 + 疑虑。