extends Node

## 旧背包格号迁移探针：v1 的 8×5=40 每包 -> v2 的 9×5=45，包内位置不变。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	var _previous := str(Kernel.Saves.SlotId)
	var _path := "bagMigrationProbe"
	var _filePath := "user://saves/%s.json" % _path
	var _file := FileAccess.open(_filePath, FileAccess.WRITE)
	_file.store_string(JSON.stringify({
		"version": 1,
		"board": [
			{"defId": "木材", "qty": 1, "slot": 40, "uid": "oldBag1Slot0"},
			{"defId": "石料", "qty": 1, "slot": 319, "uid": "oldBag7Slot39"},
		],
	}))
	_file.close()
	Kernel.Saves.SlotId = _path
	Kernel.Saves.LoadGame()
	var _stacks: Array = Kernel.Saves.Data.get("board", [])
	var _bag1Slot := int((_stacks[0] as Dictionary).get("slot", -1))
	var _bag7Slot := int((_stacks[1] as Dictionary).get("slot", -1))
	print("[BAG_MIGRATION] version=%s bag1=%d bag7=%d" % [
		str(Kernel.Saves.Data.get("version")), _bag1Slot, _bag7Slot])
	var _passed := int(Kernel.Saves.Data.get("version", 0)) == 2 and _bag1Slot == 45 and _bag7Slot == 354
	print("[BAG_MIGRATION] %s" % ("PASS" if _passed else "FAIL"))
	Kernel.Saves.SlotId = _previous
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_filePath))
	get_tree().quit(0 if _passed else 1)
