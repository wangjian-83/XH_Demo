extends SceneTree

## 通过数据编辑器保存链补战斗规则：精英装备掉落率（默认 0.3）。
## 运行：godot --headless --path . --script res://tests/SeedEliteDrop.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _rules: Variant = _store.GetData("combatRules")
	if not (_rules is Dictionary):
		print("RULES missing")
		quit(1)
		return
	var _row: Dictionary = _rules
	_row["eliteEquipDropChance"] = 0.3
	var _saved: Dictionary = _store.SaveTable("combatRules")
	print("RULES ", _saved)
	quit(0 if bool(_saved.get("ok", false)) else 1)