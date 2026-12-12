extends Node

## 一次性探针：世界事件运行时推一条台风 -> 检查左下角事件框的文字和可见性。


var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	# Kernel.boot 已移出 WorldView（10.2 搬家）：探针自己先起底座再装世界。
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _runtime = view.get("loader").get("_worldEvents")
	print("PROBE runtime=%s" % str(_runtime != null))
	# 底栏事件日志 9.4 搬进 UI 件 hud_bar：从 _hud 取。
	var _hud: Node = view.get("hudView").get("hud")
	var _log: VBoxContainer = _hud.get("eventLog")
	print("PROBE before=%d" % _log.get_child_count())
	_runtime.call("Fire", "typhoon", 3)
	await get_tree().create_timer(0.4).timeout
	print("PROBE after=%d" % _log.get_child_count())
	for _child in _log.get_children():
		if _child is Label:
			print("PROBE line=%s" % (_child as Label).text)
	var _scroll: ScrollContainer = _hud.get("eventScroll")
	print("PROBE scroll_visible=%s size=%s scroll=%d max=%d" % [
		str(_scroll.is_visible_in_tree()), str(_scroll.size),
		_scroll.scroll_vertical, int(_scroll.get_v_scroll_bar().MAX_VALUE)])
	for _child in _log.get_children():
		if _child is Label:
			print("PROBE label_size=%s" % str((_child as Label).size))
	var _hudLayer := view.get_node_or_null("HUD") as CanvasLayer
	print("PROBE hud_layer=%d" % (_hudLayer.layer if _hudLayer != null else -1))
	var _box: Control = _scroll.get_parent()
	print("PROBE box_visible=%s size=%s" % [
		str(_box.is_visible_in_tree()), str(_box.size)])
	# 再塞 6 条，看看超出高度后最新一条是否可见。
	# 事件推条入口随搬家改名：世界事件文案经 _on_world_event_text 转给 hud。
	for _i in range(6):
		view.call("OnWorldEventText", "测试事件 %d" % (_i + 1))
	await get_tree().create_timer(0.3).timeout
	print("PROBE overflow count=%d scroll=%d max=%d page=%d" % [
		_log.get_child_count(), _scroll.scroll_vertical,
		int(_scroll.get_v_scroll_bar().MAX_VALUE),
		int(_scroll.get_v_scroll_bar().page)])
	var _last := _log.get_child(_log.get_child_count() - 1) as Control
	var _lastTop := _last.global_position.y - _scroll.global_position.y
	print("PROBE last_top=%.1f scroll_h=%.1f last_text=%s" % [
		_lastTop, _scroll.size.y, (_last as Label).text])
	# headless 下拿不到视口纹理：存图只在有窗口时做，功能断言不依赖它。
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/eventlogShot.png")
			print("PROBE saved res://tests/eventlogShot.png")
	print("PROBE done")
	get_tree().quit(0)
