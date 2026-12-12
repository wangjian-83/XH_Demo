extends SceneTree

## 只读探针：多 seed 生成当前模板，核对所有 NPC 都不站在任何物件的红格上。
## 用法：--headless --script res://Temp/probe_npc_redcells_seeds.gd -- --seeds=777,12345,492532

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var fail := 0


func _initialize() -> void:
	var _seeds: Array = [777, 12345, 492532]
	for _raw in OS.get_cmdline_user_args():
		var _arg := str(_raw)
		if _arg.begins_with("--seeds="):
			_seeds = []
			for _part in _arg.trim_prefix("--seeds=").split(","):
				_seeds.append(int(_part))
	for _seedValue in _seeds:
		RunSeed(int(_seedValue))
	print("REDCELL SUMMARY fail=%d" % fail)
	quit(0 if fail == 0 else 1)


func RunSeed(seedValue: int) -> void:
	var _doc = MAP_DOC.new()
	if not _doc.open():
		print("REDCELL seed=%d 模板打不开" % seedValue)
		fail += 1
		return
	var _options: Dictionary = _doc._options()
	_options["contentMode"] = _doc.ContentMode
	_options["fixedMonsters"] = _doc.FixedMonsters
	_options["monsterDensity"] = _doc.MonsterDensity
	_options["monsterRoster"] = _doc.MonsterRoster
	_options["seed"] = seedValue
	var _job: Variant = GEN.CreateJob(_options)
	var _steps := 0
	while not bool(_job.get("done")):
		_job.call("Step")
		_steps += 1
		if _steps > 40000:
			print("REDCELL seed=%d 生成超时" % seedValue)
			fail += 1
			return
	var _objects: Array = _job.get("map").get("objects", [])
	var _shapes: Dictionary = INTERACT_SHAPES.LoadShapes()
	var _blockedOwners: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "npc":
			continue
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, INTERACT_SHAPES.KeyOf(_obj))
		for _off in INTERACT_SHAPES.BlockedOf(_shape):
			_blockedOwners[Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0))) + (_off as Vector2i)] = _obj
	var _npcs := 0
	var _bad := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "npc":
			continue
		_npcs += 1
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _blockedOwners.has(_cell):
			_bad += 1
			var _owner: Dictionary = _blockedOwners[_cell]
			print("REDCELL seed=%d npc=%s cell=(%d,%d) 压在 %s/%s 红格上" % [
				seedValue, str(_obj.get("variant", "")), _cell.x + 1, _cell.y + 1,
				str(_owner.get("type", "")), str(_owner.get("variant", ""))])
	print("REDCELL seed=%d steps=%d objects=%d npcs=%d bad=%d" % [
		seedValue, _steps, _objects.size(), _npcs, _bad])
	if _bad > 0:
		fail += 1
