extends Control

## T 面板非模态探针：面板开着时地图鼠标事件，WASD 直走照常，ESC 能关面板。

var checks := 0
var failed := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AdventureMgr.Instance.SetPendingMapPath("")
	var _world: Node = (load(ConstDefine.SCENE_WORLD) as PackedScene).instantiate()
	add_child(_world)
	var _waited := 0.0
	while _waited < 150.0:
		await get_tree().process_frame
		_waited += get_process_delta_time()
		if _world == null or not is_instance_valid(_world):
			break
		if bool(_world.get("loaded")):
			break
	if _world == null or not bool(_world.get("loaded")):
		Check(false, "世界加载")
		Finish()
		return
	await get_tree().create_timer(0.3).timeout
	var _inputView = _world.get("inputView")
	_inputView.set("moveMode", "direct")
	_inputView.call("ApplyMoveMode")

	var _panel: Control = _world.get("hudView").get("TeamEditPanel")
	_world.call("InputToggleTeamEdit")
	await get_tree().process_frame
	Check(_panel.visible, "T 打开面板")
	Check(bool(_world.get("inputView").call("DirectInputAllowed")), "面板开着直走输入仍允许")
	Check(str(_world.get("inputView").call("EffectiveMoveMode")) == "direct", "当前是直走模式")

	Check(await WalkDirect(_world), "面板开着 WASD 仍能走")

	SendEscape()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(not _panel.visible, "ESC 关闭面板")
	Finish()


## 直走模式：按住一个方向几帧，看脚下 token 是否真的位移；被挡就换下一个方向。
func WalkDirect(world: Node) -> bool:
	var _token: Control = world.get("heroView").get("_heroToken")
	var _start := _token.position
	for _key in [KEY_D, KEY_S, KEY_A, KEY_W]:
		SendKey(_key, true)
		for _i in range(20):
			await get_tree().process_frame
			if _token.position.distance_to(_start) > 1.0:
				SendKey(_key, false)
				await get_tree().process_frame
				return true
		SendKey(_key, false)
		await get_tree().process_frame
	return false


func SendKey(key: Key, pressed: bool) -> void:
	var _event := InputEventKey.new()
	_event.keycode = key
	_event.physical_keycode = key
	_event.pressed = pressed
	Input.parse_input_event(_event)


func SendEscape() -> void:
	SendKey(KEY_ESCAPE, true)


func Check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("[CHECK] OK  ", label)
	else:
		failed += 1
		print("[CHECK] FAIL ", label)


func Finish() -> void:
	print("[NONMODAL_PROBE] checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed > 0 else 0)
