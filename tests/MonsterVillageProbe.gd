extends Node

## 怪物不进村探针（2026-11-24 定案：村庄 = ≥3 栋主建筑：cottage/inn/pavilion/tower/watchtower/temple）：
##   1) 真实地图生成后，所有 monster 都不在任何 town / city 建筑群包围盒内；
##   2) 组村庄（≥3 栋主建筑）盒内没有怪；
##   3) 3 栋以下的野外组允许周围有野怪，不按村庄清怪。
## 只读世界内存，不写存档；跑一次生成即可。
## 用法：godot --headless --path . res://tests/MonsterVillageProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MARGIN := 3

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.8).timeout
	var _map: Dictionary = view.get("loader").get("Map")
	var _objects: Array = _map.get("objects", [])
	Check(not _objects.is_empty(), "地图有物件（%d）" % _objects.size())

	# ---- 1) 每座城镇单独的包围盒：town 中心 + cluster + gate，外扩 MARGIN
	var _townRects: Array = []
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town":
			continue
		var _center := CellOf(_obj)
		if _center.x < 0:
			continue
		var _rect := Rect2i(_center, Vector2i.ONE)
		var _cluster: Variant = _obj.get("cluster", [])
		if _cluster is Array:
			for _rawCell in _cluster:
				var _parsed := CellOf(_rawCell)
				if _parsed.x >= 0:
					_rect = _rect.expand(_parsed)
		var _gate := CellOf(_obj.get("gate", null))
		if _gate.x >= 0:
			_rect = _rect.expand(_gate)
		_townRects.append(_rect.grow(MARGIN))
	Check(not _townRects.is_empty(), "地图有城镇建筑群（%d 座）" % _townRects.size())
	var _monsters: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_monsters.append(_raw)
	Check(not _monsters.is_empty(), "地图上有怪（%d）" % _monsters.size())
	var _inTown := 0
	for _raw in _monsters:
		var _cell := CellOf(_raw)
		for _rawRect in _townRects:
			if (_rawRect as Rect2i).has_point(_cell):
				_inTown += 1
				break
	Check(_inTown == 0, "各城镇村庄包围区内 0 只怪（实际 %d，%d 座城）"
		% [_inTown, _townRects.size()])

	# ---- 2) 组村庄：≥3 栋主建筑，盒内 0 只怪（组定义在模板 JSON，生成结果里不存）
	var _template: Dictionary = GEN.LoadMap("res://Assets/Resources/MapData/world.json")
	var _groups: Array = _template.get("groups", [])
	var _groupVillageCount := 0
	for _rawDef in _groups:
		if not (_rawDef is Dictionary):
			continue
		var _def: Dictionary = _rawDef
		if not GEN.GroupIsSettlement(_def):
			continue
		var _groupId := str(_def.get("id", ""))
		var _anchor := Vector2i(-1, -1)
		for _raw in _objects:
			if not (_raw is Dictionary):
				continue
			var _obj: Dictionary = _raw
			if str(_obj.get("group", "")) != _groupId:
				continue
			var _rawAnchor: Variant = _obj.get("groupAnchor", null)
			if _rawAnchor is Array and (_rawAnchor as Array).size() >= 2:
				_anchor = Vector2i(int((_rawAnchor as Array)[0]), int((_rawAnchor as Array)[1]))
			else:
				_anchor = CellOf(_obj)
			break
		if _anchor.x < 0:
			continue
		_groupVillageCount += 1
		var _box: Vector2i = GEN.GroupBoxSize(_def, view.get("loader").get("interactShapes"))
		var _rect := Rect2i(_anchor, _box)
		var _inside := 0
		for _raw in _monsters:
			if _rect.has_point(CellOf(_raw)):
				_inside += 1
		Check(_inside == 0, "组村庄 [%s] 盒内 0 只怪（实际 %d，rect=%s）"
			% [_groupId, _inside, str(_rect)])
	print("PROBE 组村庄计数 %d" % _groupVillageCount)

	# ---- 3) 村庄阈值：1~2 栋主建筑 = 野外组，3 栋主建筑 = 村庄
	var _lone := {"elements": [
		{"kind": "building", "variant": "cottage"},
		{"kind": "building", "variant": "lantern"},
		{"kind": "monster", "enemy": ""},
	]}
	Check(GEN.GroupMajorBuildingCount(_lone) == 1,
		"单体野外建筑组只算 1 栋主建筑（实际 %d）" % GEN.GroupMajorBuildingCount(_lone))
	var _pair := {"elements": [
		{"kind": "building", "variant": "cottage"},
		{"kind": "building", "variant": "inn"},
		{"kind": "building", "variant": "lantern"},
	]}
	Check(GEN.GroupMajorBuildingCount(_pair) == 2 and not GEN.GroupIsSettlement(_pair),
		"两栋主建筑 = 野外组，允许野怪（实际 %d）" % GEN.GroupMajorBuildingCount(_pair))
	var _village := {"elements": [
		{"kind": "building", "variant": "cottage"},
		{"kind": "building", "variant": "inn"},
		{"kind": "building", "variant": "watchtower"},
	]}
	Check(GEN.GroupIsSettlement(_village),
		"三栋主建筑 = 村庄（实际 %d）" % GEN.GroupMajorBuildingCount(_village))
	Finish()




## 运行时物件 x/y 是整数；cluster 在 JSON 里可能是 "(x, y)" 字符串或 [x,y]
func CellOf(raw: Variant) -> Vector2i:
	if raw is Dictionary:
		var _obj: Dictionary = raw
		return Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	if raw is Vector2i:
		return raw
	if raw is String:
		var _text := str(raw).strip_edges().trim_prefix("(").trim_suffix(")")
		var _parts := _text.split(",")
		if _parts.size() >= 2:
			return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
