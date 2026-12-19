extends Node

## 洞（副本FB）真实世界装载探针：临时模板带 caves → 生成 → WorldView 装载 → 渲染规格/挡路/交互认领。

const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

const TEMP_MAP_PATH := "user://cave_world_probe_map.json"

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _rows: Array = INTERACT_SHAPES.LoadCaveRows()
	if _rows.is_empty():
		Check(false, "副本表至少要有一行")
		Finish()
		return
	var _row: Dictionary = _rows[0]
	var _caveId := RowKey(_row)
	var _caveKey := INTERACT_SHAPES.WorldKeyForRow("caves", _row)
	var _variant := _caveKey.trim_prefix("cave:")
	var _blockedOffsets: Array = INTERACT_SHAPES.BlockedOf(INTERACT_SHAPES.ShapeOf(INTERACT_SHAPES.LoadShapes(), _caveKey))
	var _passageOffsets: Array = INTERACT_SHAPES.PassageOf(INTERACT_SHAPES.ShapeOf(INTERACT_SHAPES.LoadShapes(), _caveKey))
	var _template := {
		"version": 1,
		"id": "caveProbeMap",
		"width": 64,
		"height": 64,
		"seed": 246810,
		"players": 1,
		"options": {"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0},
		"groups": [],
		"caves": [{"caveId": _caveId, "x": 20, "y": 20, "npc": "npcXingjiao", "npcX": 1, "npcY": 0}],
		"interactables": {"buildings": [], "chests": [], "eventBoxes": []},
		"dig": {},
		"clock": {},
		"tuning": {},
		"worldEvents": {},
	}
	var _file := FileAccess.open(TEMP_MAP_PATH, FileAccess.WRITE)
	Check(_file != null, "临时地图模板可写")
	if _file == null:
		Finish()
		return
	_file.store_string(JSON.stringify(_template))
	_file.close()
	var _slot := "user://saves/cave_world_probe_slot.json"
	if FileAccess.file_exists(_slot):
		DirAccess.remove_absolute(_slot)
	Kernel.Saves.SlotId = "caveWorldProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	if AdventureMgr.Instance != null:
		AdventureMgr.Instance.SetPendingMapPath(TEMP_MAP_PATH)
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	Check(_packed != null, "世界场景可加载")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return
	var _loader = _view.get("loader")
	var _map: Dictionary = _loader.get("Map")
	var _caveObj: Dictionary = {}
	var _npcObj: Dictionary = {}
	for _raw in _map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "cave":
			_caveObj = _obj
		elif str(_obj.get("type", "")) == "npc" and str(_obj.get("caveId", "")) == _caveId:
			_npcObj = _obj
	Check(not _caveObj.is_empty(), "真实世界地图里有洞物件")
	Check(not _npcObj.is_empty(), "真实世界地图里有洞附加 NPC")
	if _caveObj.is_empty():
		Finish()
		return
	var _caveCell := Vector2i(int(_caveObj.get("x", -1)), int(_caveObj.get("y", -1)))
	Check(_caveCell == Vector2i(20, 20), "洞按固定定位落在 20,20")
	Check(str(_caveObj.get("variant", "")) == _variant, "世界地图洞物件 variant 正确")
	var _stream = _loader.get("ObjectStream")
	Check(_stream != null, "ObjectStream 存在")
	if _stream != null:
		var _spec: Dictionary = _stream.ObjectSpec(_caveObj)
		var _expectedSprite := str(_row.get("sprite", ""))
		if _expectedSprite.is_empty():
			_expectedSprite = INTERACT_SHAPES.DefaultArt(_caveKey)
		Check(str(_spec.get("path", "")) == _expectedSprite, "洞按副本表立绘出规格（%s）" % str(_spec.get("path", "")))
		var _specSize: Vector2 = _spec.get("size", Vector2.ZERO)
		Check(_specSize.x > 0.0 and _specSize.y > 0.0, "洞渲染规格尺寸有效（%s）" % str(_specSize))
		var _artRect: Rect2 = _stream.ArtRectOf(_caveObj)
		Check(_artRect.size.x > 0.0 and _artRect.size.y > 0.0, "洞立绘世界矩形有效")
	var _grid: AStarGrid2D = _loader.get("grid")
	if _grid != null:
		var _blockedBad := 0
		for _rawOff in _blockedOffsets:
			var _cell: Vector2i = _caveCell + (_rawOff as Vector2i)
			if not _grid.is_point_solid(_cell):
				_blockedBad += 1
		Check(_blockedBad == 0, "洞手画红格全部封死（漏 %d / %d）" % [_blockedBad, _blockedOffsets.size()])
		var _passageBad := 0
		for _rawOff in _passageOffsets:
			var _cell: Vector2i = _caveCell + (_rawOff as Vector2i)
			if _grid.is_point_solid(_cell):
				_passageBad += 1
		Check(_passageBad == 0, "洞手画通道格全部可走（封 %d / %d）" % [_passageBad, _passageOffsets.size()])
	var _interaction = _loader.get("interaction")
	Check(_interaction != null and bool(_interaction.HandlesObject(_caveObj)), "交互服务认领洞为可交互物件")
	_host.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_MAP_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_slot))
	Finish()


func RowKey(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("id", "")).strip_edges()
	return _key


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
