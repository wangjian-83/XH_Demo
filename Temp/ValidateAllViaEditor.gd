extends SceneTree

## 最终全表校验：只读 GDEditor 数据与校验器，不写盘。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")


func _initialize() -> void:
	var _store := STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("DATA_LOAD_FAIL ", _loaded.get("errors", {}))
		quit(1)
		return
	var _findings: Array = VALIDATOR.Validate(_store.tables, _store.baseDir, {})
	var _errors := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_ERROR)
	var _warnings := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_WARNING)
	for _finding in _findings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
			print("DATA_ERROR ", _finding)
	print("DATA_VALIDATE errors=%d warnings=%d" % [_errors, _warnings])
	quit(0 if _errors == 0 else 1)
