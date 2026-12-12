extends Control

## UI 输入策略探针：B 面板非模态可操控；设置面板暂停世界，Esc 关闭后恢复。

var checks := 0
var failed := 0
var moveKey := KEY_D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AdventureMgr.Instance.SetPendingMapPath("")
	var _world: Node = (load(ConstDefine.SCENE_WORLD) as PackedScene).instantiate()
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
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

	var _character: UIView = UIMgr.Instance.OpenPopup(&"character")
	await get_tree().process_frame
	Check(_character != null and UIMgr.Instance.IsViewOpen(&"character"), "B 面板打开")
	Check(not get_tree().paused, "B 面板不暂停世界")
	var _hoverBefore: Vector2i = _world.get("inputView").get("hoverCell")
	MoveMouse(Vector2(400, 300))
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_world.get("inputView").get("hoverCell") != _hoverBefore, "B 面板外鼠标事件仍进地图")
	var _walked := await WalkDirect(_world)
	Check(_walked, "B 面板开着角色能走")

	SendEscape()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(not UIMgr.Instance.IsViewOpen(&"character"), "Esc 关 B 面板")

	var _bigMap: Control = _world.get("hudView").get("BigMap")
	var _mapOpened := bool(_world.call("InputToggleBigMap"))
	await get_tree().process_frame
	Check(_mapOpened and _bigMap.visible, "M 大地图打开")
	var _mapBefore: Vector2 = (_world.get("heroView").get("_heroToken") as Control).position
	SendKey(moveKey, true)
	for _i in range(20):
		await get_tree().process_frame
	SendKey(moveKey, false)
	await get_tree().process_frame
	Check((_world.get("heroView").get("_heroToken") as Control).position.distance_to(_mapBefore) > 1.0, "大地图开着角色能走")
	SendEscape()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(not _bigMap.visible, "Esc 关大地图")

	var _settings: UIView = UIMgr.Instance.OpenPopup(&"settings", {}, true)
	await get_tree().process_frame
	Check(_settings != null and get_tree().paused, "设置面板暂停游戏")
	var _clock = Kernel.GetService("clock")
	var _clockBefore := float(_clock.TimeHours()) if _clock != null else 0.0
	var _before: Vector2 = (_world.get("heroView").get("_heroToken") as Control).position
	SendKey(moveKey, true)
	for _i in range(20):
		await get_tree().process_frame
	SendKey(moveKey, false)
	await get_tree().process_frame
	var _after: Vector2 = (_world.get("heroView").get("_heroToken") as Control).position
	Check(_before.distance_to(_after) < 0.5, "暂停期间角色不动")
	var _clockAfter := float(_clock.TimeHours()) if _clock != null else 0.0
	Check(absf(_clockAfter - _clockBefore) < 0.001, "暂停期间时钟停表")

	SendEscape()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(not UIMgr.Instance.IsViewOpen(&"settings"), "Esc 关设置面板")
	Check(not get_tree().paused, "关设置后恢复游戏")
	Check(await WalkDirect(_world), "恢复后角色能走")

	var _settings2: UIView = UIMgr.Instance.OpenPopup(&"settings", {}, true)
	await get_tree().process_frame
	var _closeButton := _settings2.find_child("CloseButton", true, false) as Button
	if _closeButton != null:
		var _pos := _closeButton.get_global_rect().get_center()
		SendMouseButton(_pos, true)
		await get_tree().process_frame
		SendMouseButton(_pos, false)
		await get_tree().process_frame
		await get_tree().process_frame
	Check(_settings2 == null or not UIMgr.Instance.IsViewOpen(&"settings"), "暂停时设置关闭按钮可用")
	Check(not get_tree().paused, "点关闭按钮后恢复游戏")
	Finish()


func MoveMouse(pos: Vector2) -> void:
	var _motion := InputEventMouseMotion.new()
	_motion.position = pos
	_motion.global_position = pos
	Input.parse_input_event(_motion)


func SendMouseButton(pos: Vector2, pressed: bool) -> void:
	var _event := InputEventMouseButton.new()
	_event.button_index = MOUSE_BUTTON_LEFT
	_event.pressed = pressed
	_event.position = pos
	_event.global_position = pos
	_event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(_event)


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
				moveKey = _key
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
	SendKey(KEY_ESCAPE, false)


func Check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("[CHECK] OK  ", label)
	else:
		failed += 1
		print("[CHECK] FAIL ", label)


func Finish() -> void:
	get_tree().paused = false
	UIMgr.Instance.CloseAll()
	print("[PAUSE_PROBE] checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed > 0 else 0)
