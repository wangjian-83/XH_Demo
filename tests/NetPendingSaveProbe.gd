extends Node

## 本地待上传存档快照探针：防突然关闭/息屏丢档与下次启动补传 .
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetPendingSaveProbe.tscn

const UID_A := 990000000001
const UID_B := 990000000002

var passCount := 0
var fail := 0
var backend: StubBackend = null


class StubBackend extends RefCounted:
	var getResponse: Dictionary = {"ok": false, "error": "noSave"}
	var putResponses: Array = []
	var ops: Array = []
	var uploadCalls := 0
	var lastPutRev := -1
	var lastPutBody: Dictionary = {}
	var lastPutRequestId := ""
	var applyUploadToGet := false

	func Available() -> bool:
		return true

	func LoadRemote() -> Dictionary:
		ops.append("get")
		await (Engine.get_main_loop() as SceneTree).process_frame
		return getResponse.duplicate(true)

	func Upload(rev: int, body: Dictionary, requestId: String = "") -> Dictionary:
		uploadCalls += 1
		ops.append("put")
		lastPutRev = rev
		lastPutBody = body.duplicate(true)
		lastPutRequestId = requestId
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not putResponses.is_empty():
			var _next: Variant = putResponses.pop_front()
			if _next is Dictionary:
				return (_next as Dictionary).duplicate(true)
		if applyUploadToGet:
			getResponse["saveRev"] = rev + 1
			getResponse["data"] = body.duplicate(true)
		return {"ok": true, "saveRev": rev + 1}


func _ready() -> void:
	await Run()


func Run() -> void:
	backend = StubBackend.new()
	Kernel.Saves.Backend = backend
	Kernel.Saves.MinPutInterval = 0.0
	Kernel.Saves.debounce.stop()
	ClearTestFiles()
	await CaseQueuedSnapshot()
	await CaseRecoverAfterRestart()
	await CaseLostResponseRecovery()
	await CaseCloudWinsOnConflict()
	await CaseAccountIsolation()
	await CaseCorruptFile()
	await CaseBadChecksum()
	await CaseBackgroundFlush()
	ClearTestFiles()
	print("NET_PENDING_SAVE_PASS=%d FAIL=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1


func ClearTestFiles() -> void:
	Kernel.Saves.ClearPendingSnapshot(UID_A)
	Kernel.Saves.ClearPendingSnapshot(UID_B)


func PrepareLocal(uid: int, rev: int, name: String) -> void:
	Kernel.Account.uid = uid
	var _saves: SaveStore = Kernel.Saves
	_saves.debounce.stop()
	_saves.offline = false
	_saves.Data = _saves.DefaultData()
	_saves.Data["profile"]["name"] = name
	_saves.Data["battlefield"] = {"runs": {"r1": {"seed": 123}}}
	_saves.Dirty = false
	_saves.SaveRev = rev
	_saves.hydrated = true
	_saves.boundUid = uid
	_saves.changeSeq = 0
	_saves.uploading = false
	_saves.pendingRequestId = ""
	_saves.pendingChangeSeq = -1
	_saves.lastUnsettledRequestId = ""
	_saves.sessionReplaced = false
	_saves.revConflictFrozen = false
	_saves.pendingSnapshotQueued = false
	_saves.DebounceSeconds = 5.0
	_saves.UrgentDebounceSeconds = 5.0
	_saves.ClearPendingSnapshot(uid)


func SimulateRestart(uid: int) -> void:
	var _saves: SaveStore = Kernel.Saves
	_saves.debounce.stop()
	Kernel.Account.uid = uid
	_saves.Data = {}
	_saves.Dirty = false
	_saves.SaveRev = 0
	_saves.hydrated = false
	_saves.boundUid = 0
	_saves.changeSeq = 0
	_saves.uploading = false
	_saves.pendingRequestId = ""
	_saves.pendingChangeSeq = -1
	_saves.lastUnsettledRequestId = ""
	_saves.sessionReplaced = false
	_saves.revConflictFrozen = false
	_saves.pendingSnapshotQueued = false
	_saves.DebounceSeconds = 5.0
	_saves.UrgentDebounceSeconds = 5.0
	_saves.MinPutInterval = 0.0


func BackendReset() -> void:
	backend.getResponse = {"ok": false, "error": "noSave"}
	backend.putResponses.clear()
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.lastPutRev = -1
	backend.lastPutBody = {}
	backend.lastPutRequestId = ""
	backend.applyUploadToGet = false


func PendingName(uid: int) -> String:
	var _rec: Dictionary = Kernel.Saves.ReadPendingSnapshot(uid)
	var _data: Dictionary = _rec.get("data", {})
	var _profile: Dictionary = _data.get("profile", {})
	return str(_profile.get("name", ""))


func CaseQueuedSnapshot() -> void:
	print("---- 数据改动当帧落本地待传快照 ----")
	BackendReset()
	PrepareLocal(UID_A, 3, "before")
	Kernel.Saves.SetValue("profile/name", "changedNow")
	# 等两帧让 call_deferred 队列落盘，但防抖上传 5 秒不会提前开始 .
	await get_tree().process_frame
	await get_tree().process_frame
	Check("queuedFileExists", Kernel.Saves.HasPendingSnapshot(UID_A))
	var _rec: Dictionary = Kernel.Saves.ReadPendingSnapshot(UID_A)
	Check("queuedUid", int(_rec.get("uid", 0)) == UID_A)
	Check("queuedRev", int(_rec.get("saveRev", -1)) == 3)
	Check("queuedName", PendingName(UID_A) == "changedNow")
	Check("queuedNoBattlefield", not (_rec.get("data", {}) as Dictionary).has("battlefield"))
	var _reqId := str(_rec.get("requestId", ""))
	Check("queuedRequestId", not _reqId.is_empty())
	Check("queuedMd5", str(_rec.get("md5", "")).length() == 32)
	Check("queuedNoNetworkYet", backend.uploadCalls == 0)
	# 上传成功后清掉本地快照 .
	Kernel.Saves.DebounceSeconds = 0.05
	backend.applyUploadToGet = true
	backend.getResponse = {"ok": true, "saveRev": 4, "data": Kernel.Saves.UploadBody()}
	var _result: Dictionary = await Kernel.Saves.FlushAsync()
	Check("uploadOk", bool(_result.get("ok", false)))
	Check("uploadReusedRequestId", backend.lastPutRequestId == _reqId)
	Check("uploadedPendingCleared", not Kernel.Saves.HasPendingSnapshot(UID_A))


func CaseRecoverAfterRestart() -> void:
	print("---- 重启后先补传本地快照 ----")
	BackendReset()
	PrepareLocal(UID_A, 5, "before")
	Kernel.Saves.SetValue("profile/name", "offlineEdit")
	Kernel.Saves.debounce.stop()
	Check("persistSyncOk", Kernel.Saves.PersistPendingSnapshot())
	var _rec: Dictionary = Kernel.Saves.ReadPendingSnapshot(UID_A)
	var _savedReq := str(_rec.get("requestId", ""))
	Check("persistSavedName", PendingName(UID_A) == "offlineEdit")
	Check("persistSavedRev", int(_rec.get("saveRev", -1)) == 5)
	# 模拟进程被杀后重新启动 .
	SimulateRestart(UID_A)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.applyUploadToGet = true
	backend.getResponse = {"ok": true, "saveRev": 5, "data": {"profile": {"name": "cloudOld"}}}
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("recoverLoadOk", bool(_result.get("ok", false)))
	Check("recoverPutBeforeGet", backend.ops.size() >= 2 and str(backend.ops[0]) == "put" and str(backend.ops[1]) == "get")
	Check("recoverPutCount", backend.uploadCalls == 1)
	Check("recoverReusedRequestId", backend.lastPutRequestId == _savedReq)
	Check("recoverBaseRev", backend.lastPutRev == 5)
	Check("recoverBodyName", str(((backend.lastPutBody.get("profile", {}) as Dictionary)).get("name", "")) == "offlineEdit")
	Check("recoverFinalRev", Kernel.Saves.SaveRev == 6)
	Check("recoverFinalName", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "offlineEdit")
	Check("recoverPendingCleared", not Kernel.Saves.HasPendingSnapshot(UID_A))


func CaseLostResponseRecovery() -> void:
	print("---- 上次已写入但回包丢失的幂等补传 ----")
	BackendReset()
	PrepareLocal(UID_A, 7, "before")
	Kernel.Saves.SetValue("profile/name", "idempotentEdit")
	Kernel.Saves.debounce.stop()
	Kernel.Saves.PersistPendingSnapshot()
	var _rec: Dictionary = Kernel.Saves.ReadPendingSnapshot(UID_A)
	var _savedReq := str(_rec.get("requestId", ""))
	SimulateRestart(UID_A)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.putResponses = [
		{"ok": false, "error": "revConflict", "saveRev": 8, "lastRequestId": _savedReq},
	]
	backend.getResponse = {
		"ok": true,
		"saveRev": 8,
		"lastRequestId": _savedReq,
		"data": Kernel.Saves.DefaultData(),
	}
	backend.getResponse["data"]["profile"]["name"] = "idempotentEdit"
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("lostLoadOk", bool(_result.get("ok", false)))
	Check("lostTwoPuts", backend.uploadCalls == 2)
	Check("lostFinalRev", Kernel.Saves.SaveRev == 8)
	Check("lostFinalName", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "idempotentEdit")
	Check("lostPendingCleared", not Kernel.Saves.HasPendingSnapshot(UID_A))


func CaseCloudWinsOnConflict() -> void:
	print("---- 他机新档优先 , 旧本地快照清理 ----")
	BackendReset()
	PrepareLocal(UID_B, 1, "before")
	Kernel.Saves.SetValue("profile/name", "staleEdit")
	Kernel.Saves.debounce.stop()
	Kernel.Saves.PersistPendingSnapshot()
	SimulateRestart(UID_B)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.putResponses = [{"ok": false, "error": "revConflict", "saveRev": 9}]
	backend.getResponse = {"ok": true, "saveRev": 9, "data": {"profile": {"name": "cloudWinner"}}}
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("conflictLoadOk", bool(_result.get("ok", false)))
	Check("conflictOnePut", backend.uploadCalls == 1)
	Check("conflictFinalRev", Kernel.Saves.SaveRev == 9)
	Check("conflictFinalName", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "cloudWinner")
	Check("conflictPendingCleared", not Kernel.Saves.HasPendingSnapshot(UID_B))


func CaseAccountIsolation() -> void:
	print("---- 换号不串用别的账号快照 ----")
	BackendReset()
	PrepareLocal(UID_A, 2, "before")
	Kernel.Saves.SetValue("profile/name", "onlyForA")
	Kernel.Saves.debounce.stop()
	Kernel.Saves.PersistPendingSnapshot()
	Check("isoPendingAExists", Kernel.Saves.HasPendingSnapshot(UID_A))
	SimulateRestart(UID_B)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.getResponse = {"ok": true, "saveRev": 4, "data": {"profile": {"name": "accountB"}}}
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("isoLoadOk", bool(_result.get("ok", false)))
	Check("isoNoPut", backend.uploadCalls == 0)
	Check("isoFinalName", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "accountB")
	Check("isoPendingAKept", Kernel.Saves.HasPendingSnapshot(UID_A))
	Kernel.Saves.ClearPendingSnapshot(UID_A)


func CaseCorruptFile() -> void:
	print("---- 损坏快照清理后正常登录 ----")
	BackendReset()
	PrepareLocal(UID_B, 0, "before")
	# 直接写一个坏文件 .
	var _path: String = Kernel.Saves.PendingSnapshotPath(UID_B)
	var _dir: String = _path.get_base_dir()
	if not DirAccess.dir_exists_absolute(_dir):
		DirAccess.make_dir_recursive_absolute(_dir)
	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file != null:
		_file.store_string("{bad json")
		_file.close()
	SimulateRestart(UID_B)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.getResponse = {"ok": true, "saveRev": 2, "data": {"profile": {"name": "safeCloud"}}}
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("corruptLoadOk", bool(_result.get("ok", false)))
	Check("corruptNoPut", backend.uploadCalls == 0)
	Check("corruptPendingRemoved", not Kernel.Saves.HasPendingSnapshot(UID_B))
	Check("corruptCloudLoaded", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "safeCloud")


func CaseBadChecksum() -> void:
	print("---- 快照 MD5 不匹配则丢弃 ----")
	BackendReset()
	PrepareLocal(UID_A, 6, "before")
	Kernel.Saves.SetValue("profile/name", "tamperedName")
	Kernel.Saves.PersistPendingSnapshot()
	Check("md5PersistOk", Kernel.Saves.HasPendingSnapshot(UID_A))
	var _path: String = Kernel.Saves.PendingSnapshotPath(UID_A)
	var _raw := FileAccess.get_file_as_string(_path)
	var _parser := JSON.new()
	Check("md5EnvelopeReadable", _parser.parse(_raw) == OK and _parser.data is Dictionary)
	var _env: Dictionary = _parser.data
	var _bodyText := str(_env.get("data", ""))
	_env["data"] = _bodyText.replace("tamperedName", "changedName")
	var _writer := FileAccess.open(_path, FileAccess.WRITE)
	_writer.store_string(JSON.stringify(_env))
	_writer.close()
	SimulateRestart(UID_A)
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.getResponse = {"ok": true, "saveRev": 7, "data": {"profile": {"name": "cloudSafe"}}}
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("md5BadLoadOk", bool(_result.get("ok", false)))
	Check("md5BadNoPut", backend.uploadCalls == 0)
	Check("md5BadPendingRemoved", not Kernel.Saves.HasPendingSnapshot(UID_A))
	Check("md5BadCloudKept", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "cloudSafe")


func CaseBackgroundFlush() -> void:
	print("---- 切后台同步落盘再后台上传 ----")
	BackendReset()
	PrepareLocal(UID_A, 4, "beforeHide")
	Kernel.Saves.SetValue("profile/name", "hideEdit")
	Kernel.Saves.debounce.stop()
	backend.ops.clear()
	backend.uploadCalls = 0
	backend.applyUploadToGet = true
	backend.getResponse = {"ok": true, "saveRev": 5, "data": Kernel.Saves.UploadBody()}
	Kernel.backgroundFlushInFlight = false
	# OnBackgroundFlush 返回协程对象时已同步走完落盘 .
	Kernel.OnBackgroundFlush()
	Check("bgSnapshotWrittenBeforeAwait", Kernel.Saves.HasPendingSnapshot(UID_A))
	Check("bgSnapshotName", PendingName(UID_A) == "hideEdit")
	var _deadline := Time.get_ticks_msec() + 5000
	while (Kernel.backgroundFlushInFlight or Kernel.Saves.uploading or Kernel.Saves.Dirty) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check("bgUploaded", backend.uploadCalls >= 1)
	Check("bgPendingCleared", not Kernel.Saves.HasPendingSnapshot(UID_A))
	Check("bgDirtyCleared", not Kernel.Saves.Dirty)
	Kernel.backgroundFlushInFlight = false
