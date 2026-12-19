extends Node

## 世界键位实机探针：世界加载完后按 M/Esc/B/A，确认都走 Input 路由且行为与迁移前一致。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

var passCount := 0
var fail := 0
var view: Control = null
var inputService = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/inputProbeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "inputProbeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	inputService = Kernel.GetService("input")
	Check(inputService != null, "input 服务存在")
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)
	while not bool(view.get("loaded")):
		await get_tree().process_frame
	await WaitFrames(2)

	var _unit := view.get_node_or_null("OtherCenter/WorldInput")
	Check(_unit != null, "WorldInput 已挂在世界场景")
	Check(_unit != null and inputService.IsRegistered(_unit), "WorldInput 已注册到 InputService")

	var _bigMap: Control = view.get("HudView").get("BigMap")
	await Press(KEY_M)
	Check(_bigMap != null and _bigMap.visible, "M 打开大地图")
	await Press(KEY_ESCAPE)
	Check(_bigMap != null and not _bigMap.visible, "Esc 关闭大地图")

	await Press(KEY_B)
	await WaitFrames(3)
	Check(UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"character"), "B 打开角色面板")
	await Press(KEY_B)
	await WaitFrames(3)
	Check(not UIMgr.Instance.IsViewOpen(&"character"), "B 再按关闭角色面板")

	await Press(KEY_A)
	Check(bool(view.get("InputView").get("RangeActive")), "A 打开移动范围")
	await Press(KEY_A)
	Check(not bool(view.get("InputView").get("RangeActive")), "A 再按收起移动范围")

	# 移动轮询和离散动作读同一份 InputMap：改键后这里不用动。
	Input.action_press(INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_LEFT))
	await WaitFrames(1)
	var _vecLeft: Vector2 = view.get("InputView").call("KeyboardScreenVector")
	Check(_vecLeft.x < 0.0, "移动轮询读 InputMap：向左")
	Input.action_release(INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_LEFT))

	INPUT_MGR_SCRIPT.Instance.SetKey(INPUT_MODEL.ACTION_MOVE_LEFT, 0, KEY_Z)
	var _zDown := InputEventKey.new()
	_zDown.physical_keycode = KEY_Z
	_zDown.keycode = KEY_Z
	_zDown.pressed = true
	Input.parse_input_event(_zDown)
	await WaitFrames(2)
	var _vecZ: Vector2 = view.get("InputView").call("KeyboardScreenVector")
	Check(_vecZ.x < 0.0, "改键后 Z 驱动向左")
	var _zUp := InputEventKey.new()
	_zUp.physical_keycode = KEY_Z
	_zUp.keycode = KEY_Z
	_zUp.pressed = false
	Input.parse_input_event(_zUp)
	await WaitFrames(1)
	var _vecStop: Vector2 = view.get("InputView").call("KeyboardScreenVector")
	Check(_vecStop.length() <= 0.0001, "松开 Z 后方向归零")
	INPUT_MGR_SCRIPT.Instance.ResetBindings()

	var _hud = view.get("HudView").get("hud")
	var _chatPopup: Control = _hud.get("chatPopup") if _hud != null else null
	var _chatInput: Control = _hud.get("chatInput") if _hud != null else null
	_hud.call("ToggleChatPanel")
	await WaitFrames(2)
	Check(_chatPopup != null and _chatPopup.visible, "聊天弹窗已打开（输入框聚焦）")
	await Press(KEY_ESCAPE)
	Check(_chatPopup != null and not _chatPopup.visible, "Esc 关闭聊天（输入框聚焦）")

	_hud.call("ToggleChatPanel")
	await WaitFrames(2)
	_chatInput.release_focus()
	await WaitFrames(2)
	await Press(KEY_ESCAPE)
	Check(_chatPopup != null and not _chatPopup.visible, "Esc 关闭聊天（无焦点走 HudInput）")

	Finish()


func Press(code: int) -> void:
	var _event := InputEventKey.new()
	_event.physical_keycode = code
	_event.keycode = code
	_event.pressed = true
	Input.parse_input_event(_event)
	await WaitFrames(2)


func WaitFrames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + text)
	else:
		fail += 1
		print("  FAIL " + text)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
