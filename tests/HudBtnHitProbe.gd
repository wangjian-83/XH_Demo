extends Node

## 临时探针：不同窗口尺寸下右侧按钮组的矩形与点击归属。
## 用法： --resolution 720x1280 等；打印 shop/dig 矩形、重叠、点 shop 谁收到。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false
var shopHits := 0
var digHits := 0


func _ready() -> void:
	print("PROBE boot")
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _host := Control.new()
	get_tree().root.add_child(_host)
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_host.size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func() -> void:
		_host.size = get_viewport().get_visible_rect().size
		print("PROBE size_changed -> host=%s visible=%s" % [
			str(_host.size), str(get_viewport().get_visible_rect().size)]))
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 60000:
			print("PROBE load timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func ClickAt(pos: Vector2) -> void:
	var _motion := InputEventMouseMotion.new()
	_motion.position = pos
	_motion.global_position = pos
	get_viewport().push_input(_motion)
	await get_tree().process_frame
	var _press := InputEventMouseButton.new()
	_press.button_index = MOUSE_BUTTON_LEFT
	_press.pressed = true
	_press.position = pos
	_press.global_position = pos
	get_viewport().push_input(_press)
	await get_tree().process_frame
	var _release := InputEventMouseButton.new()
	_release.button_index = MOUSE_BUTTON_LEFT
	_release.pressed = false
	_release.position = pos
	_release.global_position = pos
	get_viewport().push_input(_release)
	await get_tree().process_frame


func Run() -> void:
	await get_tree().create_timer(1.2).timeout
	var _win := DisplayServer.window_get_size()
	var _vis := get_viewport().get_visible_rect()
	print("PROBE win=%s visible=%s canvas_transform=%s" % [
		str(_win), str(_vis.size), str(get_viewport().get_canvas_transform())])
	print("PROBE window_get_size2d=%s" % str(get_window().size))

	var _hud: Control = view.get_node("UIViewCenter/WorldHud")
	var _shop := _hud.get_node("ShopButton") as Button
	var _dig := _hud.get_node("DigButton") as Button
	_shop.pressed.connect(func() -> void: shopHits += 1)
	_dig.pressed.connect(func() -> void: digHits += 1)
	print("PROBE hud rect=%s" % str(_hud.get_global_rect()))
	print("PROBE shop=%s" % str(_shop.get_global_rect()))
	print("PROBE dig =%s" % str(_dig.get_global_rect()))
	print("PROBE overlap=%s" % str(_shop.get_global_rect().intersects(_dig.get_global_rect())))

	var _sc := _shop.get_global_rect().get_center()
	await ClickAt(_sc)
	var _hv: Control = get_viewport().gui_get_hovered_control()
	print("PROBE click shop %s -> shop_hits=%d dig_hits=%d hovered=%s" % [
		str(_sc), shopHits, digHits, _hv.name if _hv != null else "none"])
	get_tree().quit(0)
