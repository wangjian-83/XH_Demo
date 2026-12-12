extends SceneTree

## 村庄禁怪探针：
## 1) 村庄判定（≥2 主建筑 / 有 NPC）与禁区矩形；
## 2) 真跑一次小图生成：固定村庄组盒内不允许有怪，且整图仍有怪；
## 3) map_gen_job / world_view / map_generator 编译。


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	var _job = load("res://Assets/Scripts/Adventure/MapGenJob.gd")
	var _worldView = load("res://Assets/Scripts/Adventure/WorldView.gd")
	if _gen == null or _job == null or _worldView == null:
		printerr("脚本加载失败")
		quit(1)
		return
	if not (_job as GDScript).can_instantiate() or not (_worldView as GDScript).can_instantiate():
		printerr("脚本编译失败")
		quit(1)
		return

	var _single := {"id": "g1", "elements": [
		{"kind": "building", "variant": "cottage"}]}
	var _inhabited := {"id": "g2", "elements": [
		{"kind": "building", "variant": "cottage"},
		{"kind": "npc", "npc": "npcScholar"}]}
	var _twoHouses := {"id": "g3", "elements": [
		{"kind": "building", "variant": "cottage"},
		{"kind": "building", "variant": "inn"}]}
	var _attached := {"id": "g4", "elements": [
		{"kind": "building", "variant": "cottage", "npc": "npcScholar"},
		{"kind": "building", "variant": "lantern"}]}
	if bool(_gen.GroupIsSettlement(_single)):
		printerr("单个野外建筑不该算村庄")
		_ok = false
	for _def in [_inhabited, _twoHouses, _attached]:
		if not bool(_gen.GroupIsSettlement(_def)):
			printerr("应判为村庄却没判: ", str(_def.get("id", "")))
			_ok = false

	var _fakeMap := {"objects": [
		{"type": "cottage", "group": "g2", "groupAnchor": [4, 4]},
		{"type": "cottage", "group": "g3", "groupAnchor": [20, 6]},
		{"type": "town", "x": 40, "y": 30, "cluster": [[42, 30]], "gate": [38, 30]},
	]}
	var _rects: Array = _gen.SettlementRects(_fakeMap, [_single, _inhabited, _twoHouses], {})
	if _rects.size() != 3:
		printerr("禁区矩形数量不对（应为 2 组 + 1 城镇）: ", _rects.size())
		_ok = false

	var _village := {
		"id": "probeVillage", "name": "探针村", "fixed": true, "x": 18, "y": 18,
		"elements": [
			{"kind": "building", "variant": "cottage"},
			{"kind": "building", "variant": "inn"},
			{"kind": "npc", "npc": "npcScholar"},
		],
	}
	var _options := {
		"width": 44, "height": 44, "players": 1,
		"water": 0.12, "rock": 0.05, "forest": 0.10, "sea": 0.0,
		"seed": 20261123,
		"contentMode": "random",
		"fixedMonsters": [],
		"monsterDensity": 1.0,
		"monsterRoster": [],
		"monsterRespawnDays": 1,
		"monsterBase": 6,
		"monsterBattleRounds": 0,
		"groups": [_village],
	}
	var _map: Dictionary = _gen.generate(_options)
	var _placed := false
	var _monsters := 0
	var _inside := 0
	var _realRects: Array = _gen.SettlementRects(_map, [_village], {})
	for _raw in (_map.get("objects", []) as Array):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("group", "")) == "probeVillage":
			_placed = true
		if str(_obj.get("type", "")) != "monster":
			continue
		_monsters += 1
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		for _rawRect in _realRects:
			if (_rawRect as Rect2i).has_point(_cell):
				_inside += 1
				break
	if not _placed:
		printerr("探针村庄没有落成（换锚点/种子再试）")
		_ok = false
	if _monsters <= 0:
		printerr("整图没有怪，测不出禁区效果")
		_ok = false
	if _inside != 0:
		printerr("村庄盒内仍有怪: %d 只" % _inside)
		_ok = false

	print("VILLAGE_MONSTER_PROBE ", "pASS" if _ok else "fAIL",
		" | monsters=%d inside=%d rects=%d" % [_monsters, _inside, _realRects.size()])
	quit(0 if _ok else 1)