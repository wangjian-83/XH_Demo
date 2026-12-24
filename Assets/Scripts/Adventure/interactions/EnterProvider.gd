extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 建筑和城镇进入提供器, 物件带 sceneId 就直接进 .

# 冒险模型定义, 用于判断哪些道具是城内建筑 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")


# 认领城镇, 建筑, 洞（副本FB）入口, 以及城内建筑和神龛类道具 .
func Matches(obj: Dictionary) -> bool:
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "town" or _type == "building" or _type == "cave":
		return true
	if _type != "prop":
		return false
	# 取道具变体名 .
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.CITY_BUILDINGS.has(_variant) or _variant == "shrine"


# 执行进入, 派发进房请求事件 .
func Interact(service, obj: Dictionary, heroCell: Vector2i) -> bool:
	# 进房间留一行日志, 复报从背后进房时直接看是哪个物件和从哪一格触发 .
	print("ENTER_ROOM id=%s variant=%s heroCell=%s" % [
		str(obj.get("id", "")), str(obj.get("variant", "")), str(heroCell)])
	# 取显示名, 没写时用建筑 .
	var _display := str(obj.get("name", "建筑"))
	# 取物件自带的场景编号 .
	var _objScene := str(obj.get("sceneId", ""))
	# 取事件通道 .
	var _events = service.Events()
	if not _objScene.is_empty():
		if _events == null:
			service.Notify("进入「%s」：没有事件通道" % _display)
			return true
		# 物件自带场景时直接派发进房请求 .
		_events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
			"scenePath": _objScene,
			"kind": "scene",
			"building": obj,
		})
		return true
	# 洞查副本表, 建筑查建筑表/interactables
	var _entry: Dictionary
	if str(obj.get("type", "")) == "cave":
		_entry = CaveEntry(service, obj)
	else:
		_entry = BuildingEntry(service, obj)
	if _entry.is_empty():
		service.Notify("进入「%s」：没配场景" % _display)
		return true
	# 取场景模式, 默认固定场景 .
	var _mode := str(_entry.get("sceneMode", "fixed"))
	# 取要进入的场景编号 .
	var _sceneId := str(_entry.get("sceneId", ""))
	if _sceneId.is_empty():
		service.Notify("进入「%s」：没配场景" % _display)
		return true
	# 没有事件通道时提示并返回 .
	if _events == null:
		service.Notify("进入「%s」：没有事件通道" % _display)
		return true
	# 派发进房请求事件, 随机模式按世界地图进 .
	_events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
		"scenePath": _sceneId,
		"kind": "worldMap" if _mode == "random" else "scene",
		"building": obj,
	})
	return true


# 取建筑表行, 先查地图物件里的 buildings, 再查数据表 .
func BuildingEntry(service, obj: Dictionary) -> Dictionary:
	# 物件上的身份键: 变体名, 类型, 显示名 (随机地图面板存的是建筑行的 tag 或名称)
	var _ids: Array = []
	for _rawKey in [obj.get("variant", ""), obj.get("type", ""), obj.get("name", "")]:
		var _keyText := str(_rawKey).strip_edges()
		if not _keyText.is_empty() and not _ids.has(_keyText):
			_ids.append(_keyText)
	# 取地图物件里的建筑列表 .
	var _rows: Variant = service.Interactables().get("buildings", [])
	if _rows is Array:
		# 遍历地图物件里的建筑条目 .
		for _raw in _rows:
			if _raw is Dictionary and _ids.has(str((_raw as Dictionary).get("buildingId", "")).strip_edges()):
				# 当前建筑条目 .
				var _entry: Dictionary = _raw
				if not str(_entry.get("sceneId", "")).is_empty():
					return _entry
	# 再遍历数据表里的建筑行 .
	for _raw in service.DataBuildings():
		if not (_raw is Dictionary):
			continue
		# 当前建筑行 .
		var _row: Dictionary = _raw
		# 行的身份键任一与物件身份对上即可: 变体名, tag, 名称, id
		var _matched := false
		for _rowField in ["variant", "tag", "name", "id"]:
			if _ids.has(str(_row.get(_rowField, "")).strip_edges()):
				_matched = true
				break
		# 没配室内场景的行不算可访问, 避免入口挂上去又说没场景 .
		if _matched and not str(_row.get("sceneId", "")).is_empty():
			return _row
	return {}


# 取副本表行, 按物件记录的 caveId 匹配 tag/名称, 兼容场景变体
func CaveEntry(service, obj: Dictionary) -> Dictionary:
	var _id := str(obj.get("caveId", "")).strip_edges()
	if _id.is_empty():
		_id = str(obj.get("variant", "")).strip_edges()
	for _raw in service.DataCaves():
		if not (_raw is Dictionary):
			continue
		# 当前副本行
		var _row: Dictionary = _raw
		var _key := str(_row.get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			_key = str(_row.get("id", "")).strip_edges()
		if (_key == _id or str(_row.get("variant", "")).strip_edges() == _id) \
				and not str(_row.get("sceneId", "")).is_empty():
			return _row
	return {}
