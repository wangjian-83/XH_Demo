
class_name SaveStore
extends Node


signal Loaded(saveData: Dictionary)

signal Written(path: String)

signal UploadSettled(result: Dictionary)


const SAVE_VERSION := 4


const REMOTE_PATH := "remote://save"


const UPLOAD_KEYS := ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "settings", "version"]


const REMOTE_BACKEND := preload("res://Assets/Scripts/Core/save/RemoteBackend.gd")


var Data: Dictionary = {}

var SlotId := "slot0"

var Dirty := false

var SaveRev := 0

var Backend: RefCounted

var ChangeSink: Callable


var DebounceSeconds := 20.0

var UrgentDebounceSeconds := 0.5

var MinPutInterval := 5.0


var debounce: Timer

var lastPutMsec := -1000000

var uploading := false

var changeSeq := 0

var settleCount := 0

var lastSettle: Dictionary = {}

var hydrated := false

var offline := false

var uploadWasOk := true



func _ready() -> void:
	Backend = REMOTE_BACKEND.new()
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.timeout.connect(OnDebounceTimeout)
	add_child(debounce)
	SubscribeKeyEvents()



func SavePath() -> String:
	return REMOTE_PATH



func IsHydrated() -> bool:
	return hydrated



func LoadGame() -> Dictionary:
	if Data.is_empty():
		Data = DefaultData()
	Loaded.emit(Data)
	return Data



func LoadRemote() -> Dictionary:
	if OfflineTestEnabled():
		if offline:
			Loaded.emit(Data)
			return {"ok": true, "created": false, "saveRev": SaveRev, "data": Data, "offline": true}
		Data = DefaultData()
		Dirty = false
		SaveRev = 0
		hydrated = true
		offline = true
		print("[OFFLINE] default save")
		Loaded.emit(Data)
		DispatchPlayerLoaded(true)
		return {"ok": true, "created": true, "saveRev": 0, "data": Data, "offline": true}
	if Backend == null:
		return {"ok": false, "error": "offline"}
	if Dirty and hydrated:
		var _pushed: Dictionary = await FlushAsync()
		if not bool(_pushed.get("ok", false)):
			return {"ok": false, "error": str(_pushed.get("error", "uploadFailed"))}
	debounce.stop()
	var _resp: Dictionary = await Backend.LoadRemote()
	if bool(_resp.get("ok", false)):
		var _raw: Variant = _resp.get("data", {})
		var _cloud: Dictionary = {}
		if _raw is Dictionary:
			_cloud = _raw as Dictionary
		Data = MergeDefaults(DefaultData(), _cloud)
		Dirty = false
		SaveRev = int(_resp.get("saveRev", 0))
		hydrated = true
		Migrate()
		Loaded.emit(Data)
		DispatchPlayerLoaded(false)
		return {"ok": true, "created": false, "saveRev": SaveRev, "data": Data}
	var _error := str(_resp.get("error", "unknown"))
	if _error == "noSave":
		Data = DefaultData()
		Dirty = false
		SaveRev = 0
		hydrated = true
		Loaded.emit(Data)
		DispatchPlayerLoaded(true)
		return {"ok": true, "created": true, "saveRev": 0, "data": Data}
	return {"ok": false, "error": _error}



func MarkDirty() -> void:
	if ChangeSink.is_valid():
		ChangeSink.call()
	Touch()
	Schedule(DebounceSeconds)



func Flush() -> bool:
	if offline:
		return true
	if not Dirty:
		return true
	var _encoded := JSON.stringify(UploadBody())
	if _encoded.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		push_error("存档超过 256KB，已阻止上传")
		Toast("存档过大，无法上传，请清理背包", "error")
		return false
	if Backend == null or not Backend.Available():
		return false
	debounce.stop()
	StartUpload()
	return true



func FlushAsync() -> Dictionary:
	if offline:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	debounce.stop()
	for _i in range(8):
		if not Dirty and not uploading:
			return {"ok": true, "uploaded": false, "saveRev": SaveRev}
		var _result: Dictionary = await SettleOnce()
		if bool(_result.get("ok", false)) and not Dirty:
			return _result
		if not bool(_result.get("ok", false)) and not bool(_result.get("queued", false)):
			return _result
	return {"ok": not Dirty, "saveRev": SaveRev}



func SettleOnce() -> Dictionary:
	var _before := settleCount
	if not uploading:
		if not Dirty:
			return {"ok": true, "uploaded": false, "saveRev": SaveRev}
		StartUpload()
		if settleCount > _before:
			return lastSettle
		if not uploading:
			return {"ok": false, "error": "offline", "saveRev": SaveRev}
	return await UploadSettled



func Reset() -> void:
	Data = DefaultData()
	Dirty = true
	changeSeq += 1
	hydrated = true
	Flush()
	Loaded.emit(Data)



func GetValue(path: String, fallback: Variant = null) -> Variant:
	var _parts := path.split("/", false)
	var _cursor: Variant = Data
	for _part in _parts:
		if _cursor is Dictionary and (_cursor as Dictionary).has(_part):
			_cursor = (_cursor as Dictionary)[_part]
		else:
			return fallback
	return _cursor



func SetValue(path: String, value: Variant) -> void:
	var _parts := path.split("/", false)
	if _parts.is_empty():
		return
	var _cursor: Dictionary = Data
	for _i in range(_parts.size() - 1):
		var _part := _parts[_i]
		if not _cursor.has(_part) or not (_cursor[_part] is Dictionary):
			_cursor[_part] = {}
		_cursor = _cursor[_part]
	_cursor[_parts[_parts.size() - 1]] = value
	MarkDirty()



func UploadBody() -> Dictionary:
	var _body: Dictionary = {}
	for _key in UPLOAD_KEYS:
		if Data.has(_key):
			_body[_key] = Data[_key]
	return _body



func Touch() -> void:
	Dirty = true
	changeSeq += 1



func SubscribeKeyEvents() -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	var _topics: Array = [
		Topics.ITEM_OBTAINED,
		Topics.CURRENCY_CHANGED,
		Topics.PROFILE_CHANGED,
		Topics.BATTLE_FINISHED,
	]
	for _topic in _topics:
		Kernel.Events.Subscribe(_topic, OnKeyEvent, 0, false, self)



func OnKeyEvent(_payload: Variant) -> void:
	Touch()
	Schedule(UrgentDebounceSeconds)



func Schedule(seconds: float) -> void:
	if not is_instance_valid(debounce) or uploading:
		return
	debounce.start(maxf(0.01, seconds))



func OnDebounceTimeout() -> void:
	StartUpload()



func StartUpload() -> void:
	if offline or uploading or not Dirty:
		return
	uploading = true
	UploadDriver()



func UploadDriver() -> void:
	var _result: Dictionary = await UploadOnce()
	uploading = false
	lastSettle = _result
	settleCount += 1
	
	if bool(_result.get("ok", false)):
		uploadWasOk = true
	elif str(_result.get("error", "")) != "tooLarge" and uploadWasOk:
		uploadWasOk = false
		Toast("存档上传失败，正在重试", "warn")
	UploadSettled.emit(_result)
	if not Dirty:
		return
	
	if str(_result.get("error", "")) == "tooLarge":
		return
	
	if bool(_result.get("queued", false)):
		Schedule(MinPutInterval)
		return
	Schedule(DebounceSeconds)



func UploadOnce() -> Dictionary:
	if offline:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	if not Dirty:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	var _body := UploadBody()
	var _encoded := JSON.stringify(_body)
	if _encoded.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		push_error("存档超过 256KB，已阻止上传")
		Toast("存档过大，无法上传，请清理背包", "error")
		return {"ok": false, "error": "tooLarge", "saveRev": SaveRev}
	if Backend == null or not Backend.Available():
		return {"ok": false, "error": "offline", "saveRev": SaveRev}
	var _waitMsec := ThrottleRemainingMsec()
	if _waitMsec > 0:
		await WaitMsec(_waitMsec)
	var _seq := changeSeq
	lastPutMsec = Time.get_ticks_msec()
	var _resp: Dictionary = await Backend.Upload(SaveRev, _body)
	if bool(_resp.get("ok", false)):
		SaveRev = int(_resp.get("saveRev", SaveRev + 1))
		if changeSeq == _seq:
			Dirty = false
		Written.emit(REMOTE_PATH)
		return {"ok": true, "uploaded": true, "saveRev": SaveRev}
	var _error := str(_resp.get("error", "unknown"))
	if _error == "revConflict":
		var _pulled: Dictionary = await Backend.LoadRemote()
		if not bool(_pulled.get("ok", false)):
			return {"ok": false, "error": str(_pulled.get("error", "unknown")), "saveRev": SaveRev}
		var _raw: Variant = _pulled.get("data", {})
		var _cloud: Dictionary = {}
		if _raw is Dictionary:
			_cloud = _raw as Dictionary
		Data = MergeDefaults(DefaultData(), _cloud)
		Dirty = false
		SaveRev = int(_pulled.get("saveRev", 0))
		hydrated = true
		Migrate()
		Loaded.emit(Data)
		DispatchPlayerLoaded(false)
		return {"ok": true, "uploaded": false, "conflict": true, "saveRev": SaveRev}
	if _error == "rateLimited":
		return {"ok": false, "error": "rateLimited", "queued": true, "saveRev": SaveRev}
	if _error == "invalidToken" or _error == "notAuthed":
		var _relogged := await TryRelogin()
		if _relogged:
			var _retry: Dictionary = await Backend.Upload(SaveRev, _body)
			if bool(_retry.get("ok", false)):
				SaveRev = int(_retry.get("saveRev", SaveRev + 1))
				if changeSeq == _seq:
					Dirty = false
				Written.emit(REMOTE_PATH)
				return {"ok": true, "uploaded": true, "saveRev": SaveRev, "relogged": true}
			return {"ok": false, "error": str(_retry.get("error", "invalidToken")), "saveRev": SaveRev}
		return {"ok": false, "error": "invalidToken", "saveRev": SaveRev}
	
	if _error == "tooLarge":
		Toast("存档过大，无法上传，请清理背包", "error")
	return {"ok": false, "error": _error, "saveRev": SaveRev}



func TryRelogin() -> bool:
	if not is_instance_valid(Kernel) or Kernel.Services == null:
		return false
	if not Kernel.Services.Has(ConstDefine.SERVICE_ACCOUNT):
		return false
	var _account: Variant = Kernel.Services.Require(ConstDefine.SERVICE_ACCOUNT)
	if _account == null or not _account.has_method("Login"):
		return false
	var _res: Dictionary = await _account.call("Login")
	return bool(_res.get("ok", false))



func DispatchPlayerLoaded(created: bool) -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	Kernel.Events.Dispatch(Topics.PLAYER_LOADED, {"created": created, "saveRev": SaveRev})



func Toast(text: String, kind: String) -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	Kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})



func ThrottleRemainingMsec() -> int:
	var _interval := int(round(MinPutInterval * 1000.0))
	if _interval <= 0:
		return 0
	var _elapsed := Time.get_ticks_msec() - lastPutMsec
	return maxi(0, _interval - _elapsed)



func WaitMsec(msec: int) -> void:
	await get_tree().create_timer(float(msec) / 1000.0).timeout



func OfflineTestEnabled() -> bool:
	if not is_instance_valid(Kernel) or Kernel.Config == null:
		return false
	var _cfg: Dictionary = Kernel.Config.Config()
	var _debugCfg: Variant = _cfg.get("debug", {})
	return _debugCfg is Dictionary and bool((_debugCfg as Dictionary).get("offlineTest", false))



func DefaultData() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"profile": {
			"name": "领主",
			"level": 1,
			"exp": 0,
			"openid": "",
			"createdAt": Time.get_unix_time_from_system(),
			"currencies": {"gold": 120, "shard": 30, "energy": 99, "energyMax": 99, "enchantDust": 6},
		},
		"inventory": [],
		"board": [],
		"cube": [],
		"meta": {
			"team": ["剑客", "蚌精", "狐灵"],
			"heroes": {
				"剑客": {"level": 1, "exp": 0},
				"蚌精": {"level": 1, "exp": 0},
				"狐灵": {"level": 1, "exp": 0},
			},
			"equipment": {},
			"heartMethods": {},
			"artifacts": [],
			"talents": [],
			"unlockedSkills": [],
			"equipped": DefaultEquipped(),
			"activeArtifact": "",
			"activeTalents": [],
			"heartProgress": {},
			"craftLearned": [],
		},
		"battlefield": {
			"runs": {},
			"cleared": [],
		},
		"flags": {},
		"settings": {
			
			"music": true,
			"sfx": true,
			"musicVolume": ConstDefine.AUDIO_MUSIC_DEFAULT,
			"sfxVolume": ConstDefine.AUDIO_SFX_DEFAULT,
			"battleSpeed": 1.0,
			"autoBattle": true,
			"skillConfirm": true,
			"moveMode": "click",
		},
		"statistics": {
			"merges": 0,
			"battles": 0,
			"wins": 0,
			"scans": 0,
		},
	}



func DefaultEquipped() -> Dictionary:
	var _entry := {
		"weapon": "", "weaponOff": "", "helmet": "", "shoulderL": "", "shoulderR": "",
		"armor": "", "gloveL": "", "gloveR": "", "belt": "", "legs": "", "boots": "",
		"necklace": "", "ring": "", "bracelet": "",
		"hearts": [],
	}
	var _result: Dictionary = {}
	for _heroId in ["剑客", "蚌精", "狐灵"]:
		_result[_heroId] = _entry.duplicate(true)
	return _result



func MergeDefaults(defaults: Dictionary, loadedData: Dictionary) -> Dictionary:
	var _result := defaults.duplicate(true)
	for _key in loadedData.keys():
		var _value: Variant = loadedData[_key]
		if _value is Dictionary and _result.has(_key) and _result[_key] is Dictionary:
			_result[_key] = MergeDefaults(_result[_key], _value)
		else:
			_result[_key] = _value
	return _result



func Migrate() -> void:
	var _version := int(Data.get("version", 0))
	if _version < 1:
		Data["version"] = SAVE_VERSION
		MarkDirty()
	if _version < 2:
		MigrateBagSlots()
		Data["version"] = SAVE_VERSION
		MarkDirty()
	if _version < 3:
		MigrateStackBoard()
		Data["version"] = SAVE_VERSION
		MarkDirty()



func MigrateBagSlots() -> void:
	var _stacks: Array = Data.get("board", [])
	for _raw in _stacks:
		if not (_raw is Dictionary):
			continue
		var _stack := _raw as Dictionary
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= 320:
			continue
		var _bag := floori(float(_slot) / 40.0)
		_stack["slot"] = _bag * 45 + _slot % 40



func MigrateStackBoard() -> void:
	var _stacks: Array = Data.get("board", [])
	var _byDef: Dictionary = {}
	var _merged: Array = []
	for _raw in _stacks:
		if not (_raw is Dictionary):
			continue
		var _stack := _raw as Dictionary
		var _defId := str(_stack.get("defId", ""))
		if _defId.is_empty():
			continue
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, 99)
		if not _byDef.has(_defId):
			_byDef[_defId] = _stack
			_merged.append(_stack)
			continue
		var _target: Dictionary = _byDef[_defId]
		var _room := 99 - int(_target.get("qty", 0))
		var _add := mini(int(_stack.get("qty", 0)), _room)
		if _add > 0:
			_target["qty"] = int(_target.get("qty", 0)) + _add
			_stack["qty"] = int(_stack.get("qty", 0)) - _add
		if int(_stack.get("qty", 0)) > 0:
			_byDef[_defId] = _stack
			_merged.append(_stack)
	Data["board"] = _merged
