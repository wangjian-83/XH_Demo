extends SceneTree

## 只读检查当前跑局快照：尺寸、组定义、NPC 数量与坐标。

const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")


func _initialize() -> void:
	var _store = RUN_SNAPSHOT.new()
	var _snap: Dictionary = _store.load()
	if _snap.is_empty():
		print("RUN_SNAPSHOT empty")
		quit(0)
		return
	var _map: Dictionary = _snap.get("map", {})
	var _groups: Array = _map.get("groups", [])
	var _objects: Array = _map.get("objects", [])
	var _npcs: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "npc":
			_npcs.append(_raw)
	print("RUN_SNAPSHOT size=%d,%d seed=%s groups=%d npcs=%d" % [
		int(_map.get("width", 0)), int(_map.get("height", 0)), str(_map.get("seed", "")),
		_groups.size(), _npcs.size()])
	for _raw in _groups:
		if _raw is Dictionary:
			print("RUN_SNAPSHOT group=%s fixed=%s anchor=%s,%s elements=%d" % [
				str((_raw as Dictionary).get("id", "")), str((_raw as Dictionary).get("fixed", false)),
				str((_raw as Dictionary).get("x", "")), str((_raw as Dictionary).get("y", "")),
				((_raw as Dictionary).get("elements", []) as Array).size()])
	for _raw in _npcs:
		var _obj: Dictionary = _raw
		print("RUN_SNAPSHOT npc=%s group=%s pos=%d,%d" % [
			str(_obj.get("variant", "")), str(_obj.get("group", "")),
			int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
	quit(0)
