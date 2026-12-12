extends Node

## 悬停提亮 + 天青雾截图探针（窗口模式才有图）：
## 传送到客栈旁 → 对客栈格调用悬停高亮 → 截一张；再清掉 → 截一张对比。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/HoverFogProbe.tscn

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("HOVER_PROBE boot fail")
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
		print("HOVER_PROBE load timeout")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8).timeout

	var _store = view.get("loader").get("objectStore")
	var _inn := {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "prop" \
				and str((_raw as Dictionary).get("variant", "")) == "inn":
			_inn = _raw
			break
	if _inn.is_empty():
		print("HOVER_PROBE no inn")
		get_tree().quit(1)
		return
	var _cell := Vector2i(int(_inn.get("x", -1)), int(_inn.get("y", -1)))
	var _stand := FindStand(_store, _cell, 1, 3)
	if _stand.x >= 0:
		view.get("inputView").call("TeleportHero", _stand)
	await get_tree().create_timer(1.4).timeout
	view.get("hudView").call("UpdateHoverHighlight", _cell)
	await get_tree().create_timer(0.25).timeout
	print("HOVER_PROBE hover=%s" % str(view.get("hudView").get("hoverObjId")))
	await Shot("res://tests/hoverOn.png")
	view.get("hudView").call("ClearHoverHighlight")
	await get_tree().create_timer(0.2).timeout
	await Shot("res://tests/hoverOff.png")

	# 罗盘只在拖动时出现：按下不弹，微动不弹，拖过阈值才弹。
	var _stick = view.get("hudView").get("VirtualJoystick")
	view.get("inputView").call("BeginFloatingStick", "mouse", Vector2(640, 360))
	var _shownPress: bool = _stick != null and _stick.visible
	view.get("inputView").call("UpdateFloatingStick", Vector2(648, 360))
	var _shownTiny: bool = _stick != null and _stick.visible
	view.get("inputView").call("UpdateFloatingStick", Vector2(700, 360))
	var _shownDrag: bool = _stick != null and _stick.visible
	view.get("inputView").call("CancelFloatingStick")
	print("HOVER_PROBE stick press=%s tiny=%s drag=%s" % [
		str(_shownPress), str(_shownTiny), str(_shownDrag)])

	# 大雾天气：雾色应为天青（白里透蓝）。
	view.get("_env").call("OnDebugWeather", "fog")
	await get_tree().create_timer(1.2).timeout
	await Shot("res://tests/weatherFog.png")
	print("HOVER_PROBE done")
	get_tree().quit(0)


func FindStand(store, center: Vector2i, minDist: int, maxDist: int) -> Vector2i:
	for _radius in range(minDist, maxDist + 1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = center + (_offset as Vector2i)
			if store.Has(_cell):
				continue
			if bool(view.call("InteractionCellWalkable", _cell)):
				return _cell
	return Vector2i(-1, -1)


func Shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
