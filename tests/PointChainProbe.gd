extends SceneTree

## 临时：交互点/点击点 画布 -> 行 -> 保存 -> load_shapes -> InteractionService 全链路。

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const INTERACT_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probePointChain"
const TMP_TYPES := "user://probePointChainTypes.json"

var passCount := 0
var fail := 0
var page: Control = null


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	for _file in DirAccess.get_files_at(SRC_DIR):
		if _file.ends_with(".json") and not _file.ends_with(".bak"):
			DirAccess.copy_absolute(SRC_DIR.path_join(_file), TMP_DIR.path_join(_file))
	page = PAGE_SCRIPT.new() as Control
	page.set("fieldTypesPath", TMP_TYPES)
	get_root().add_child(page)
	await process_frame
	page.get("store").baseDir = TMP_DIR
	page.call("LoadStore", "buildings")
	await process_frame
	Check(page.call("DebugSelectTable", "buildings"), "选中 buildings")
	Check(page.call("DebugSelectRow", "temple"), "选中 temple")
	await process_frame
	var _canvas = page.get("interactCanvas")
	Check(_canvas != null, "画布已建")
	if _canvas == null:
		Finish()
		return
	var _row: Dictionary = page.call("CurrentRow")
	# 保存后表单会重建、画布被释放；先把这次预览用的立绘尺寸记下来。
	var _artSize: Vector2 = _canvas.ArtDisplaySize()
	_canvas.SetMode(0)  # 点模式，不走通道/障碍
	_canvas.SetPoint(Vector2(3.25, -2.5), "point")
	_canvas.SetPoint(Vector2(4.5, -1.25), "clickPoint")
	await process_frame
	var _shape: Dictionary = (_row.get("interact", {}) as Dictionary)
	Check(Near(SHAPES.PointOf(_shape), Vector2(3.25, -2.5)), "outer point 写回行")
	Check(Near(SHAPES.ClickPointOf(_shape), Vector2(4.5, -1.25)), "click point 写回行")
	Check(SHAPES.PointUvOf(_shape) is Vector2, "outer 立绘 UV 写回行")
	Check(SHAPES.ClickUvOf(_shape) is Vector2, "click 立绘 UV 写回行")
	Check(bool(page.get("dirty").has("buildings")), "点编辑标脏")
	page.call("OnSaveCurrentPressed")
	await process_frame

	var _sizes := SHAPES.LoadArtSizes(TMP_DIR.path_join("buildings.json"), TMP_DIR.path_join("resources.json"))
	var _shapes := SHAPES.LoadShapes(TMP_DIR.path_join("buildings.json"), TMP_DIR.path_join("resources.json"))
	var _loaded: Dictionary = SHAPES.ShapeOf(_shapes, "prop:temple")
	Check(Near(SHAPES.PointOf(_loaded), Vector2(3.25, -2.5)), "load_shapes 读到 outer point")
	Check(Near(SHAPES.ClickPointOf(_loaded), Vector2(4.5, -1.25)), "load_shapes 读到 click point")
	Check(SHAPES.PointUvOf(_loaded) is Vector2, "load_shapes 读到 outer 立绘 UV")
	Check(SHAPES.TriggerOf(_loaded) == "mouse", "load_shapes 读到 trigger=mouse")

	# 运行时：造一个 temple 物件，跑 InteractionService 的覆盖索引。
	var _store = STORE_SCRIPT.new()
	_store.LoadFrom([{"id": "templeTest", "type": "prop", "variant": "temple",
		"x": 10, "y": 10, "name": "庙宇", "block": true}])
	var _service = INTERACT_SERVICE.new()
	_service.Setup(_store, null, null, func(_text): pass, func(_cell): return true, {}, _shapes, [],
		MakeArtRect(_artSize), Callable(self, "CellCenter"),
		Callable(self, "CellAt"), Vector2(176.0, 88.0))
	_service.RebuildCover()
	var _info: Variant = _service.get("pointInfo").get("templeTest", null)
	Check(_info is Dictionary, "InteractionService 建出 point_info")
	var _outerWorld := Vector2.ZERO
	if _info is Dictionary:
		_outerWorld = _info.get("outerWorld", Vector2.ZERO)
		var _innerWorld: Vector2 = _info.get("innerWorld", Vector2.ZERO)
		Check(Near(_outerWorld, CellCenter(Vector2(13.25, 7.5))),
			"运行时 outer 世界点=立绘 UV 对应位置（实际 %s）" % str(_outerWorld))
		Check(Near(_innerWorld, CellCenter(Vector2(14.5, 8.75))),
			"运行时 inner 世界点=立绘 UV 对应位置（实际 %s）" % str(_innerWorld))
	var _obj: Dictionary = _store.At(Vector2i(10, 10))
	var _walkOuter: Vector2i = _service.NearestWalkable(_obj, Vector2i(9, 9), false)
	var _walkClick: Vector2i = _service.NearestWalkable(_obj, Vector2i(9, 9), true)
	# 世界点是半格边界时取整可能落两侧，走位断言按“世界点投到的格”对，别钉死 13,8。
	var _outerCell: Vector2i = _service.WorldCell(_outerWorld)
	Check(_walkOuter == _outerCell, "按键/范围走位用 outer 点投到的格（实际 %s）" % str(_walkOuter))
	Check(_walkClick == Vector2i(15, 9), "鼠标点击走位用 click 点 (15,9)（实际 %s）" % str(_walkClick))
	Check(not _service.ObjectAt(Vector2i(10, 10)).is_empty(), "点建筑占地格能命中物件")
	var _action: Dictionary = _service.HandleCellClick(Vector2i(10, 10), Vector2i(9, 9))
	Check(not bool(_action.get("handled", false)), "人不在范围时点建筑不直接结算")
	Check(_action.get("walkTo", Vector2i(-1, -1)) == _walkOuter,
		"点建筑后走位目标是可交互点（实际 %s）" % str(_action.get("walkTo", Vector2i(-1, -1))))
	Check(not _service.ObjectAt(_walkOuter).is_empty(), "你设的可交互点格能点到物件")
	var _pointClick: Dictionary = _service.HandleCellClick(_walkOuter, Vector2i(9, 9))
	Check(_pointClick.get("walkTo", Vector2i(-1, -1)) == _walkOuter,
		"点可交互点位置后走到该格（实际 %s）" % str(_pointClick.get("walkTo", Vector2i(-1, -1))))

	# 立绘放大一倍（底边中心不动）：UV 不变，世界点必须跟着图走一倍，不能钉在格子上。
	var _scaled = INTERACT_SERVICE.new()
	_scaled.Setup(_store, null, null, func(_text): pass, func(_cell): return true, {}, _shapes, [],
		MakeArtRect(_artSize * 2.0), Callable(self, "CellCenter"),
		Callable(self, "CellAt"), Vector2(176.0, 88.0))
	_scaled.RebuildCover()
	var _scaledInfo: Variant = _scaled.get("pointInfo").get("templeTest", null)
	if _scaledInfo is Dictionary:
		var _anchorWorld := CellCenter(Vector2(10, 10))
		var _expected := _anchorWorld + (CellCenter(Vector2(13.25, 7.5)) - _anchorWorld) * 2.0
		var _scaledWorld: Vector2 = _scaledInfo.get("outerWorld", Vector2.ZERO)
		Check(Near(_scaledWorld, _expected),
			"立绘放大点跟着图走（期望 %s，实际 %s）" % [str(_expected), str(_scaledWorld)])
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(1 if fail > 0 else 0)


func MakeArtRect(size: Vector2) -> Callable:
	return func(obj: Dictionary) -> Rect2:
		var _cell := Vector2i(int(obj.get("x", 0)), int(obj.get("y", 0)))
		var _center := CellCenter(Vector2(_cell))
		return Rect2(_center - Vector2(size.x * 0.5, size.y), size)


## 测试用等距投影：map_h=0、格子 176×88，与游戏 WorldLogic.CellCenter 同口径。
func CellCenter(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * 88.0, (cell.x + cell.y) * 44.0 + 44.0)


func CellAt(world: Vector2) -> Vector2i:
	var _u := world - Vector2(0.0, 44.0)
	var _x := (_u.x / 88.0 + _u.y / 44.0) * 0.5
	var _y := (_u.y / 44.0 - _u.x / 88.0) * 0.5
	var _cell := Vector2i(roundi(_x), roundi(_y))
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= 128 or _cell.y >= 128:
		return Vector2i(-1, -1)
	return _cell


func Near(value: Variant, expected: Vector2) -> bool:
	return value is Vector2 and (value as Vector2).distance_to(expected) < 0.051


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  ok " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(1 if fail > 0 else 0)
