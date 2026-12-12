extends Node

## 只读诊断：客栈交互的走位落点与触发距离。
## 打印：立绘矩形 / 门格 / doorWorld 投影 / _nearest_walkable 多位置结果 / _in_touch_range 各距离。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		print("DBG boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("DBG timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _interaction = view.get("loader").get("interaction")
	var _store = view.get("loader").get("objectStore")
	var _inn := {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("variant", "")) == "inn":
			_inn = _raw
			break
	if _inn.is_empty():
		print("DBG no inn")
		get_tree().quit(1)
		return
	var _anchor := Vector2i(int(_inn.get("x", -1)), int(_inn.get("y", -1)))
	var _id: String = _interaction.call("ObjectId", _inn)
	var _info: Dictionary = _interaction.get("pointInfo").get(_id, {})
	var _art: Rect2 = _interaction.call("ArtRectOf", _inn)
	print("DBG inn anchor=%s art=%s" % [str(_anchor), str(_art)])
	print("DBG doorCell=%s doorWorld=%s innerWorld=%s innerGround=%s outerGround=%s innerPx=%.1f" % [
		str(_info.get("doorCell")), str(_info.get("doorWorld")), str(_info.get("innerWorld")),
		str(_info.get("innerGround")), str(_info.get("outerGround")), float(_info.get("innerPx", 0.0))])
	var _doorCell: Variant = _info.get("doorCell")
	if _doorCell is Vector2i:
		var _dc: Vector2i = _doorCell
		print("DBG doorCell abs=%s walkable=%s on_ground=%s cell_world_y=%.1f art_bottom=%.1f line=%.1f" % [
			str(_dc), str(_interaction.call("Walkable", _dc)),
			str(_interaction.call("DoorCellOnGround", _inn, _dc)),
			float((_interaction.call("CellWorld", _dc) as Vector2).y),
			_art.position.y + _art.size.y, _art.position.y + _art.size.y - 44.0])
	# 门前落点：从多个方向问 _nearest_walkable
	for _offset in [Vector2i(0, 3), Vector2i(-3, 1), Vector2i(-2, 1), Vector2i(2, 1), Vector2i(0, -4), Vector2i(-5, 2)]:
		var _probeCell: Vector2i = _anchor + _offset
		var _stand: Vector2i = _interaction.call("NearestWalkable", _inn, _probeCell, true)
		print("DBG nearest_walkable(from %s) = %s (rel %s)" % [
			str(_probeCell), str(_stand), str(_stand - _anchor)])
	# 触发距离：沿门前一线取几个格，问 _in_touch_range
	for _offset in [Vector2i(-2, 0), Vector2i(-3, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(-4, 0), Vector2i(0, 3)]:
		var _c: Vector2i = _anchor + _offset
		print("DBG in_touch_range(%s) = %s  in_trigger_zone = %s" % [
			str(_offset), str(_interaction.call("InTouchRange", _inn, _c)),
			str(_interaction.call("InTriggerZone", _inn, _c))])
	get_tree().quit(0)
