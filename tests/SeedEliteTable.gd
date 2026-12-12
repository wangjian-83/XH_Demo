extends SceneTree

## 通过数据编辑器保存链补精英表首行（敌方英雄测试队）。
## 运行：godot --headless --path . --script res://tests/SeedEliteTable.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _rows: Variant = _store.GetData("elites")
	if not (_rows is Array):
		print("ELITES missing")
		quit(1)
		return
	var _list: Array = _rows
	var _hasRow := false
	for _raw in _list:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == "enemyHero01":
			_hasRow = true
	if not _hasRow:
		_list.append({
			"id": 1,
			"tag": "enemyHero01",
			"name": "敌方英雄测试队",
			"desc": "固定刷出的敌方英雄队伍",
			"leader": "妖姬",
			"members": ["无面剑主", "无面剑主", "麒麟"],
			"memberMode": "random",
			"memberMin": 1,
			"memberMax": 3,
			"engageMode": "passive",
			"respawnDays": 0,
		})
	var _saved: Dictionary = _store.SaveTable("elites")
	print("ELITES ", _saved)
	quit(0 if bool(_saved.get("ok", false)) else 1)