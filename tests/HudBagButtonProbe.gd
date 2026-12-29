extends Node

## HUD 右侧按钮组：包裹/制作与其它按钮同尺寸；包裹开背包；符 buff 时长 ≥600 秒。

const HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
const INPUT_MODEL_SCRIPT := preload("res://Assets/Scripts/Input/InputModel.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	get_window().size = Vector2i(1280, 720)
	get_viewport().size = Vector2i(1280, 720)
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _login: Dictionary = await Kernel.Account.Login()
	if not bool(_login.get("ok", false)):
		print("BAG login failed")
		get_tree().quit(1)
		return
	await Kernel.Saves.LoadRemote()
	DataMgr.Instance.OnPlayerLoaded()
	var _hud := (load(HUD_SCENE) as PackedScene).instantiate() as Control
	_hud.size = Vector2(1280, 720)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(_hud)
	_hud.size = Vector2(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	var _bag := _hud.get_node_or_null("%BagButton") as Button
	var _craft := _hud.get_node_or_null("%CraftButton") as Button
	var _mapBtn := _hud.get_node_or_null("%MapButton") as Button
	var _dig := _hud.get_node_or_null("%DigButton") as Button
	Check(_bag != null, "存在包裹按钮")
	Check(_craft != null, "存在制作按钮")
	if _bag == null or _craft == null or _mapBtn == null:
		Finish()
		return
	Check(_bag.text.begins_with("包裹"), "按钮文案为包裹（%s）" % _bag.text)
	# headless 里容器不展开，绝对尺寸由实机渲染核对；这里按场景里的 offset 规格比对
	var _bagW := _bag.offset_right - _bag.offset_left
	var _bagH := _bag.offset_bottom - _bag.offset_top
	var _craftW := _craft.offset_right - _craft.offset_left
	var _craftH := _craft.offset_bottom - _craft.offset_top
	var _mapW := _mapBtn.offset_right - _mapBtn.offset_left
	var _mapH := _mapBtn.offset_bottom - _mapBtn.offset_top
	Check(is_equal_approx(_bagW, _mapW) and is_equal_approx(_bagH, _mapH),
		"包裹与右侧按钮同规格（%.0f×%.0f = %.0f×%.0f）" % [_bagW, _bagH, _mapW, _mapH])
	Check(is_equal_approx(_craftW, _mapW) and is_equal_approx(_craftH, _mapH),
		"制作与右侧按钮同规格（%.0f×%.0f = %.0f×%.0f）" % [_craftW, _craftH, _mapW, _mapH])
	# 行距也要一致：左列两行的间距 = 右侧两行的间距
	var _leftGap: float = _bag.offset_top - _craft.offset_bottom
	var _rightGap: float = _hud.get_node("%SettingsButton").offset_top - _mapBtn.offset_bottom
	Check(is_equal_approx(_leftGap, _rightGap), "左列行距与右侧一致（%.0f vs %.0f）" % [_leftGap, _rightGap])
	# 原有六个按钮位置不许动（与改动前的绝对坐标逐像素一致）
	var _expect := {
		"MapButton": Vector2(-356, -98), "BackButton": Vector2(-292, -98),
		"SettingsButton": Vector2(-356, -72), "AIButton": Vector2(-292, -72),
		"ShopButton": Vector2(-356, -46), "DigButton": Vector2(-292, -46),
	}
	for _nm in _expect.keys():
		var _b := _hud.get_node_or_null("%" + _nm) as Control
		var _want: Vector2 = _expect[_nm]
		var _rel := Vector2.ZERO
		if _b != null:
			_rel = _b.get_global_rect().position - _hud.size
		Check(_b != null and _rel.is_equal_approx(_want),
			"%s 仍在原位（%s，期望 %s）" % [_nm, str(_rel), str(_want)])
	Check(is_equal_approx(_craft.offset_left, _bag.offset_left),
		"制作/包裹占据原竖长按钮的一列")
	# 两格同行相邻，不重叠，不压底栏
	var _bagRect := Rect2(_bag.offset_left, _bag.offset_top, _bagW, _bagH)
	var _craftRect := Rect2(_craft.offset_left, _craft.offset_top, _craftW, _craftH)
	Check(not _bagRect.intersects(_craftRect), "包裹与制作不重叠")
	Check(_bagRect.position.y >= _craftRect.end.y - 1.0, "包裹在制作正下方（同一列）")
	Check(is_equal_approx(_bagRect.position.x, _craftRect.position.x), "包裹与制作左对齐")
	# 包裹开背包：信号由 WorldView 接线；这里直接验按钮绑定的收件人存在且会发事件
	var _opened := {"hit": false}
	var _handler := func(_payload: Variant) -> void: _opened["hit"] = true
	Kernel.Events.Subscribe(Topics.CHARACTER_OPEN_REQUESTED, _handler, 0, false, self)
	# 独立实例不负责接线（WorldView 才接），接线验证放到实机探针。
	# 直接调 bridge 的入口，验证它确实派发事件
	var _bridge = load("res://Assets/Scripts/Adventure/WorldHudBridge.gd").new()
	_bridge.call("OpenBag")
	await get_tree().process_frame
	Check(bool(_opened["hit"]), "包裹入口发出打开角色/背包事件")
	_bridge.free()
	# 快捷键 B 已绑定
	var _hasB := false
	for _ev in InputMap.action_get_events(INPUT_MODEL_SCRIPT.INPUT_ACTION_NAMES[INPUT_MODEL_SCRIPT.ACTION_CHARACTER]):
		if _ev is InputEventKey and (_ev as InputEventKey).physical_keycode == KEY_B:
			_hasB = true
	Check(_hasB, "B 键绑定角色/背包")
	# 符 buff 时长
	var _reveal := GrantDuration("透视符")
	var _swift := GrantDuration("神行符")
	Check(_reveal >= 600.0, "透视符时长 %.0f 秒 ≥ 600" % _reveal)
	Check(_swift >= 600.0, "神行符时长 %.0f 秒 ≥ 600" % _swift)
	# 实际使用一张符，buff 剩余应 ≈600
	var _uid := ""
	for _stack in MetaMgr.Instance.Saves.Data.get("board", []):
		if _stack is Dictionary and str((_stack as Dictionary).get("defId", "")) == "透视符":
			_uid = str((_stack as Dictionary).get("uid", ""))
			break
	if _uid.is_empty():
		DataMgr.Instance.AddItem("透视符", 1)
		await get_tree().process_frame
		for _stack in MetaMgr.Instance.Saves.Data.get("board", []):
			if _stack is Dictionary and str((_stack as Dictionary).get("defId", "")) == "透视符":
				_uid = str((_stack as Dictionary).get("uid", ""))
				break
	var _use: Dictionary = await MetaMgr.Instance.UseFinalItem(_uid)
	var _remain: float = MetaMgr.Instance.BuffRemain("reveal")
	print("BAG use_ok=%s remain=%.1f" % [str(_use.get("ok", false)), _remain])
	Check(_remain > 590.0, "使用后剩余 %.0f 秒（≥590）" % _remain)
	Finish()


func GrantDuration(tag: String) -> float:
	var _def: Dictionary = DataMgr.Instance.Item(tag)
	var _grant: Variant = _def.get("grant", {})
	if _grant is Dictionary:
		return float((_grant as Dictionary).get("durationSeconds", 0.0))
	return 0.0


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
