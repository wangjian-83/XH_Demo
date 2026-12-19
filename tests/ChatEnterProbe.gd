extends Node

## 回车快速聊天探针：加载真实世界，直接给 HudInput 一个 Enter，确认聊天弹窗打开并抓焦点。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/ChatEnterProbe.tscn

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.4).timeout
	var _hud: Node = view.get("HudView").get("hud")
	Check(_hud != null, "HUD 已挂")
	if _hud == null:
		Finish()
		return
	var _popup: PanelContainer = _hud.get("chatPopup")
	var _input: TextEdit = _hud.get("chatInput")
	Check(_popup != null and not _popup.visible, "聊天弹窗初始关闭")
	var _unit: Node = _hud.find_child("HudInput", true, false)
	Check(_unit != null, "HudInput 存在")
	if _unit != null:
		var _ev := InputEventKey.new()
		_ev.keycode = KEY_ENTER
		_ev.physical_keycode = KEY_ENTER
		_ev.pressed = true
		var _ok = _unit.call("HandleInput", _ev)
		Check(_ok == true, "Enter 被 HudInput 接住")
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_popup.visible, "Enter 打开聊天弹窗")
	Check(_input.has_focus(), "聊天输入框抓到焦点")
	# 弹窗开着时再按 Enter 不能再抢：输入框自己收回车发送。
	var _ev2 := InputEventKey.new()
	_ev2.keycode = KEY_ENTER
	_ev2.physical_keycode = KEY_ENTER
	_ev2.pressed = true
	var _ok2 = _unit.call("HandleInput", _ev2)
	Check(_ok2 == false, "聊天开着时 Enter 不再重复打开")
	_hud.call("InputCloseChat")
	await get_tree().process_frame
	Check(not _popup.visible, "Esc/关闭后聊天收起")
	Finish()


func Finish() -> void:
	print("PROBE chat_enter done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
