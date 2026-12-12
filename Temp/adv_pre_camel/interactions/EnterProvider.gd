extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 建筑/城镇进入 provider,物件带 scene_id 直接进 .

# 常量: 模型定义 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")


# matches .
func Matches(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "town" or _type == "building":
		return true
	if _type != "prop":
		return false
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.CITY_BUILDINGS.has(_variant) or _variant == "shrine"


# interact .
func Interact(service, obj: Dictionary, heroCell: Vector2i) -> bool:
	# 进房间留一行日志：复报“从背后进房”时直接看是哪个物件、从哪一格触发的。
	print("ENTER_ROOM id=%s variant=%s hero_cell=%s" % [
		str(obj.get("id", "")), str(obj.get("variant", "")), str(heroCell)])
	var _display := str(obj.get("name", "建筑"))
	var _objScene := str(obj.get("sceneId", ""))
	var _events = service.Events()
	if not _objScene.is_empty():
		if _events == null:
			service.Notify("进入「%s」：没有事件通道" % _display)
			return true
		_events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
			"scenePath": _objScene,
			"kind": "scene",
			"building": obj,
		})
		return true
	var _entry := BuildingEntry(service, obj)
	if _entry.is_empty():
		service.Notify("进入「%s」：没配场景" % _display)
		return true
	var _mode := str(_entry.get("sceneMode", "fixed"))
	var _sceneId := str(_entry.get("sceneId", ""))
	if _sceneId.is_empty():
		service.Notify("进入「%s」：没配场景" % _display)
		return true
	if _events == null:
		service.Notify("进入「%s」：没有事件通道" % _display)
		return true
	_events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
		"scenePath": _sceneId,
		"kind": "WorldMap" if _mode == "random" else "scene",
		"building": obj,
	})
	return true


# buildingentry .
func BuildingEntry(service, obj: Dictionary) -> Dictionary:
	var _id := str(obj.get("variant", ""))
	if _id.is_empty():
		_id = str(obj.get("type", ""))
	var _rows: Variant = service.Interactables().get("buildings", [])
	if _rows is Array:
		for _raw in _rows:
			if _raw is Dictionary and str((_raw as Dictionary).get("buildingId", "")) == _id:
				var _entry: Dictionary = _raw
				if not str(_entry.get("sceneId", "")).is_empty():
					return _entry
				break
	for _raw in service.DataBuildings():
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _variant := str(_row.get("variant", ""))
		var _rowKey := _variant if not _variant.is_empty() else str(_row.get("tag", _row.get("name", "")))
		# 没配室内场景的行不算可访问，别让“...”挂上去又说没场景。
		if _rowKey == _id and not str(_row.get("sceneId", "")).is_empty():
			return _row
	return {}
