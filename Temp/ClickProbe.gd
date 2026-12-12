extends Node

## 真鼠标点击复核：调试面板按钮（飓风/雷击）、挖掘按钮是否真的点得到。

var view: Node = null
var loader = null
var env = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func FindButton(text: String) -> Button:
	var _stack: Array = [view]
	while not _stack.is_empty():
		var _n = _stack.pop_back()
		if _n == null or not is_instance_valid(_n):
			continue
		if _n is Button and (_n as Button).text.contains(text):
			return _n as Button
		for _c in _n.get_children():
			_stack.append(_c)
	return null

func RealClick(btn: Button) -> void:
	var _pos := btn.get_global_rect().get_center()
	var _move := InputEventMouseMotion.new()
	_move.position = _pos
	_move.global_position = _pos
	Input.parse_input_event(_move)
	await get_tree().process_frame
	var _down := InputEventMouseButton.new()
	_down.button_index = MOUSE_BUTTON_LEFT
	_down.pressed = true
	_down.position = _pos
	_down.global_position = _pos
	Input.parse_input_event(_down)
	await get_tree().process_frame
	var _up := InputEventMouseButton.new()
	_up.button_index = MOUSE_BUTTON_LEFT
	_up.pressed = false
	_up.position = _pos
	_up.global_position = _pos
	Input.parse_input_event(_up)
	await get_tree().process_frame

func HoverAt(pos: Vector2) -> String:
	var _move := InputEventMouseMotion.new()
	_move.position = pos
	_move.global_position = pos
	Input.parse_input_event(_move)
	await get_tree().process_frame
	var _c = get_viewport().gui_get_hovered_control()
	if _c == null:
		return "NULL"
	return "%s(%s) text=%s" % [_c.get_class(), _c.name, (_c.text if _c is Button or _c is Label else "")]

func Run() -> void:
	if not await Kernel.Boot():
		print("M7 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	await Wait(1.5)
	loader = view.get("loader")
	env = view.get("env")
	var _dl = loader.get("DisasterLayer")

	var _teamBtn := FindButton("队伍")
	print("M7 teamBtn=", (_teamBtn.name if _teamBtn != null else "NULL"),
		" panelVisible=", loader.get("DebugPanel").visible)
	if _teamBtn != null:
		await RealClick(_teamBtn)
		await Wait(0.3)
	print("M7 after team click panelVisible=", loader.get("DebugPanel").visible)

	var _tyBtn := FindButton("飓风")
	if _tyBtn == null:
		print("M7 typhoon button NOT FOUND")
	else:
		var _center := _tyBtn.get_global_rect().get_center()
		print("M7 typhoonBtn rect=", _tyBtn.get_global_rect(), " disabled=", _tyBtn.disabled,
			" hover=", await HoverAt(_center))
		var _before: int = (_dl.get("disasters") as Array).size()
		await RealClick(_tyBtn)
		for _i in range(60):
			await get_tree().process_frame
		var _dis: Array = _dl.get("disasters")
		var _items := 0
		if not _dis.is_empty():
			_items = ((_dis[0] as Dictionary).get("items", []) as Array).size()
		print("M7 typhoon real-click before=", _before, " after=", _dis.size(), " items=", _items)

	var _thBtn := FindButton("雷击")
	if _thBtn != null:
		var _center2 := _thBtn.get_global_rect().get_center()
		print("M7 thunderBtn hover=", await HoverAt(_center2))
		await RealClick(_thBtn)
		for _i in range(30):
			await get_tree().process_frame
		print("M7 thunder flash=", view.get("WeatherFlash").visible)

	var _digBtn := FindButton("挖掘")
	if _digBtn != null:
		var _center3 := _digBtn.get_global_rect().get_center()
		print("M7 digBtn rect=", _digBtn.get_global_rect(), " hover=", await HoverAt(_center3))
		await RealClick(_digBtn)
		await Wait(0.3)
		print("M7 dig clicked")
	print("M7 done")
	get_tree().quit(0)
