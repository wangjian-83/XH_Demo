extends SceneTree

## 清理：自动生成装备改为恒 1 件，删除三条配方遗留的 gen_count 字段。
## 运行：godot --headless --path . --script res://tests/CleanupGenCount20261203.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _recipes: Array = _store.GetData("synthRecipes")
	var _removed := 0
	for _raw in _recipes:
		if _raw is Dictionary and (_raw as Dictionary).has("genCount"):
			(_raw as Dictionary).erase("genCount")
			_removed += 1
	print("REMOVED gen_count: ", _removed)
	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			print("VALIDATE ERROR ", _finding)
			quit(1)
			return
	print("SAVE synth_recipes ", _store.SaveTable("synthRecipes"))
	quit(0)
