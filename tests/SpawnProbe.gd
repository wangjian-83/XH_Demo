extends Node

## 刷怪入口自测：一条代码在指定格刷/拆，检查仓库，立绘规格，token，寻路封格。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/SpawnProbe.tscn

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/world_slot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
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
	var _map: Dictionary = _view.get("loader").get("map")
	var _mapW := int(_map.get("width", 0))
	var _mapH := int(_map.get("height", 0))
	var _store = _view.get("loader").get("objectStore")
	var _stream = _view.get("loader").get("objectStream")
	var _grid: AStarGrid2D = _view.get("loader").get("_grid")
	var _fog = _view.get("_fogLayer")
	var _heroCell: Vector2i = _view.get("heroView").get("_heroCell")
	Check(_store != null, "物件仓库存在")
	Check(_view.get("loader").get("spawner") != null, "刷怪入口存在")
	if _store == null or _stream == null or _grid == null or _fog == null:
		Finish()
		return

	var _cell := FindFreeCell(_map, _mapW, _mapH, _view, _heroCell, true)
	if _cell.x < 0:
		_cell = FindFreeCell(_map, _mapW, _mapH, _view, _heroCell, false)
	Check(_cell.x >= 0, "找到可刷空格 %s" % str(_cell))
	if _cell.x < 0:
		Finish()
		return
	var _before := int(_store.Count())
	var _archiveBefore := (_map.get("objects", []) as Array).size()

	# 刷怪：一条代码
	var _ok: bool = _view.SpawnObject(&"monster", _cell, {"enemyId": "白泽", "level": 2})
	Check(_ok, "spawn 返回 true")
	Check(int(_store.Count()) == _before + 1, "物件数 +1")
	Check((_map.get("objects", []) as Array).size() == _archiveBefore + 1, "存档数组同一份引用")
	var _spawned: Dictionary = (_view.get("loader").get("_objectsByCell") as Dictionary).get(_cell, {})
	Check(not _spawned.is_empty(), "格登记已写入")
	Check(str(_spawned.get("enemyId", "")) == "白泽", "敌人 id 带上")
	Check(int(_spawned.get("level", 0)) == 2, "等级带上")
	Check((_stream.Specs() as Dictionary).has(_cell), "立绘规格已建")
	Check(not _grid.is_point_solid(_cell), "怪不封格")
	if bool(_fog.IsExplored(_cell)) and (_stream.StreamCells() as Dictionary).has(_cell):
		Check((_stream.CellTokens() as Dictionary).has(_cell), "视野内立刻挂 token")

	# 拆：一条代码
	var _ok2: bool = _view.DespawnObject(_cell)
	Check(_ok2, "despawn 返回 true")
	Check(int(_store.Count()) == _before, "物件数回到原值")
	Check((_map.get("objects", []) as Array).size() == _archiveBefore, "存档数组同步减一")
	Check(not (_view.get("loader").get("_objectsByCell") as Dictionary).has(_cell), "格登记已摘")
	Check(not (_stream.Specs() as Dictionary).has(_cell), "立绘规格已摘")
	Check(not (_stream.CellTokens() as Dictionary).has(_cell), "token 已还池")
	Check(not _grid.is_point_solid(_cell), "拆后不封格")

	# 会封格的物件：刷一块石头，锚点封死；拆掉放行
	var _rockCell := FindFreeCell(_map, _mapW, _mapH, _view, _heroCell, false)
	Check(_rockCell.x >= 0, "找到石头落点")
	if _rockCell.x >= 0:
		Check(_view.SpawnObject(&"rock", _rockCell, {"variant": "one"}), "刷石头")
		Check(_grid.is_point_solid(_rockCell), "石头锚点封格")
		Check((_stream.Specs() as Dictionary).has(_rockCell), "石头规格已建")
		Check(_view.DespawnObject(_rockCell), "拆石头")
		Check(not _grid.is_point_solid(_rockCell), "石头拆除后放行")
		Check(not (_stream.Specs() as Dictionary).has(_rockCell), "石头规格已摘")

	Check(not _view.SpawnObject(&"monster", _heroCell, {}), "英雄所在格拒绝刷")

	Finish()


func FindFreeCell(map: Dictionary, mapW: int, mapH: int, view, hero: Vector2i,
		needStream: bool) -> Vector2i:
	var _byCell: Dictionary = view.get("loader").get("_objectsByCell")
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _fog = view.get("_fogLayer")
	var _stream = view.get("loader").get("objectStream")
	var _cells: Dictionary = _stream.StreamCells()
	for _r in range(1, 16):
		for _dy in range(-_r, _r + 1):
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				var _cell := hero + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
					continue
				if _cell == hero or _byCell.has(_cell):
					continue
				if _grid.is_point_solid(_cell):
					continue
				if InInteractFootprint(view, _cell):
					continue
				var _terrain := WORLD_LOGIC.TerrainAt(map, _cell)
				if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
					continue
				if _terrain == ADVENTURE_MODEL_DEFINE.FOREST:
					continue
				if not bool(_fog.IsExplored(_cell)):
					continue
				if needStream and not _cells.has(_cell):
					continue
				return _cell
	return Vector2i(-1, -1)


## 画过障碍/通道的物件，整块占地里不再刷会封路的物件。
func InInteractFootprint(view, cell: Vector2i) -> bool:
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	if _shapes.is_empty():
		return false
	var _map: Dictionary = view.get("loader").get("map")
	for _raw in _map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		for _rawOff in SHAPES.FootprintOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
	return false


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