extends Node

## 临时诊断探针（B11 回归排查）：只读解剖 user://world_cache/world.bin，
## 核对 城镇/村庄包围区里的怪，建筑 block 与红格。不改任何数据。

const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _snapshot = RUN_SNAPSHOT.new()
	var _snap: Dictionary = _snapshot.Load()
	if _snap.is_empty():
		print("PROBE empty snapshot")
		get_tree().quit(2)
		return
	var _map: Dictionary = _snap.get("map", {})
	var _objects: Array = _map.get("objects", [])
	var _tiles: Array = _map.get("tiles", [])
	var _mapW := int(_map.get("width", 0))
	var _mapH := int(_map.get("height", 0))
	print("PROBE map %dx%d objects=%d hero=%s name=%s uid=%s v=%s" % [_mapW, _mapH, _objects.size(),
		str(_snap.get("hero", null)), str(_map.get("name", "")), str(_snap.get("uid", "?")),
		str(_snap.get("v", "?"))])
	# group_anchor 类型
	var _gaKinds := {}
	for _raw in _objects:
		if _raw is Dictionary and (_raw as Dictionary).has("groupAnchor"):
			_gaKinds[type_string(typeof((_raw as Dictionary).get("groupAnchor")))] = true
	print("PROBE group_anchor runtime types: ", _gaKinds)
	var _counts := {}
	for _raw in _objects:
		if _raw is Dictionary:
			var _t := str((_raw as Dictionary).get("type", ""))
			_counts[_t] = int(_counts.get(_t, 0)) + 1
	print("PROBE counts ", _counts)

	# ---- town 数据格式 ----
	var _towns: Array = []
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "town":
			continue
		var _cluster: Variant = _o.get("cluster", [])
		var _clusterKind := ""
		if _cluster is Array and (_cluster as Array).size() > 0:
			_clusterKind = type_string(typeof((_cluster as Array)[0]))
		var _gateKind := type_string(typeof(_o.get("gate", null)))
		print("PROBE town id=%s anchor=(%d,%d) owner=%s cluster_n=%d cluster[0]=%s kind=%s gate=%s kind=%s expected=%s" % [
			str(_o.get("id", "")), int(_o.get("x", -1)), int(_o.get("y", -1)), str(_o.get("owner", "")),
			(_cluster as Array).size() if _cluster is Array else -1,
			str((_cluster as Array)[0]) if _cluster is Array and (_cluster as Array).size() > 0 else "none",
			_clusterKind, str(_o.get("gate", null)), _gateKind, str(_o.get("clusterExpected", "?"))])
		_towns.append(_o)

	# ---- 按 SettlementRects 同口径算城矩形 ----
	var _shapes: Dictionary = INTERACT_SHAPES.LoadShapes()
	print("PROBE shapes loaded keys=%d" % _shapes.size())
	var _townRects: Array = []
	for _o in _towns:
		_townRects.append(TownRect(_o))
	var _cellAnyInputKinds := {}
	for _o in _towns:
		var _cluster: Variant = _o.get("cluster", [])
		if _cluster is Array:
			for _rawCell in _cluster:
				_cellAnyInputKinds[type_string(typeof(_rawCell))] = true
	print("PROBE town cluster cell runtime types: ", _cellAnyInputKinds)

	# ---- 城矩形内怪 ----
	var _inTown := 0
	var _samples: Array = []
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "monster":
			continue
		var _cell := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		for _rect in _townRects:
			if (_rect as Rect2i).has_point(_cell):
				_inTown += 1
				if _samples.size() < 25:
					_samples.append("(%d,%d) id=%s enemy=%s group=%s" % [_cell.x, _cell.y,
						str(_o.get("id", "")), str(_o.get("enemyId", "")), str(_o.get("group", ""))])
				break
	print("PROBE monsters total=%d inside_town_rects=%d" % [int(_counts.get("monster", 0)), _inTown])
	for _s in _samples:
		print("PROBE in-town monster ", _s)

	# ---- 建筑 block 与红格 ----
	var _noBlockProps := []
	var _noShapeProps := []
	var _noBlockedProps := []
	var _buildingTotal := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "prop":
			continue
		var _variant := str(_o.get("variant", ""))
		if not MODEL.CITY_BUILDINGS.has(_variant) and not MODEL.BUILDING_PROPS.has(_variant) \
				and _variant != "paifang" and _variant != "watchtower":
			continue
		_buildingTotal += 1
		if not bool(_o.get("block", false)):
			if _noBlockProps.size() < 20:
				_noBlockProps.append("%s@(%d,%d) group=%s" % [_variant, int(_o.get("x", -1)),
					int(_o.get("y", -1)), str(_o.get("group", ""))])
		var _key := INTERACT_SHAPES.KeyOf(_o)
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, _key)
		if _shape.is_empty():
			if _noShapeProps.size() < 20:
				_noShapeProps.append("%s key=%s" % [_variant, _key])
		elif (INTERACT_SHAPES.BlockedOf(_shape) as Array).is_empty():
			if _noBlockedProps.size() < 20:
				_noBlockedProps.append("%s key=%s" % [_variant, _key])
	print("PROBE buildings=%d no_block=%d no_shape=%d no_blocked=%d" % [
		_buildingTotal, _noBlockProps.size(), _noShapeProps.size(), _noBlockedProps.size()])
	for _s in _noBlockProps:
		print("PROBE no_block ", _s)
	for _s in _noShapeProps:
		print("PROBE no_shape ", _s)
	for _s in _noBlockedProps:
		print("PROBE no_blocked ", _s)

	# ---- 组：成员类型与怪-锚点距离 ----
	var _groupsInfo := {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		var _gid := str(_o.get("group", ""))
		if _gid.is_empty():
			continue
		var _info: Dictionary = _groupsInfo.get(_gid, {"anchor": _o.get("groupAnchor", null),
			"members": {}, "monsters": []})
		var _m: Dictionary = _info["members"]
		var _t := str(_o.get("type", ""))
		_m[_t] = int(_m.get(_t, 0)) + 1
		if _t == "monster":
			(_info["monsters"] as Array).append(Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1))))
		_groupsInfo[_gid] = _info
	for _gid in _groupsInfo:
		var _info: Dictionary = _groupsInfo[_gid]
		var _anchor := CellAny(_info["anchor"])
		var _near := 0
		for _cell in (_info["monsters"] as Array):
			if _anchor.x >= 0 and maxi(absi((_cell as Vector2i).x - _anchor.x),
					absi((_cell as Vector2i).y - _anchor.y)) <= 12:
				_near += 1
		print("PROBE group %s anchor=%s members=%s monsters_within12=%d" % [
			_gid, str(_anchor), str(_info["members"]), _near])

	# ---- 怪离城镇平均距离（验证“遍地刷怪”是否口径变化） ----
	var _far := 0
	var _near := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "monster":
			continue
		var _cell := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		var _best := 1 << 30
		for _o2 in _towns:
			var _tc := Vector2i(int(_o2.get("x", -1)), int(_o2.get("y", -1)))
			_best = mini(_best, maxi(absi(_cell.x - _tc.x), absi(_cell.y - _tc.y)))
		if _best <= 6:
			_near += 1
		elif _best > 40:
			_far += 1
	print("PROBE monsters within6_of_town=%d far>40=%d" % [_near, _far])
	print("PROBE DONE")
	get_tree().quit(0)


func TownRect(town: Dictionary) -> Rect2i:
	var _margin := 3
	var _cell := Vector2i(int(town.get("x", -1)), int(town.get("y", -1)))
	var _mn := _cell
	var _mx := _cell
	var _cluster: Variant = town.get("cluster", [])
	if _cluster is Array:
		for _rawCell in (_cluster as Array):
			var _c := CellAny(_rawCell)
			if _c.x >= 0:
				_mn.x = mini(_mn.x, _c.x)
				_mn.y = mini(_mn.y, _c.y)
				_mx.x = maxi(_mx.x, _c.x)
				_mx.y = maxi(_mx.y, _c.y)
	var _gate := CellAny(town.get("gate", null))
	if _gate.x >= 0:
		_mn.x = mini(_mn.x, _gate.x)
		_mn.y = mini(_mn.y, _gate.y)
		_mx.x = maxi(_mx.x, _gate.x)
		_mx.y = maxi(_mx.y, _gate.y)
	return Rect2i(_mn - Vector2i(_margin, _margin),
		Vector2i(_mx.x - _mn.x + 1 + _margin * 2, _mx.y - _mn.y + 1 + _margin * 2))


func CellAny(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	if raw is Dictionary:
		return Vector2i(int((raw as Dictionary).get("x", -1)), int((raw as Dictionary).get("y", -1)))
	if raw is String:
		# "(47, 44)" —— JSON 往返后的 Vector2i 形态
		var _text := (raw as String).strip_edges().trim_prefix("(").trim_suffix(")")
		var _parts := _text.split(",")
		if _parts.size() == 2:
			return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)
