extends SceneTree

## 只读复现：完整 1024 生成流程是否执行落组。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")


func _initialize() -> void:
	var _doc = MAP_DOC.new()
	if not _doc.open():
		printerr("地图模板打开失败")
		quit(1)
		return
	var _options: Dictionary = _doc._options()
	_options["width"] = 1024
	_options["height"] = 1024
	_options["seed"] = 12345
	print("GEN_1024_INPUT groups=%d size=%d,%d" % [
		(_options.get("groups", []) as Array).size(), int(_options["width"]), int(_options["height"])])
	var _job: Variant = GEN.CreateJob(_options)
	var _steps := 0
	while not bool(_job.get("done")):
		_job.call("Step")
		_steps += 1
		if _steps > 20000:
			printerr("生成超时")
			quit(1)
			return
	var _map: Dictionary = _job.get("map")
	var _objects: Array = _map.get("objects", [])
	var _grouped := 0
	var _npcs := 0
	print("GEN_1024_RESULT steps=%d objects=%d" % [_steps, _objects.size()])
	for _raw in _objects:
		if _raw is Dictionary:
			var _obj: Dictionary = _raw
			if not str(_obj.get("group", "")).is_empty():
				_grouped += 1
				print("GEN_1024_GROUP obj=%s %s group=%s pos=%d,%d" % [
					str(_obj.get("type", "")), str(_obj.get("variant", "")), str(_obj.get("group", "")),
					int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
			if str(_obj.get("type", "")) == "npc":
				_npcs += 1
	print("GEN_1024_COUNTS grouped=%d npcs=%d" % [_grouped, _npcs])
	quit(0)
