extends Node

## 一次性探针：聊天日志不截断，聊天输入是独立弹窗，世界事件框无滚动条且不接鼠标。


var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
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
	await get_tree().create_timer(0.5).timeout
	# 聊天/底栏这套 9.4 搬进 UI 件 hud_bar：输入框，日志，弹窗都从 _hud 取，不读视图里的旧字段。
	var _hud: Node = view.get("HudView").get("hud")
	var _popup: PanelContainer = _hud.get("chatPopup")
	var _input: TextEdit = _hud.get("chatInput")
	var _scroll: ScrollContainer = _hud.get("chatScroll")
	var _log: VBoxContainer = _hud.get("chatLog")
	var _eventScroll: ScrollContainer = _hud.get("eventScroll")
	print("PROBE popup_visible=%s scroll_mode=%d event_mode=%d event_filter=%d" % [
		str(_popup.visible), _scroll.vertical_scroll_mode,
		_eventScroll.vertical_scroll_mode, _eventScroll.mouse_filter])
	for _i in range(4):
		view.get("HudView").call("PushChat", "测试聊天 %d" % (_i + 1))
	await get_tree().create_timer(0.3).timeout
	var _last := _log.get_child(_log.get_child_count() - 1) as Control
	var _spread := _last.global_position.y + _last.size.y - (_scroll.global_position.y + _scroll.size.y)
	print("PROBE closed lines=%d last_bottom_over=%+.1f scroll_h=%.1f" % [
		_log.get_child_count(), _spread, _scroll.size.y])
	# headless 下拿不到视口纹理：存图只在有窗口时做，功能断言不依赖它。
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/chatClosed.png")
			print("PROBE saved res://tests/_chat_closed.png")
	_hud.call("ToggleChatPanel")
	await get_tree().create_timer(0.3).timeout
	print("PROBE open visible=%s focus=%s rect=%s" % [
		str(_popup.visible), str(_input.has_focus()), str(_popup.get_global_rect())])
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/chatOpen.png")
			print("PROBE saved res://tests/_chat_open.png")
	_input.text = "/m 50,60"
	_hud.call("SendChat")
	await get_tree().process_frame
	_last = _log.get_child(_log.get_child_count() - 1) as Control
	print("PROBE cmd hero=%s last=%s" % [
		str(view.get("HeroView").get("HeroCell")), (_last as RichTextLabel).get_parsed_text()])
	# Esc 关闭
	var _ev := InputEventKey.new()
	_ev.keycode = KEY_ESCAPE
	_ev.pressed = true
	_hud.call("OnChatInputGuiInput", _ev)
	await get_tree().process_frame
	print("PROBE esc visible=%s" % str(_popup.visible))
	print("PROBE done")
	get_tree().quit(0)
