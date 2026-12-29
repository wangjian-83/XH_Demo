extends Node

## P0-1 探针：验证上传体严格遵守 D4 白名单（任意深度不含 battlefield），
## 激活角色数据不在 meta.characters[i].characterState 重复存储，
## UploadBody() 无副作用，并输出各顶层键字节数。

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + label)
	if cond:
		passCount += 1
	else:
		fail += 1


func ContainsKeyDeep(value: Variant, targetKey: String) -> bool:
	if value is Dictionary:
		var _dict := value as Dictionary
		if _dict.has(targetKey):
			return true
		for _k in _dict.keys():
			if ContainsKeyDeep(_dict[_k], targetKey):
				return true
	elif value is Array:
		for _item in (value as Array):
			if ContainsKeyDeep(_item, targetKey):
				return true
	return false


func FindRow(meta: Dictionary, id: String) -> Dictionary:
	var _rows: Variant = meta.get("characters", [])
	if not (_rows is Array):
		return {}
	for _r in (_rows as Array):
		if _r is Dictionary and str((_r as Dictionary).get("id", "")) == id:
			return _r as Dictionary
	return {}


func Run() -> void:
	if not await Kernel.Boot():
		print("[SAVE_UPLOAD_D4] FAIL boot")
		get_tree().quit(1)
		return
	Kernel.Account.uid = -int(Time.get_ticks_usec()) - 5000
	Kernel.Account.token = "probe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.hydrated = true
	Kernel.Saves.offline = true
	Kernel.Roster.prepareLoadedCharacters(false)

	var _first: Dictionary = Kernel.Roster.Create("剑客", "d4HeroA")
	var _second: Dictionary = Kernel.Roster.Create("蚌精", "d4HeroB")
	var _idA := str(_first["id"])
	var _idB := str(_second["id"])

	# 激活 A 并写入数据 + 内存 battlefield
	Kernel.Roster.Select(_idA)
	Check(Kernel.Roster.startFreshCharacter(_idA), "startFresh A")
	DataMgr.Instance.AddItem("玄铁甲粗胚", 2)
	Kernel.Saves.Data["battlefield"] = {"runs": {"r1": {"seed": 123}}, "cleared": ["stage_1"]}
	Kernel.Roster.SetCharacterQuests({"q1": 1})

	var _rowA := FindRow(Kernel.Saves.Data["meta"], _idA)
	Check(not _rowA.has("characterState") and not _rowA.has("campState"), "active A has no characterState in meta")

	# UploadBody 无副作用检查 + 任意深度无 battlefield
	var _beforeJson := JSON.stringify(Kernel.Saves.Data)
	var _bodyA: Dictionary = Kernel.Saves.UploadBody()
	var _afterJson := JSON.stringify(Kernel.Saves.Data)
	Check(_beforeJson == _afterJson, "UploadBody is pure (no mutation)")
	Check(not ContainsKeyDeep(_bodyA, "battlefield"), "uploadBody A contains no battlefield at any depth")
	Check(not FindRow(_bodyA["meta"], _idA).has("characterState"), "uploadBody A does not duplicate active characterState")
	Check(Kernel.Saves.Data.has("battlefield"), "in-memory battlefield kept after UploadBody")

	# 切到 B：应快照 A（不含 battlefield），B 不重复
	Kernel.Roster.Select(_idB)
	Check(Kernel.Roster.startFreshCharacter(_idB), "startFresh B")
	Kernel.Saves.Data["battlefield"] = {"runs": {"r2": {"seed": 456}}, "cleared": ["stage_2"]}
	var _bodyB: Dictionary = Kernel.Saves.UploadBody()
	Check(not ContainsKeyDeep(_bodyB, "battlefield"), "uploadBody B contains no battlefield at any depth")
	var _rowAInB := FindRow(_bodyB["meta"], _idA)
	var _rowBInB := FindRow(_bodyB["meta"], _idB)
	Check(_rowAInB.has("characterState"), "inactive A keeps snapshot in meta")
	Check(not (_rowAInB["characterState"] as Dictionary).has("battlefield"), "inactive A snapshot excludes battlefield")
	Check(not _rowBInB.has("characterState") and not _rowBInB.has("campState"), "active B has no duplicate characterState")

	# 模拟旧存档带 legacyCharacterData.battlefield 与 row.characterState.battlefield
	var _legacy: Dictionary = _bodyB.duplicate(true)
	_legacy["version"] = 4
	_legacy["meta"]["legacyCharacterData"] = {"profile": {"name": "old", "currencies": {"gold": 1, "feather": 2}}, "battlefield": {"cleared": ["old"]}}
	(_rowAInB["characterState"] as Dictionary)["battlefield"] = {"cleared": ["leak"]}
	var _rowAInLegacy := FindRow(_legacy["meta"], _idA)
	_rowAInLegacy["characterState"] = (_rowAInB["characterState"] as Dictionary).duplicate(true)
	Kernel.Saves.Data = _legacy
	Kernel.Saves.Migrate()
	var _bodyMigrated: Dictionary = Kernel.Saves.UploadBody()
	Check(not ContainsKeyDeep(_bodyMigrated, "battlefield"), "migrated uploadBody strips legacy battlefield at any depth")
	Check(not FindRow(_bodyMigrated["meta"], _idB).has("characterState"), "migrated active B has no duplicate characterState")

	# 字节数统计输出（按顶层键）
	var _sizes: Dictionary = Kernel.Saves.UploadBodyKeySizes(_bodyMigrated)
	var _totalBytes := JSON.stringify(_bodyMigrated).to_utf8_buffer().size()
	var _keys := _sizes.keys()
	_keys.sort()
	print("[SAVE_UPLOAD_D4] keySizes (total=%d bytes):" % _totalBytes)
	for _k in _keys:
		print("  key %-12s = %d bytes" % [str(_k), int(_sizes[_k])])
	Check(_sizes.size() == SaveStore.UPLOAD_KEYS.size(), "keySizes covers all UPLOAD_KEYS")
	Check(not _sizes.has("battlefield"), "keySizes excludes battlefield")
	# 切换角色回 A，再确认删除 A
	Kernel.Roster.Select(_idA)
	var _stateA := Kernel.Roster.characterState(_idA)
	Check(not _stateA.is_empty() and not _stateA.has("battlefield"), "restored A state valid and excludes battlefield")
	Check(Kernel.Roster.restoreCharacterState(_idA, _stateA, false), "restoreCharacterState A ok")
	Check(not FindRow(Kernel.Saves.Data["meta"], _idA).has("characterState"), "restored active A has no duplicate")
	Check(Kernel.Roster.deleteCharacter(_idA), "deleteCharacter A ok")
	Check(Kernel.Roster.CurrentId().is_empty(), "currentId cleared after deleting active A")

	# 验证键列表来源：修改上传白名单语义核对
	var _charKeys: Array = Kernel.Roster.characterStateKeys()
	for _ck in _charKeys:
		Check(SaveStore.UPLOAD_KEYS.has(_ck), "characterStateKey %s in UPLOAD_KEYS" % str(_ck))
	Check(not _charKeys.has("battlefield"), "characterStateKeys excludes battlefield")

	print("[SAVE_UPLOAD_D4] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
