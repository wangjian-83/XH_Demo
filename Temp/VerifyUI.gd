extends Node

## 复核2：UI 按钮全链路台风、风摆、DebugPanel 可见性。

var view: Node = null

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	if not await Kernel.Boot():
		print("U3 boot FAIL"); get_tree().quit(2); return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new(); _host.size = Vector2(1280,720)
	add_child(_host)
	view = _packed.instantiate(); _host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("U3 world FAIL"); get_tree().quit(3); return
	await get_tree().create_timer(1.0).timeout
	var _hud = view.get("HudView")
	var _panel = _hud.get("DebugPanel") if _hud != null else null
	print("U3 panel=", _panel, " visible=", (_panel.visible if _panel else "NA"), " childs=", (_panel.get_child_count() if _panel else -1))
	# 找飓风按钮并按下（同真实点击链路）
	var _dl = view.get("loader").get("DisasterLayer")
	var _os = view.get("loader").get("ObjectStream")
	if _panel != null:
		for _c in _panel.get_children():
			if _c is Button and str((_c as Button).text).findn("飓") >= 0:
				print("U3 found button=", (_c as Button).text)
				(_c as Button).pressed.emit()
				break
	for _i in range(60):
		await get_tree().process_frame
	var _after: int = (_dl.get("disasters") as Array).size()
	var _tr = _dl.get("typhoonRect")
	var _fade: float = _dl.get("typhoonFade")
	print("U3 typhoon after=", _after, " fade=", _fade, " rect_visible=", (_tr.visible if _tr else "NA"))
	# 风摆链路：按中风按钮
	if _panel != null:
		for _c in _panel.get_children():
			if _c is Button and str((_c as Button).text).findn("中风") >= 0:
				(_c as Button).pressed.emit()
				break
	for _i in range(60):
		await get_tree().process_frame
	if _os != null:
		print("U3 windEnv=", _os.get("windEnv"), " zones=", (_os.get("windZones") as Array).size())
		var _one := false
		for _cell in (_os.get("cellTokens") as Dictionary).keys():
			for _token in (_os.get("cellTokens") as Dictionary)[_cell]:
				var _tok := _token as Control
				if _tok == null: continue
				var _sp := _tok.get_node_or_null("Sprite") as TextureRect
				if _sp != null and _sp.material != null:
					print("U3 tree sway_strength=", _sp.get_instance_shader_parameter("sway_strength"), " sway_px=", _sp.get_instance_shader_parameter("sway_px"))
					_one = true
					break
			if _one: break
		print("U3 tree sample found=", _one)
	print("U3 done")
	get_tree().quit(0)
