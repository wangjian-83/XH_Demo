# A4+B3 施工报告（token 失效自动重登 + 存档超限/失败玩家提示）

## 状态
完成（探针已写好，按约束未运行；未做任何 git 操作，未启动 Godot）。

## 改动文件
1. `Assets/Scripts/Core/save/save_store.gd`（唯一产品文件改动）
2. `tests/_netB_relogin_probe.gd`（新建探针）
3. `tests/_netB_relogin_probe.tscn`（新建探针场景）
4. `Assets/Scripts/Core/platform/account_service.gd` **未改**（见"为何不改"）

未触碰 kernel / const_define / topics / boot / modules / catalog 及其它路文件；UI_TOAST 已存在于 topics.gd（`ui.toast`），未新增 topic。

## A4：token 失效自动重登
在 save_store.gd 新增私有方法 `_try_relogin() -> bool`（任务书原文照抄）：
- `is_instance_valid(Kernel) && Kernel.services != null` → `has(&"account")` → `require` 非空且 `has_method("login")` → `await account.call("login")` → 取 `ok`。
- 任一守卫不满足直接 false，不抛错。

在 `_upload_once()` 的返回失败处理链末尾（`rev_conflict` / `rate_limited` 分支之后、兜底 return 之前）插入：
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
- `seq` / `body` 复用 `_upload_once()` 既有局部变量，重试同一 save_rev、同一 body；只重试一次，不循环。
- 重登失败返回 `invalid_token`（注意：即使原始错误是 `not_authed`，失败口径也按要求归一到 `invalid_token`），`_upload_driver()` 按既有规则排 20s 后再来。
- `rev_conflict` / `rate_limited` / `too_large` 分支一字未动。

### 为何不改 account_service.gd
`login()` 已有：
- `_login_running` 防并发：若恰好与 boot 的登录并发，返回 `{ok:false, error:"login_in_flight"}` → `_try_relogin()` 得 false → 本次返回 invalid_token、20s 后重试，属安全失败，不会重复登录；
- 非并发时可在已 authed 状态下直接重入（重新 tt.login → net.login，成功后写回 uid/token，net 层随后拿新 token 上传）。
未发现需要最小修改的理由，故保持原样。

## B3：玩家提示（UI_TOAST，payload `{text, kind}`）
新增私有辅助（一处实现，三处调用；与 B2 NetworkNotifier 同款 `_toast` 风格）：
```gdscript
func _toast(text: String, kind: String) -> void:
	if not is_instance_valid(Kernel) or Kernel.events == null:
		return
	Kernel.events.dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})
```
1. **超限**：`flush()` 与 `_upload_once()` 两处既有 `push_error("存档超过 256KB...")` 之后各追加
   `_toast("存档过大，无法上传，请清理背包", "error")`。
2. **上传失败防刷屏**：新增 `var _upload_was_ok := true`。`_upload_driver()` 拿到 result 后（在 `upload_settled.emit(result)` 之前）：
   - `result.ok == true` → `_upload_was_ok = true`；
   - `result.ok == false` 且 error != `too_large` 且 `_upload_was_ok == true` → 置 false 并发一条 `{"text":"存档上传失败，正在重试","kind":"warn"}`；
   - 因而只在"由好变坏"时提示一次，不会每 20s 刷；成功一次后复位。
   - `too_large` 跳过失败提示（上面已有专用 error 提示，避免同一次失败两条 toast）。

## 验收探针（写好未跑）
`tests/_netB_relogin_probe.gd` + `.tscn`，仿 `_netC_account_probe.gd`：
- 真 Kernel autoload；临时 `unregister(&"account")` 后用真 `ServiceRegistry.register` 挂 FakeAccount，结束还原原 AccountService。
- `SaveStore.new()` 加为子节点（跑 `_ready` 建 Timer），`backend` 直接赋 FakeBackend（`available()=true`，`load_remote()`/`upload()` 按脚本返回，均 await 一帧模拟异步）。
- 订阅真 `Kernel.events` 的 `UI_TOAST` 收集 payload。
- 用例如下（共 46 条断言）：
  1. `invalid_token` 首传失败 → 重登 → 重试成功：`ok:true, relogged:true, uploaded:true`；FakeAccount.login 调 1 次；PUT 共 2 次且重试沿用 rev=0/同 body；`save_rev=5`；dirty 清；`written` 发过一次。
  2. `not_authed` 同上（同函数跑两遍）。
  3. 重登失败：login 1 次、不再发第二次 PUT、返回 `error=="invalid_token"`、无 `relogged` 键、dirty 保留。
  4. `rev_conflict` 原行为：pull 云档覆盖 name、`save_rev=9`、dirty 清、未触发重登、只 1 次 PUT。
  5. `rate_limited` 原行为：`queued:true`、dirty 保留、未触发重登。
  6. `too_large`：塞 300KB flags.blob，`flush()` 返回 false、零 PUT、恰好 1 条 `kind=="error"` 且文案精确；再直接调 `_upload_once()` 再得 1 条（累计 2）。
  7. 防刷屏（走 `flush_async()` 全链路，即经 `_upload_driver`）：失败→失败（warn 仍 1 条）→成功（`_upload_was_ok` 复位）→再失败（warn 变 2 条）。
- 结尾 `print("[NETB_RELOGIN] RESULT pass=%d fail=%d")` 并 `quit(0/1)`。

跑法（主会话统一跑）：`Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netB_relogin_probe.tscn`

## 疑虑 / 需主会话知晓
1. **与 B2 可能重复提示**：B2 的 NetworkNotifier 会在 `NETWORK_ERROR` 非 too_large/no_save/rev_conflict 时发"网络异常，正在重试"。若 net 层对 401 也派发 NETWORK_ERROR，则 token 失效时玩家可能同时看到 B3 的"存档上传失败，正在重试"与 B2 的提示。两条提示职责不同、任务书都要求保留，是否收敛文案/去重请主会话总审定（本次未越权改 B2）。
2. **重试后失败的错误透传**（任务书代码原样）：若重登成功但重试上传返回 `rate_limited`，返回字典只有 ok/error/save_rev，不带 `queued:true`，`_upload_driver` 会排 20s 而非 5s。按规格照抄，未加料。
3. **首轮 429/offline 会触发一次 warn**：防刷屏规则只豁免 `too_large`，所以进程内第一次 `rate_limited`/`offline`/`server_down` 都会发一条"存档上传失败，正在重试"（之后静默直到成功一次）。符合任务书原文，特此说明。
4. **真实重登依赖平台会话**：`account.login()` 走 tt.login/net.login；桌面 mock 与抖音真机路径均已存在，但 token 失效后能否真拿回新 token 取决于运行环境（本轮不跑，未实测）。
5. **探针断言顺序说明**：失败提示的 toast 在 `upload_settled.emit` 之前派发，保证 `await flush_async()` 返回时 toast 已入列，避免协程恢复时序造成的假失败。
6. **boot.gd 的 check_session 接线未做**（约束要求主会话做）；本路交付不含装配。