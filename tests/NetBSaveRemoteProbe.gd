extends Node

## B 路（存档远程化）探针：用桩 net 服务隔离 A 路，断言 SaveStore 走远程 GET/PUT 的行为。
## 跑法：
##   C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetBSaveRemoteProbe.tscn
## 判据只看调用次数与数据形状，不看墙钟耗时（5 路并行，秒数不可信）。

const NET_ID := &"net"
const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var passCount := 0
var fail := 0
var net: StubNet
var written: Array = []


class StubNet extends RefCounted:
	var getResponse: Dictionary = {"ok": false, "error": "noSave"}
	var putResponses: Array = []
	var ops: Array = []
	var getCount := 0
	var putCount := 0
	var lastPutRev := -1
	var lastPutBody: Dictionary = {}
	var lastPutRequestId := ""
	var putRequestIds: Array = []
	var serverRev := 0

	func GetSave() -> Dictionary:
		getCount += 1
		ops.append("get")
		await (Engine.get_main_loop() as SceneTree).process_frame
		return getResponse.duplicate(true)

	func PutSave(rev: int, data: Dictionary, requestId: String = "") -> Dictionary:
		putCount += 1
		ops.append("put")
		lastPutRev = rev
		lastPutBody = data.duplicate(true)
		lastPutRequestId = requestId
		putRequestIds.append(requestId)
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not putResponses.is_empty():
			var _scripted: Dictionary = putResponses.pop_front() as Dictionary
			return _scripted.duplicate(true)
		serverRev = rev + 1
		return {"ok": true, "saveRev": serverRev}


func _ready() -> void:
	await Run()


func Run() -> void:
	var _saves: SaveStore = Kernel.Saves
	net = StubNet.new()
	var _filesBefore := SaveFiles()

	# §5.7 装配后 net 是底座级服务，探针一起来就已在册；要验"取不到服务"的分支，
	# 先显式摘掉 NET_ID 制造缺失条件（同 _case_no_net），不能假设它天然不存在。
	Check("prebootNoModules", Kernel.ActiveModules().is_empty())
	Kernel.Services.Unregister(NET_ID)
	Check("prebootNetNotRegistered", not Kernel.Services.Has(NET_ID))
	var _early: Dictionary = await _saves.LoadRemote()
	Check("prebootLoadOffline", not bool(_early.get("ok", true)) and str(_early.get("error", "")) == "offline")
	_saves.Dirty = true
	_saves.debounce.stop()
	Check("prebootFlushFalse", not _saves.Flush())
	_saves.Dirty = false
	_saves.Data = _saves.DefaultData()

	Kernel.Services.Register(NET_ID, net)
	_saves.Written.connect(OnWritten)

	Check("schemaVersionConst", NET_MODEL.SCHEMA_VERSION == 1)
	Check("saveRevZero", _saves.SaveRev == 0)
	Check("savePathRemote", _saves.SavePath() == "remote://save")
	Check("flushCleanTrue", _saves.Flush())

	_saves.DebounceSeconds = 0.02
	_saves.UrgentDebounceSeconds = 0.02
	_saves.MinPutInterval = 0.0

	await CaseGet200(_saves)
	await CaseGet404(_saves)
	await CaseGet401(_saves)
	await CaseMigration(_saves)
	await CaseWhitelistPut(_saves)
	await CaseDirtyFirstPut(_saves)
	await CaseRevConflict(_saves)
	await CaseRateLimitedQueue(_saves)
	await CaseTimerRateLimited(_saves)
	await CaseTooLargeServer(_saves)
	await CaseTooLargeLocal(_saves)
	await CasedebounceCoalesce(_saves)
	await CaseThrottle(_saves)
	await CaseTimeoutRetryIdempotent(_saves)
	await CaseRevConflictFrozenGuard(_saves)
	await CaseNoNet(_saves)

	var _filesAfter := SaveFiles()
	Check("stubStillRegistered", Kernel.Services.Has(NET_ID) and Kernel.Services.GetService(NET_ID) == net)
	Check("noLocalSaveFiles", _filesAfter == _filesBefore)
	Check("noSlot0JsonCreated", not _filesAfter.has("slot_0.json") or _filesBefore.has("slot_0.json"))
	Check("noLocalTmpFiles", not HasTmp(_filesAfter))
	Check("writtenNeverDiskPath", not written.has("user://saves/slot_0.json"))

	print("NETB_SAVE_PASS=%d FAIL=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func CaseGet200(saves: SaveStore) -> void:
	Reset(saves, false)
	net.getResponse = {
		"ok": true,
		"saveRev": 7,
		"data": {"profile": {"name": "cloud", "level": 9}, "cube": [{"item": "x"}]},
	}
	var _result: Dictionary = await saves.LoadRemote()
	var _profile: Dictionary = saves.Data.get("profile", {})
	Check("get200Ok", bool(_result.get("ok", false)))
	Check("get200CreatedFalse", not bool(_result.get("created", true)))
	Check("get200Rev", int(_result.get("saveRev", -1)) == 7)
	Check("get200DataOverwritten", str(_profile.get("name", "")) == "cloud")
	Check("get200NestedMerged", int(_profile.get("level", 0)) == 9)
	Check("get200DefaultsMerged", saves.Data.has("settings") and saves.Data.has("meta"))
	Check("get200VersionKept", int(saves.Data.get("version", 0)) == SaveStore.SAVE_VERSION)
	Check("get200SingleGet", net.getCount == 1)
	Check("get200NotDirty", not saves.Dirty)
	Check("get200Hydrated", saves.hydrated)


func CaseGet404(saves: SaveStore) -> void:
	Reset(saves, false)
	net.getResponse = {"ok": false, "error": "noSave"}
	var _result: Dictionary = await saves.LoadRemote()
	var _profile: Dictionary = saves.Data.get("profile", {})
	Check("get404Ok", bool(_result.get("ok", false)))
	Check("get404Created", bool(_result.get("created", false)))
	Check("get404Rev", saves.SaveRev == 0)
	Check("get404DefaultName", str(_profile.get("name", "")) == "领主")
	Check("get404Version", int(saves.Data.get("version", 0)) == SaveStore.SAVE_VERSION)
	Check("get404SingleGet", net.getCount == 1)


func CaseGet401(saves: SaveStore) -> void:
	Reset(saves, false)
	net.getResponse = {"ok": false, "error": "invalidToken"}
	var _result: Dictionary = await saves.LoadRemote()
	Check("get401OkFalse", not bool(_result.get("ok", true)))
	Check("get401Error", str(_result.get("error", "")) == "invalidToken")
	Check("get401NotHydrated", not saves.hydrated)


func CaseMigration(saves: SaveStore) -> void:
	Reset(saves, false)
	net.getResponse = {
		"ok": true,
		"saveRev": 2,
		"data": {
			"version": 1,
			"board": [
				{"defId": "matWood", "qty": 1, "slot": 40, "uid": "oldBag1Slot0"},
				{"defId": "matStone", "qty": 1, "slot": 319, "uid": "oldBag7Slot39"},
			],
		},
	}
	var _result: Dictionary = await saves.LoadRemote()
	var _board: Array = saves.Data.get("board", [])
	Check("migrateOk", bool(_result.get("ok", false)))
	Check("migrateVersion", int(saves.Data.get("version", 0)) == SaveStore.SAVE_VERSION)
	Check("migrateBag1", int((_board[0] as Dictionary).get("slot", -1)) == 45)
	Check("migrateBag7", int((_board[1] as Dictionary).get("slot", -1)) == 354)
	Check("migrateMarksDirty", saves.Dirty)
	Check("migrateUploadVersion", int(saves.UploadBody().get("version", 0)) == SaveStore.SAVE_VERSION)
	saves.debounce.stop()
	saves.Dirty = false


func CaseWhitelistPut(saves: SaveStore) -> void:
	Reset(saves)
	saves.SetValue("flags/whitelist", true)
	saves.Data["battlefield"]["runs"] = {"r1": true}
	var _result: Dictionary = await saves.FlushAsync()
	var _body: Dictionary = net.lastPutBody
	Check("putOk", bool(_result.get("ok", false)))
	Check("putOneCall", net.putCount == 1)
	Check("putRevUsed", net.lastPutRev == 0)
	Check("putRevBumped", saves.SaveRev == 1)
	Check("putNotDirty", not saves.Dirty)
	Check("putUploadedFlag", bool(_result.get("uploaded", false)))
	Check("putNotuploadingAfter", not saves.uploading)
	Check("whitelistCube", _body.has("cube"))
	for _key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "settings", "version"]:
		Check("whitelist_has_" + str(_key), _body.has(_key))
	Check("whitelistVersionValue", int(_body.get("version", 0)) == SaveStore.SAVE_VERSION)
	Check("whitelistKeyCount9", _body.size() == 9)
	Check("whitelistNoBattlefield", not _body.has("battlefield"))
	Check("writtenRemotePath", written.has("remote://save"))


func CaseDirtyFirstPut(saves: SaveStore) -> void:
	Reset(saves)
	saves.SetValue("profile/name", "localEdit")
	net.getResponse = {"ok": true, "saveRev": 2, "data": {"profile": {"name": "localEdit"}}}
	var _result: Dictionary = await saves.LoadRemote()
	Check("dirtyFirstPutOk", bool(_result.get("ok", false)))
	Check("dirtyFirstPutOrder", net.ops.size() >= 2 and str(net.ops[0]) == "put" and str(net.ops[1]) == "get")
	Check("dirtyFirstPutRev", saves.SaveRev == 2)
	Check("dirtyFirstPutName", str((saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "localEdit")


func CaseRevConflict(saves: SaveStore) -> void:
	Reset(saves)
	saves.SetValue("profile/name", "loser")
	net.putResponses = [{"ok": false, "error": "revConflict", "saveRev": 9}]
	net.getResponse = {"ok": true, "saveRev": 9, "data": {"profile": {"name": "winner"}}}
	var _result: Dictionary = await saves.FlushAsync()
	Check("conflictOk", bool(_result.get("ok", false)))
	Check("conflictRev", saves.SaveRev == 9)
	Check("conflictOverwritten", str((saves.Data.get("profile", {}) as Dictionary).get("name", "")) == "winner")
	Check("conflictNotDirty", not saves.Dirty)
	Check("conflictPutThenGet", net.ops == ["put", "get"])


func CaseRateLimitedQueue(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 0.0
	saves.SetValue("flags/rate", 1)
	net.putResponses = [{"ok": false, "error": "rateLimited"}]
	var _result: Dictionary = await saves.FlushAsync()
	Check("rateOkAfterQueue", bool(_result.get("ok", false)))
	Check("rateTwoPuts", net.putCount == 2)
	Check("rateNotDirty", not saves.Dirty)
	Check("rateRev", saves.SaveRev == 1)


func CaseTimerRateLimited(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 0.0
	saves.DebounceSeconds = 0.05
	net.putResponses = [{"ok": false, "error": "rateLimited"}]
	# 只走防抖 Timer 的后台路径，不调 flush_async——429 也必须自己续传。
	saves.MarkDirty()
	var _deadline := Time.get_ticks_msec() + 5000
	while (saves.Dirty or saves.uploading) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check("timer429PutTwice", net.putCount == 2)
	Check("timer429Settled", not saves.Dirty)
	Check("timer429Rev", saves.SaveRev == 1)


func CaseTooLargeServer(saves: SaveStore) -> void:
	Reset(saves)
	saves.SetValue("flags/large", 1)
	net.putResponses = [{"ok": false, "error": "tooLarge"}]
	var _result: Dictionary = await saves.FlushAsync()
	Check("server413OkFalse", not bool(_result.get("ok", true)))
	Check("server413Error", str(_result.get("error", "")) == "tooLarge")
	Check("server413KeepsDirty", saves.Dirty)
	Check("server413OnePut", net.putCount == 1)
	saves.debounce.stop()
	saves.Dirty = false


func CaseTooLargeLocal(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 0.0
	(saves.Data["flags"] as Dictionary)["blob"] = "A".repeat(300 * 1024)
	saves.Dirty = true
	saves.debounce.stop()
	var _accepted := saves.Flush()
	Check("local413Rejected", not _accepted)
	Check("local413NoPut", net.putCount == 0)
	Check("local413KeepsDirty", saves.Dirty)
	(saves.Data["flags"] as Dictionary).erase("blob")
	saves.Dirty = false


func CasedebounceCoalesce(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 0.0
	saves.DebounceSeconds = 0.05
	saves.MarkDirty()
	saves.MarkDirty()
	saves.MarkDirty()
	var _deadline := Time.get_ticks_msec() + 5000
	while saves.Dirty and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check("debounceSinglePut", net.putCount == 1)
	Check("debounceSettled", not saves.Dirty)


func CaseThrottle(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 1.0
	saves.SetValue("flags/throttle", 1)
	var _first: Dictionary = await saves.FlushAsync()
	Check("throttleFirstOk", bool(_first.get("ok", false)))
	Check("throttleFirstCount", net.putCount == 1)
	saves.SetValue("flags/throttle", 2)
	var _accepted := saves.Flush()
	Check("throttleFlushAccepted", _accepted)
	Check("throttleSecondNotYet", net.putCount == 1)
	var _second: Dictionary = await saves.FlushAsync()
	Check("throttleSecondOk", bool(_second.get("ok", false)))
	Check("throttleSecondSent", net.putCount == 2)
	Check("throttleNotDirty", not saves.Dirty)
	saves.MinPutInterval = 0.0


func CaseTimeoutRetryIdempotent(saves: SaveStore) -> void:
	Reset(saves)
	saves.MinPutInterval = 0.0
	saves.SetValue("flags/idempotent", 1)
	saves.debounce.stop()
	net.putResponses = [{"ok": false, "error": "timeout"}]
	var _first: Dictionary = await saves.FlushAsync()
	saves.debounce.stop()
	Check("idemTimeoutFirstFailed", not bool(_first.get("ok", true)))
	Check("idemTimeoutFirstCount", net.putCount == 1)
	var _second: Dictionary = await saves.FlushAsync()
	saves.debounce.stop()
	Check("idemTimeoutSecondOk", bool(_second.get("ok", false)))
	Check("idemTimeoutTwoPuts", net.putCount == 2)
	Check("idemTimeoutIdsNonEmpty", net.putRequestIds.size() == 2 and str(net.putRequestIds[0]) != "" and str(net.putRequestIds[1]) != "")
	Check("idemTimeoutSameId", net.putRequestIds.size() == 2 and str(net.putRequestIds[0]) == str(net.putRequestIds[1]))
	Check("idemTimeoutEditKept", int((saves.Data.get("flags", {}) as Dictionary).get("idempotent", 0)) == 1)
	Check("idemTimeoutRevOne", saves.SaveRev == 1)
	Check("idemTimeoutNotDirty", not saves.Dirty)
	saves.SetValue("flags/idempotent", 2)
	saves.debounce.stop()
	var _third: Dictionary = await saves.FlushAsync()
	saves.debounce.stop()
	Check("idemNewEditOk", bool(_third.get("ok", false)))
	Check("idemNewEditNewId", net.putRequestIds.size() == 3 and str(net.putRequestIds[2]) != "" and str(net.putRequestIds[2]) != str(net.putRequestIds[0]))


func CaseNoNet(saves: SaveStore) -> void:
	Reset(saves)
	Kernel.Services.Unregister(NET_ID)
	saves.Dirty = true
	saves.debounce.stop()
	var _accepted := saves.Flush()
	Check("noNetFlushFalse", not _accepted)
	Check("noNetNoPut", net.putCount == 0)
	var _result: Dictionary = await saves.LoadRemote()
	Check("noNetLoadOffline", not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "offline")
	saves.Dirty = false
	Kernel.Services.Register(NET_ID, net)


func CaseRevConflictFrozenGuard(saves: SaveStore) -> void:
	Reset(saves)
	saves.SetValue("profile/name", "staleLocal")
	saves.revConflictFrozen = true
	var _res: Dictionary = await saves.FlushAsync()
	Check("frozenBlocksUpload", not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "revConflict")
	Check("frozenZeroPuts", net.putCount == 0)
	Check("terminalErrorsContainsRevConflict", SaveStore.TERMINAL_UPLOAD_ERRORS.has("revConflict"))
	Check("terminalErrorsContainsAccountBanned", SaveStore.TERMINAL_UPLOAD_ERRORS.has("accountBanned"))
	Check("terminalErrorsContainsMinorRestricted", SaveStore.TERMINAL_UPLOAD_ERRORS.has("minorRestricted"))
	saves.revConflictFrozen = false


func Reset(saves: SaveStore, hydrated := true) -> void:
	saves.debounce.stop()
	saves.Data = saves.DefaultData()
	saves.Dirty = false
	saves.SaveRev = 0
	saves.hydrated = hydrated
	saves.changeSeq = 0
	saves.lastPutMsec = -1000000
	saves.uploading = false
	saves.pendingRequestId = ""
	saves.pendingChangeSeq = -1
	saves.revConflictFrozen = false
	net.getResponse = {"ok": false, "error": "noSave"}
	net.putResponses.clear()
	net.ops.clear()
	net.getCount = 0
	net.putCount = 0
	net.lastPutRev = -1
	net.lastPutBody = {}
	net.lastPutRequestId = ""
	net.putRequestIds.clear()
	net.serverRev = 0


func OnWritten(path: String) -> void:
	written.append(path)


func SaveFiles() -> Array:
	var _names: Array = []
	var _dir := DirAccess.open("user://saves")
	if _dir == null:
		return _names
	_dir.list_dir_begin()
	var _entry := _dir.get_next()
	while _entry != "":
		if not _dir.current_is_dir():
			_names.append(_entry)
		_entry = _dir.get_next()
	_dir.list_dir_end()
	_names.sort()
	return _names


func HasTmp(names: Array) -> bool:
	for _name in names:
		if str(_name).ends_with(".tmp"):
			return true
	return false


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
