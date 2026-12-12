extends Node

## 客栈门口站立点实机截图 + 触发方式验收：
## 1) 落点=门格、可走；
## 2) 确定触发：走到门格不自动开门；站在门格上点击才开；
## 3) 门直接触发：走到门格那一拍自动开。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/InnDoorShotProbe.tscn

const TOPICS_SCRIPT := preload("res://Assets/Scripts/Core/events/Topics.gd")

var view: Node = null
var roomRequests := 0


func _ready() -> void:
	call_deferred("Run")


func CountRoomRequest(_payload: Variant = null) -> void:
	roomRequests += 1


func Run() -> void:
	if not await Kernel.Boot():
		print("INN_DOOR_PROBE boot fail")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("INN_DOOR_PROBE timeout")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8).timeout

	var _store = view.get("loader").get("objectStore")
	var _interaction = view.get("loader").get("interaction")
	var _inn := {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "prop" \
				and str((_raw as Dictionary).get("variant", "")) == "inn":
			_inn = _raw
			break
	if _inn.is_empty():
		print("INN_DOOR_PROBE no inn")
		get_tree().quit(1)
		return
	var _anchor := Vector2i(int(_inn.get("x", -1)), int(_inn.get("y", -1)))
	# 从“屋后”方向算落点：屋后 = 锚点往门点的反方向。
	var _id: String = _interaction.call("ObjectId", _inn)
	var _info: Variant = _interaction.get("pointInfo").get(_id, null)
	var _behind := _anchor + Vector2i(-3, -3)
	if _info is Dictionary:
		var _doorRaw: Variant = _info.get("doorCell", null)
		if _doorRaw is Vector2i:
			_behind = _anchor + (_anchor - (_doorRaw as Vector2i)) * 2
	var _stand: Vector2i = _interaction.call("NearestWalkable", _inn, _behind, true)
	var _art: Rect2 = _interaction.call("ArtRectOf", _inn)
	var _standWorld: Vector2 = _interaction.call("CellWorld", _stand)
	# 判定口径（11-14 定案）：门格在门板上（红圈内部）时不能站门格——
	# 落点必须是门前半平面（相对门格 dx+dy>=1）里最近的可走格，也就是门外台阶。
	var _doorCell := Vector2i(-9999, -9999)
	if _info is Dictionary:
		var _doorRaw: Variant = _info.get("doorCell", null)
		if _doorRaw is Vector2i:
			_doorCell = _doorRaw
	var _standRel := _stand - _doorCell
	var _standFront := _doorCell.x >= 0 and _standRel.x + _standRel.y >= 1
	var _standIsDoor := _stand == _doorCell
	var _walkOk := bool(_interaction.call("Walkable", _stand))
	var _triggerOk := bool(_interaction.call("InTriggerZone", _inn, _stand))
	print("INN_DOOR_PROBE anchor=%s door=%s stand=%s rel=%s stand_is_door=%s stand_front=%s walk_ok=%s trigger_at_stand=%s" % [
		str(_anchor), str(_doorCell), str(_stand), str(_standRel), str(_standIsDoor),
		str(_standFront), str(_walkOk), str(_triggerOk)])
	# 门只是寻路点：踏进门格/落点都不该触发任何交互（confirm 模式）。
	_interaction.call("UpdateHeroCell", _stand, false)
	var _contactFired: bool = (_interaction.get("enterInside") as Dictionary).has(_id)
	_interaction.call("UpdateHeroCell", _stand + Vector2i(3, 3), false)
	print("INN_DOOR_PROBE contact_fired=%s (confirm 模式应为 false：门不直接触发)" % str(_contactFired))
	# 设置开「门直接触发」：走位落点变成接触触发——进→记账、离开→清、再进→再触发。
	_interaction.call("SetDoorAutoTrigger", true)
	_interaction.call("UpdateHeroCell", _stand, false)
	var _autoFired: bool = (_interaction.get("enterInside") as Dictionary).has(_id)
	_interaction.call("UpdateHeroCell", _stand + Vector2i(3, 3), false)
	var _autoCleared: bool = not (_interaction.get("enterInside") as Dictionary).has(_id)
	_interaction.call("UpdateHeroCell", _stand, false)
	var _autoRefired: bool = (_interaction.get("enterInside") as Dictionary).has(_id)
	_interaction.call("SetDoorAutoTrigger", false)
	print("INN_DOOR_PROBE auto_mode fired=%s cleared=%s refired=%s" % [
		str(_autoFired), str(_autoCleared), str(_autoRefired)])
	# ── 确定触发验收（走位不再自动结算）──
	Kernel.Events.Subscribe(TOPICS_SCRIPT.ROOM_ENTER_REQUESTED, CountRoomRequest, 0, false, self)
	var _farCell := _stand + Vector2i(4, 2)
	roomRequests = 0
	var _clickFar: Dictionary = _interaction.call("HandleCellClick", _doorCell, _farCell, true)
	var _pendingAfterClick := str(_interaction.get("pendingId"))
	var _walkToOk: bool = _clickFar.get("walkTo", Vector2i(-1, -1)) == _stand
	_interaction.call("UpdateHeroCell", _stand, true)
	var _confirmNoAuto := roomRequests == 0
	# 站在落点上再点：立即触发
	_interaction.call("HandleCellClick", _doorCell, _stand, true)
	var _clickAtDoor := roomRequests == 1
	_interaction.call("UpdateHeroCell", _farCell, false)
	_interaction.call("UpdateHeroCell", _stand, true)
	print("INN_DOOR_PROBE confirm walk_to_door=%s pending_cleared=%s no_auto_on_arrive=%s click_at_door_triggers=%s requests=%d" % [
		str(_walkToOk), str(_pendingAfterClick.is_empty()), str(_confirmNoAuto),
		str(_clickAtDoor), roomRequests])
	view.get("inputView").call("TeleportHero", _stand)
	await get_tree().create_timer(1.2).timeout
	await Shot("res://tests/innDoorStand.png")
	print("INN_DOOR_PROBE done")
	get_tree().quit(0)


func Shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
