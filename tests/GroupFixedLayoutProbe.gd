extends Node

## 独立布置组（fixedLayout = true）探针：外接边界/相对坐标刚性/各表部件类型/整组找空地/不拆散 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const PLANNER := preload("res://Assets/Scripts/Adventure/GroupLayoutPlanner.gd")
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")

var passCount := 0
var failCount := 0


func _ready() -> void:
	Run.call_deferred()


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS " + label)
	else:
		failCount += 1
		print("  FAIL " + label)


func MakeBaseDef() -> Dictionary:
	return {
		"id": "grp_layout_probe",
		"name": "独立布阵测试组",
		"fixedLayout": true,
		"elements": [
			{"kind": "building", "variant": "inn", "x": 0, "y": 0, "npc": "1", "npcX": 5, "npcY": 2},
			{"kind": "building", "variant": "shrine", "x": 12, "y": 2},
			{"kind": "scene", "worldKey": "mountain:big", "x": 28, "y": 8},
			{"kind": "scene", "worldKey": "rock:one", "x": 22, "y": 10},
			{"kind": "npc", "npc": "1", "x": -4, "y": 6},
			{"kind": "monster", "enemy": "白泽", "heroSingle": true, "level": 5, "x": -4, "y": -4},
			{"kind": "monster", "enemy": "白泽群", "level": 6, "x": 20, "y": -4},
		],
	}


func Run() -> void:
	PLANNER.ClearCache()
	var _shapes: Dictionary = GEN.INTERACT_SHAPES.LoadShapes()

	# 1. 外接边界完全由部件最小/最大边界决定（可含负坐标 , 不归一为正方形 , 不加留白） .
	var _def := MakeBaseDef()
	var _b := PLANNER.LayoutBounds(_def, _shapes)
	var _r: Rect2i = _b["rect"]
	var _minX := 999999
	var _minY := 999999
	var _maxX := -999999
	var _maxY := -999999
	for _elRaw in _def["elements"]:
		var _el: Dictionary = _elRaw
		var _p := PLANNER.DescribePart(_el, _shapes)
		Check(bool(_p["valid"]), "部件可解析：%s" % str(_p["name"]))
		var _base := Vector2i(int(_el["x"]), int(_el["y"]))
		for _off in _p["foot"]:
			var _c: Vector2i = _base + (_off as Vector2i)
			_minX = mini(_minX, _c.x)
			_minY = mini(_minY, _c.y)
			_maxX = maxi(_maxX, _c.x)
			_maxY = maxi(_maxY, _c.y)
	Check(_r.position == Vector2i(_minX, _minY), "外接边界左上角精确等于 minX/minY（含负坐标 %s）" % str(_r.position))
	Check(_r.size == Vector2i(_maxX - _minX + 1, _maxY - _minY + 1), "外接边界宽高等于 max-min+1 贴边矩形 %s" % str(_r.size))
	Check(GEN.GroupBoxSize(_def, _shapes) == _r.size, "GroupBoxSize 对独立组返回外接矩形尺寸而非正方形")

	# 2. 单独部件 1 格组也是 1×1 尺寸（不被最小 2×2 抬高） .
	var _tiny := {"fixedLayout": true, "elements": [{"kind": "npc", "npc": "1", "x": 3, "y": 7}]}
	Check(GEN.GroupBoxSize(_tiny, _shapes) == Vector2i(1, 1), "单个 NPC 独立组外接尺寸为 1×1")

	# 3. 内部重叠拦截（不动成员之间各自位置） .
	var _overlap := _def.duplicate(true)
	_overlap["elements"] = [{"kind": "npc", "npc": "1", "x": 0, "y": 0}, {"kind": "npc", "npc": "2", "x": 0, "y": 0}]
	var _grassTiles: Array = []
	for _gy in range(80):
		var _grow: Array = []
		for _gx in range(80):
			_grow.append(0)
		_grassTiles.append(_grow)
	var _pOverlap := PLANNER.PlanAtAnchor(_grassTiles, 80, 80, {}, {}, {}, _shapes, {}, _overlap, Vector2i(10, 10), false)
	Check(not bool(_pOverlap["ok"]) and str(_pOverlap["reason"]).contains("重叠"), "同格重叠被明确拒绝：" + str(_pOverlap["reason"]))

	# 4. 全图生成：随机独立布置组按整组落位 , 相对位置 100% 不变 .
	for _genSeed in [101, 202, 303]:
		var _map := GenerateWithGroups(160, 160, _genSeed, [_def], [])
		var _groupObjs := FilterGroup(_map, "grp_layout_probe")
		# 期望落件数：7 个主部件 + 客栈附加 NPC = 8 个（白泽/白泽群各 1 个物件） .
		Check(_groupObjs.size() == 8, "种子 %d：独立组完整落图（期望 8 件实际 %d）" % [_genSeed, _groupObjs.size()])
		VerifyRelativeOffsets(_map, _groupObjs, _def, _r, "种子 %d" % _genSeed)
		VerifyWorldStore(_map, "种子 %d" % _genSeed)

	# 5. 同种子两次生成完全复现 , 不同种子相对偏移一致 .
	var _mA := GenerateWithGroups(160, 160, 777, [_def], [])
	var _mB := GenerateWithGroups(160, 160, 777, [_def], [])
	Check(JSON.stringify(FilterGroup(_mA, "grp_layout_probe")) == JSON.stringify(FilterGroup(_mB, "grp_layout_probe")),
		"同种子两次生成独立组结果逐字节一致")

	# 6. 大于 3 栋主建筑的独立组带怪物 : 不被村庄清理规则删掉 .
	var _villageLayout := {
		"id": "grp_village_layout", "fixedLayout": true,
		"elements": [
			{"kind": "building", "variant": "cottage", "x": 0, "y": 0},
			{"kind": "building", "variant": "inn", "x": 10, "y": 0},
			{"kind": "building", "variant": "pavilion", "x": 0, "y": 12},
			{"kind": "monster", "enemy": "白泽", "x": 5, "y": 5},
		],
	}
	var _mV := GenerateWithGroups(128, 128, 555, [_villageLayout], [])
	var _gV := FilterGroup(_mV, "grp_village_layout")
	var _mCount := 0
	for _o in _gV:
		if str(_o.get("type", "")) == "monster":
			_mCount += 1
	Check(_gV.size() == 4 and _mCount == 1, "3 栋主建筑 + 1 怪独立组不被村庄规则删怪（物件 %d 怪 %d）" % [_gV.size(), _mCount])

	# 7. 固定地图坐标（fixed + fixedLayout） : 钉在指定外接框左上角 .
	var _fixedDef := MakeBaseDef()
	_fixedDef["fixed"] = true
	var _probeFree := GenerateWithGroups(160, 160, 777, [_def], [])
	var _probeGroup := FilterGroup(_probeFree, "grp_layout_probe")
	var _fx := int((_probeGroup[0] as Dictionary)["groupAnchor"][0])
	var _fy := int((_probeGroup[0] as Dictionary)["groupAnchor"][1])
	_fixedDef["x"] = _fx
	_fixedDef["y"] = _fy
	var _mF := GenerateWithGroups(160, 160, 777, [_fixedDef], [])
	var _gF := FilterGroup(_mF, "grp_layout_probe")
	VerifyFixedAnchor(_gF, _fixedDef, _r, Vector2i(_fx, _fy))

	# 8. 角色表身份 enemyId 不是数字行号 , 能在角色表查回名字 .
	var _heroSingle := 0
	var _teamMonster := 0
	for _o in _gF:
		if str(_o.get("type", "")) == "monster" and str(_o.get("enemyId", "")) == "白泽":
			if _o.has("team") and ((_o.get("team", {}) as Dictionary).has("members")):
				_teamMonster += 1
			else:
				_heroSingle += 1
	Check(_heroSingle == 1 and _teamMonster == 1,
		"角色表「白泽」单体怪（enemyId 存角色名）与「白泽群」队伍怪各自正确区分（单体 %d / 队伍 %d）" % [_heroSingle, _teamMonster])

	# 9. 府衙与城堡落成 town 物件且不会被误当玩家主城触发揭雾（owner 与蓝/金城匹配但外接坐标正确） .
	var _townDef := {
		"id": "grp_town_layout", "fixedLayout": true,
		"elements": [
			{"kind": "building", "variant": "府衙", "x": 0, "y": 0},
			{"kind": "building", "variant": "castle_town_not_exist", "x": 0, "y": 30},
		],
	}
	# 用 variant = town 测城堡行（建筑表第 12 行 variant 为 town） .
	_townDef["elements"][1]["variant"] = "town"
	var _mT := GenerateWithGroups(160, 160, 999, [_townDef], [])
	var _gT := FilterGroup(_mT, "grp_town_layout")
	var _types: Array = []
	for _o in _gT:
		_types.append("%s:%s:%s" % [str(_o.get("type", "")), str(_o.get("owner", "")), str(_o.get("variant", ""))])
	Check(_gT.size() == 2 and str(_gT[0].get("type", "")) == "town",
		"府衙与城堡落成 town 物件：" + ", ".join(PackedStringArray(_types)))

	Finish()


func GenerateWithGroups(w: int, h: int, genSeed: int, groups: Array, extraMonsters: Array) -> Dictionary:
	var _options := {
		"width": w, "height": h, "players": 1, "seed": genSeed,
		"water": 0.18, "rock": 0.08, "forest": 0.22, "sea": 0.0,
		"zoneLandCells": 3000, "monsterBase": 4, "minePerZone": 2,
		"contentMode": "random", "fixedMonsters": extraMonsters,
		"groups": groups,
	}
	return GEN.Generate(_options)


func FilterGroup(map: Dictionary, gid: String) -> Array:
	var _out: Array = []
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("group", "")) == gid:
			_out.append(_raw)
	return _out


func VerifyRelativeOffsets(map: Dictionary, objs: Array, def: Dictionary, bounds: Rect2i, label: String) -> void:
	if objs.size() != (def["elements"] as Array).size() + 1:
		return
	# 按每个元素的特征在物件列表中找对应实例 , 确认它相对组锚点的偏移 == 元素 x,y - minX/minY .
	var _anchor := Vector2i(int((objs[0] as Dictionary)["groupAnchor"][0]), int((objs[0] as Dictionary)["groupAnchor"][1]))
	Check(_anchor.x >= 0 and _anchor.y >= 0, label + " 组锚点字段存在")
	var _used: Dictionary = {}
	var _allOk := true
	for _elRaw in def["elements"]:
		var _el: Dictionary = _elRaw
		var _wantLocal := Vector2i(int(_el["x"]), int(_el["y"])) - bounds.position
		var _found := false
		for _i in range(objs.size()):
			if _used.has(_i):
				continue
			var _o: Dictionary = objs[_i]
			var _rel := Vector2i(int(_o["x"]), int(_o["y"])) - _anchor
			if _rel != _wantLocal:
				continue
			if ElementMatchesObj(_el, _o):
				_used[_i] = true
				_found = true
				break
		if not _found:
			_allOk = false
	Check(_allOk, label + " 所有部件相对组外接框锚点的格偏移 100% 保持")


func ElementMatchesObj(el: Dictionary, obj: Dictionary) -> bool:
	var _t := str(obj.get("type", ""))
	if not str(el.get("worldKey", "")).is_empty():
		var _wk := str(el["worldKey"])
		if _wk == "mountain:big":
			return _t == "mountain" and str(obj.get("variant", "")) == "big"
		if _wk == "rock:one":
			return _t == "rock" and str(obj.get("variant", "")) == "one"
		if _wk.begins_with("prop:"):
			return _t == "prop" and str(obj.get("variant", "")) == _wk.trim_prefix("prop:")
		return false
	var _kind := str(el.get("kind", "building"))
	if _kind == "npc":
		return _t == "npc" and str(obj.get("variant", "")) == str(el.get("npc", ""))
	if _kind == "monster":
		return _t == "monster" and int(obj.get("level", 0)) == int(el.get("level", 1))
	return _t == "prop" and str(obj.get("variant", "")) == str(el.get("variant", ""))


func VerifyFixedAnchor(objs: Array, def: Dictionary, bounds: Rect2i, wantAnchor: Vector2i) -> void:
	if objs.size() != (def["elements"] as Array).size() + 1:
		Check(false, "固定位置独立组完整落图（实际 %d 件）" % objs.size())
		return
	var _ok := true
	for _elRaw in def["elements"]:
		var _el: Dictionary = _elRaw
		var _want := wantAnchor + Vector2i(int(_el["x"]), int(_el["y"])) - bounds.position
		var _found := false
		for _oRaw in objs:
			var _o: Dictionary = _oRaw
			if Vector2i(int(_o["x"]), int(_o["y"])) == _want and ElementMatchesObj(_el, _o):
				_found = true
				break
		if not _found:
			_ok = false
	Check(_ok, "勾选固定位置 X/Y 后整组钉死在指定外接框左上角")


func VerifyWorldStore(map: Dictionary, label: String) -> void:
	var _store := STORE_SCRIPT.new()
	_store.LoadFrom(map["objects"])
	var _all := map["objects"] as Array
	# 非 NPC/怪物类物件（建筑/山石/矿）必须全部在 byCell 里（一格一物不被覆盖） .
	var _solidCount := 0
	for _raw in _all:
		var _t := str((_raw as Dictionary).get("type", ""))
		if _t != "npc" and _t != "monster":
			_solidCount += 1
	var _solidInIndex := 0
	for _cell in (_store.ByCell() as Dictionary).keys():
		var _o: Dictionary = (_store.ByCell() as Dictionary)[_cell]
		var _t2 := str(_o.get("type", ""))
		if _t2 != "npc" and _t2 != "monster":
			_solidInIndex += 1
	Check(_solidCount == _solidInIndex, label + " WorldObjectStore 索引无一格覆盖丢物件（%d/%d）" % [_solidInIndex, _solidCount])


func Finish() -> void:
	print("[GROUP_FIXED_LAYOUT] RESULT pass=%d fail=%d" % [passCount, failCount])
	get_tree().quit(0 if failCount == 0 else 1)
