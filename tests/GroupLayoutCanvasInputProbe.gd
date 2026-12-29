extends Node

## 独立布置画布鼠标/键盘交互探针（窗口与无头均可跑） :
## 验证点选放置/右键取消/按住拖拽吸附整数格/拖放数据接口/Delete 删除 .

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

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


func SendBtn(target: Control, button: MouseButton, pressed: bool, localPos: Vector2) -> void:
	var _ev := InputEventMouseButton.new()
	_ev.button_index = button
	_ev.pressed = pressed
	_ev.position = localPos
	_ev.global_position = target.get_global_transform_with_canvas() * localPos
	_ev.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else 0
	target._gui_input(_ev)


func SendMotion(target: Control, localPos: Vector2, rel: Vector2) -> void:
	var _ev := InputEventMouseMotion.new()
	_ev.position = localPos
	_ev.global_position = target.get_global_transform_with_canvas() * localPos
	_ev.relative = rel
	_ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	target._gui_input(_ev)


func Run() -> void:
	var _scene: PackedScene = load("res://Addons/RandomMapEditor/GroupLayoutWindow.tscn")
	Check(_scene != null, "GroupLayoutWindow.tscn 可加载")
	if _scene == null:
		Finish()
		return
	var _win: Window = _scene.instantiate()
	get_tree().root.add_child(_win)
	await get_tree().process_frame
	_win.OpenForGroup({"id": "grp_input_probe", "name": "输入探针组", "fixedLayout": true, "elements": []})
	_win.size = Vector2i(1200, 720)
	for _i in range(3):
		await get_tree().process_frame

	var _canvas: Control = _win.get_node("%Canvas")
	_win.PickFromCatalog(0, PackedInt32Array([0]))
	Check(not _canvas.pendingTemplate.is_empty(), "点选左侧素材后进入待放置状态")

	var _targetCell := Vector2i(2, 3)
	var _screenPt: Vector2 = _canvas.CellToScreen(Vector2(_targetCell))
	SendMotion(_canvas, _screenPt, Vector2(1, 1))
	await get_tree().process_frame
	SendBtn(_canvas, MOUSE_BUTTON_LEFT, true, _screenPt)
	SendBtn(_canvas, MOUSE_BUTTON_LEFT, false, _screenPt)
	await get_tree().process_frame

	Check(_canvas.Elements().size() == 1, "画布左键点击放置 1 件部件")
	if _canvas.Elements().is_empty():
		_win.queue_free()
		Finish()
		return
	var _el0: Dictionary = _canvas.Elements()[0]
	Check(int(_el0.get("x", -99)) == _targetCell.x and int(_el0.get("y", -99)) == _targetCell.y,
		"放置部件吸附在点击格 (%d, %d)" % [int(_el0["x"]), int(_el0["y"])])
	Check(not _el0.has("_label") and not _el0.has("_art"), "写入组定义的部件不含临时显示字段")

	SendBtn(_canvas, MOUSE_BUTTON_RIGHT, true, _screenPt)
	SendBtn(_canvas, MOUSE_BUTTON_RIGHT, false, _screenPt)
	Check(_canvas.pendingTemplate.is_empty() and _canvas.Elements().size() == 1,
		"右键优先取消待放置素材而不删部件")

	var _startPx: Vector2 = _canvas.CellToScreen(Vector2(int(_el0["x"]), int(_el0["y"])))
	var _deltaScreen: Vector2 = _canvas.CellToScreen(Vector2(5, -2)) - _canvas.CellToScreen(Vector2(2, 3))
	SendBtn(_canvas, MOUSE_BUTTON_LEFT, true, _startPx)
	SendMotion(_canvas, _startPx + _deltaScreen * 0.5, _deltaScreen * 0.5)
	SendMotion(_canvas, _startPx + _deltaScreen, _deltaScreen * 0.5)
	await get_tree().process_frame
	SendBtn(_canvas, MOUSE_BUTTON_LEFT, false, _startPx + _deltaScreen)
	await get_tree().process_frame
	_el0 = _canvas.Elements()[0]
	Check(Vector2i(int(_el0["x"]), int(_el0["y"])) == Vector2i(5, -2),
		"鼠标拖拽部件松手后吸附到目标整数格 (%d, %d)" % [int(_el0["x"]), int(_el0["y"])])

	_canvas.pendingTemplate = {}
	var _tplHero: Dictionary = (_win.tabTemplates[2] as Array)[3]
	var _dropPos: Vector2 = _canvas.CellToScreen(Vector2(20, 0))
	var _canDrop: bool = _canvas._can_drop_data(_dropPos, {"type": "groupLayoutTemplate", "template": _tplHero})
	_canvas._drop_data(_dropPos, {"type": "groupLayoutTemplate", "template": _tplHero})
	await get_tree().process_frame
	var _el1: Dictionary = _canvas.Elements()[1] if _canvas.Elements().size() > 1 else {}
	Check(_canDrop and _canvas.Elements().size() == 2 and bool(_el1.get("heroSingle", false)),
		"原生拖拽落点放置角色并保留单体标记")

	_canvas.SelectPart(1)
	var _k := InputEventKey.new()
	_k.keycode = KEY_DELETE
	_k.pressed = true
	_canvas._unhandled_key_input(_k)
	await get_tree().process_frame
	Check(_canvas.Elements().size() == 1, "Delete 键删除选中部件")

	_win.queue_free()
	await get_tree().process_frame
	Finish()


func Finish() -> void:
	print("[GROUP_LAYOUT_INPUT] RESULT pass=%d fail=%d" % [passCount, failCount])
	get_tree().quit(0 if failCount == 0 else 1)
