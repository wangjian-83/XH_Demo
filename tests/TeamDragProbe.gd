extends Control

## 队伍面板拖拽探针：真场景，假 Meta，模拟鼠标把卡池第 3 人拖到当前队伍第 3 格。

const PANEL_SCENE := preload("res://Assets/Resources/UI/Team/TeamEditPanel.tscn")


class FakeMeta:
	var heroes: Array = ["剑客", "蚌精", "狐灵"]
	var teamIds: Array = ["剑客", "蚌精"]
	var splitIds: Array = ["狐灵"]

	func OwnedHeroIds() -> Array:
		return heroes

	func Team() -> Array:
		return teamIds

	func SplitTeam() -> Array:
		return splitIds

	func HeroLevel(_heroId: String) -> int:
		return 1

	func SetTeams(nextTeam: Array, nextSplit: Array) -> void:
		teamIds = nextTeam.duplicate()
		splitIds = nextSplit.duplicate()


func _ready() -> void:
	# 这是真实鼠标事件驱动的 UI 拖拽探针：无头模式没有窗口/命中测试，拖不动。
	# 无头下直接跳过，避免误报失败；要在有窗口的编辑器里跑。
	if DisplayServer.get_name() == "headless":
		print("[DRAG_PROBE] SKIP（无头模式不支持真实鼠标拖拽，需在有窗口环境运行）")
		get_tree().quit(0)
		return
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var _panel := PANEL_SCENE.instantiate()
	_panel.visible = true
	add_child(_panel)
	var _fake := FakeMeta.new()
	_panel.set("meta", _fake)
	_panel.set("heroIds", _fake.heroes.duplicate())
	_panel.set("teamIds", _fake.TeamIds.duplicate())
	_panel.set("splitIds", _fake.splitIds.duplicate())
	_panel.call("Refresh")
	for _i in range(3):
		await get_tree().process_frame

	var _source: Button = (_panel.get("poolCells") as Array)[2]
	var _target: Button = (_panel.get("teamACells") as Array)[2]
	var _from := _source.get_global_rect().get_center()
	var _to := _target.get_global_rect().get_center()
	print("[DRAG_PROBE] from=%s to=%s before team=%s split=%s" % [str(_from), str(_to), str(_fake.TeamIds), str(_fake.splitIds)])
	Input.warp_mouse(_from)
	await get_tree().process_frame
	SendMouseButton(_from, true)
	await get_tree().process_frame
	for _i in range(6):
		var _point := _from.lerp(_to, float(_i + 1) / 6.0)
		var _motion := InputEventMouseMotion.new()
		_motion.position = _point
		_motion.global_position = _point
		_motion.relative = _point - _from
		_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(_motion)
		await get_tree().process_frame
	# 无头模式没有真实绘制，等 frame_post_draw 会永久挂起；只在有渲染时截图。
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://team_drag_shot.png")
	SendMouseButton(_to, false)
	await get_tree().process_frame
	await get_tree().process_frame
	print("[DRAG_PROBE] after team=%s split=%s" % [str(_fake.TeamIds), str(_fake.splitIds)])
	var _passed: bool = _fake.TeamIds == ["剑客", "蚌精", "狐灵"] and _fake.splitIds.is_empty()
	print("[DRAG_PROBE] %s" % ("PASS" if _passed else "FAIL"))
	get_tree().quit(0 if _passed else 2)


func SendMouseButton(pos: Vector2, pressed: bool) -> void:
	var _event := InputEventMouseButton.new()
	_event.button_index = MOUSE_BUTTON_LEFT
	_event.pressed = pressed
	_event.position = pos
	_event.global_position = pos
	_event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(_event)
