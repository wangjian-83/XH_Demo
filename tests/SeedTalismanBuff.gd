extends SceneTree

## 通过数据编辑器保存链把透视符/神行符改成真实日常增益。
## 运行：godot --headless --path . --script res://tests/SeedTalismanBuff.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _items: Array = _store.GetData("items")
	var _grants := {
		"talismanReveal": {"type": "buff", "buffId": "reveal", "name": "透视",
			"durationSeconds": 60.0, "mods": {}},
		"talismanSwift": {"type": "buff", "buffId": "swift", "name": "神行",
			"durationSeconds": 60.0, "mods": {"speedPct": 0.2}},
	}
	for _raw in _items:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _tag := str(_row.get("tag", ""))
		if _grants.has(_tag):
			_row["grant"] = (_grants[_tag] as Dictionary).duplicate(true)
			_row["desc"] = "双击使用，获得 60 秒%s。" % ("透视" if _tag == "talismanReveal" else "神行加速")
	var _saved: Dictionary = _store.SaveTable("items")
	print("ITEMS ", _saved)
	quit(0 if bool(_saved.get("ok", false)) else 1)
