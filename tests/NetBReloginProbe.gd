extends Node

## B 路 A4+B3 探针：token 失效自动重登 + 存档超限/失败提示（防刷屏）。
## 用真 Kernel autoload 的 services/events，临时覆盖 &"account" 注册假账号服务，末尾还原。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetBReloginProbe.tscn

const ACCOUNT_ID := &"account"

var passCount := 0
var fail := 0
var toasts: Array = []
var written: Array = []
var saves: SaveStore
var backend: FakeBackend
var account: FakeAccount
var originalAccount: Variant = null
var toastHandle := -1


class FakeBackend extends RefCounted:
	var uploadResponses: Array = []
	var uploadCalls := 0
	var lastUploadRev := -1
	var lastUploadBody: Dictionary = {}
	var getResponse: Dictionary = {"ok": false, "error": "noSave"}

	func Available() -> bool:
		return true

	func LoadRemote() -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return getResponse.duplicate(true)

	func Upload(rev: int, body: Dictionary, _requestId: String = "") -> Dictionary:
		uploadCalls += 1
		lastUploadRev = rev
		lastUploadBody = body.duplicate(true)
		await (Engine.get_main_loop() as SceneTree).process_frame
		if uploadResponses.is_empty():
			return {"ok": true, "saveRev": rev + 1}
		var _entry: Variant = uploadResponses.pop_front()
		if _entry is Dictionary:
			return (_entry as Dictionary).duplicate(true)
		return {"ok": false, "error": "badResponse"}


class FakeAccount extends RefCounted:
	var loginCalls := 0
	var response: Dictionary = {"ok": true, "uid": 1, "token": "t"}

	func Login() -> Dictionary:
		loginCalls += 1
		await (Engine.get_main_loop() as SceneTree).process_frame
		return response.duplicate(true)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if Kernel.Services.Has(ACCOUNT_ID):
		originalAccount = Kernel.Services.GetService(ACCOUNT_ID)
		Kernel.Services.Unregister(ACCOUNT_ID)
	backend = FakeBackend.new()
	account = FakeAccount.new()
	Kernel.Services.Register(ACCOUNT_ID, account)
	toastHandle = Kernel.Events.Subscribe(Topics.UI_TOAST, OnToast, 0, false, self)

	saves = SaveStore.new()
	add_child(saves)
	saves.Backend = backend
	saves.Written.connect(OnWritten)
	saves.MinPutInterval = 0.0
	saves.DebounceSeconds = 0.02
	saves.UrgentDebounceSeconds = 0.02

	await CaseReloginRetry("invalidToken")
	await CaseReloginRetry("notAuthed")
	await CaseReloginLoginFail()
	await CaseRevConflictKept()
	await CaseRateLimitedKept()
	await CaseTooLargeToast()
	await CaseFailToastDedup()

	if toastHandle >= 0:
		Kernel.Events.Unsubscribe(Topics.UI_TOAST, toastHandle)
		toastHandle = -1
	Kernel.Services.Unregister(ACCOUNT_ID)
	if originalAccount != null:
		Kernel.Services.Register(ACCOUNT_ID, originalAccount)
	saves.queue_free()

	print("[NETB_RELOGIN] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## 首次上传 invalid_token/not_authed → 自动重登一次 → 第二次上传成功，dirty 清。
func CaseReloginRetry(errorCode: String) -> void:
	Reset()
	saves.SetValue("flags/relogin", errorCode)
	saves.debounce.stop()
	backend.uploadResponses = [
		{"ok": false, "error": errorCode},
		{"ok": true, "saveRev": 5},
	]
	var _result: Dictionary = await saves.UploadOnce()
	Check("relogin_%s_ok" % errorCode, bool(_result.get("ok", false)))
	Check("relogin_%s_flag" % errorCode, bool(_result.get("relogged", false)))
	Check("relogin_%s_uploaded" % errorCode, bool(_result.get("uploaded", false)))
	Check("relogin_%s_login_once" % errorCode, account.loginCalls == 1)
	Check("relogin_%s_two_puts" % errorCode, backend.uploadCalls == 2)
	Check("relogin_%s_rev_reused" % errorCode, backend.lastUploadRev == 0)
	Check("relogin_%s_body_reused" % errorCode, backend.lastUploadBody.has("profile"))
	Check("relogin_%s_rev" % errorCode, saves.SaveRev == 5)
	Check("relogin_%s_dirty_cleared" % errorCode, not saves.Dirty)
	Check("relogin_%s_written" % errorCode, written.has(SaveStore.REMOTE_PATH))


## 重登失败：只试一次登录，不再传第二次，错误口径回到 invalid_token。
func CaseReloginLoginFail() -> void:
	Reset()
	saves.SetValue("flags/relogin_fail", 1)
	saves.debounce.stop()
	account.response = {"ok": false, "error": "loginFailed"}
	backend.uploadResponses = [{"ok": false, "error": "invalidToken"}]
	var _result: Dictionary = await saves.UploadOnce()
	Check("reloginFailNotOk", not bool(_result.get("ok", true)))
	Check("reloginFailError", str(_result.get("error", "")) == "invalidToken")
	Check("reloginFailLoginOnce", account.loginCalls == 1)
	Check("reloginFailNoRetryPut", backend.uploadCalls == 1)
	Check("reloginFailKeepsDirty", saves.Dirty)
	Check("reloginFailNoReloggedFlag", not _result.has("relogged"))


## rev_conflict 原行为：回拉云档覆盖本地，不触发重登。
func CaseRevConflictKept() -> void:
	Reset()
	saves.SetValue("profile/name", "loser")
	saves.debounce.stop()
	backend.uploadResponses = [{"ok": false, "error": "revConflict", "saveRev": 9}]
	backend.getResponse = {"ok": true, "saveRev": 9, "data": {"profile": {"name": "winner"}}}
	var _result: Dictionary = await saves.UploadOnce()
	var _profile: Dictionary = saves.Data.get("profile", {})
	Check("conflictOk", bool(_result.get("ok", false)))
	Check("conflictFlag", bool(_result.get("conflict", false)))
	Check("conflictRev", saves.SaveRev == 9)
	Check("conflictOverwritten", str(_profile.get("name", "")) == "winner")
	Check("conflictNotDirty", not saves.Dirty)
	Check("conflictNoRelogin", account.loginCalls == 0)
	Check("conflictOnePut", backend.uploadCalls == 1)


## rate_limited 原行为：queued 标记，dirty 保留，不触发重登。
func CaseRateLimitedKept() -> void:
	Reset()
	saves.SetValue("flags/rate", 1)
	saves.debounce.stop()
	backend.uploadResponses = [{"ok": false, "error": "rateLimited"}]
	var _result: Dictionary = await saves.UploadOnce()
	Check("rateNotOk", not bool(_result.get("ok", true)))
	Check("rateError", str(_result.get("error", "")) == "rateLimited")
	Check("rateQueued", bool(_result.get("queued", false)))
	Check("rateKeepsDirty", saves.Dirty)
	Check("rateNoRelogin", account.loginCalls == 0)


## 超 256KB：flush() 与 UploadOnce() 各自发一条 kind=error 的 UI_TOAST，且不发 PUT。
func CaseTooLargeToast() -> void:
	Reset()
	(saves.Data["flags"] as Dictionary)["blob"] = "A".repeat(300 * 1024)
	saves.Dirty = true
	var _accepted := saves.Flush()
	Check("tooLargeFlushRejected", not _accepted)
	Check("tooLargeNoPut", backend.uploadCalls == 0)
	Check("tooLargeFlushToastOnce", toasts.size() == 1)
	if toasts.size() == 1:
		var _toast: Dictionary = toasts[0]
		Check("tooLargeFlushToastKind", str(_toast.get("kind", "")) == "error")
		Check("tooLargeFlushToastText", str(_toast.get("text", "")) == "存档过大，无法上传，请清理背包")
	var _uploadResult: Dictionary = await saves.UploadOnce()
	Check("tooLargeOnceError", str(_uploadResult.get("error", "")) == "tooLarge")
	Check("tooLargeOnceToastAgain", toasts.size() == 2)
	(saves.Data["flags"] as Dictionary).erase("blob")
	saves.Dirty = false


## 失败提示防刷屏：连续两次失败只发一条 warn；成功复位后再次失败再发一条。
func CaseFailToastDedup() -> void:
	Reset()
	saves.SetValue("flags/fail", 1)
	saves.debounce.stop()
	backend.uploadResponses = [
		{"ok": false, "error": "serverDown"},
		{"ok": false, "error": "serverDown"},
		{"ok": true, "saveRev": 3},
		{"ok": false, "error": "serverDown"},
	]
	var _first: Dictionary = await saves.FlushAsync()
	Check("failFirstNotOk", not bool(_first.get("ok", true)))
	Check("failFirstToastOnce", WarnCount() == 1)
	var _second: Dictionary = await saves.FlushAsync()
	Check("failSecondNotOk", not bool(_second.get("ok", true)))
	Check("failSecondNoExtraToast", WarnCount() == 1)
	var _third: Dictionary = await saves.FlushAsync()
	Check("failThenOk", bool(_third.get("ok", false)))
	Check("failThenOkNotDirty", not saves.Dirty)
	Check("failFlagRecovered", saves.uploadWasOk)
	saves.SetValue("flags/fail", 2)
	saves.debounce.stop()
	var _fourth: Dictionary = await saves.FlushAsync()
	Check("failAgainNotOk", not bool(_fourth.get("ok", true)))
	Check("failAgainToastAgain", WarnCount() == 2)


func Reset() -> void:
	saves.debounce.stop()
	saves.Data = saves.DefaultData()
	saves.Dirty = false
	saves.SaveRev = 0
	saves.hydrated = true
	saves.changeSeq = 0
	saves.lastPutMsec = -1000000
	saves.uploading = false
	saves.uploadWasOk = true
	saves.MinPutInterval = 0.0
	backend.uploadResponses.clear()
	backend.uploadCalls = 0
	backend.lastUploadRev = -1
	backend.lastUploadBody = {}
	backend.getResponse = {"ok": false, "error": "noSave"}
	account.loginCalls = 0
	account.response = {"ok": true, "uid": 1, "token": "t"}
	toasts.clear()
	written.clear()


func OnToast(payload: Variant) -> void:
	if payload is Dictionary:
		toasts.append((payload as Dictionary).duplicate(true))


func OnWritten(path: String) -> void:
	written.append(path)


func WarnCount() -> int:
	var _count := 0
	for _raw in toasts:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "warn":
			_count += 1
	return _count


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1