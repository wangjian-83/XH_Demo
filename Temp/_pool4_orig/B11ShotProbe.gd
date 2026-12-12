extends Node

## 临时诊断探针（B11）：真窗口起 world_view，把镜头挪到最近一栋「同格长树」的城内建筑，
## 截一张图给排查用。走 tests/ 场景 → 快照读写关闭。

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		var _v: Variant = view.get("loaded")
		if _v != null and bool(_v):
			break
		await get_tree().process_frame
	var _v2: Variant = view.get("loaded")
	if _v2 == null or not bool(_v2):
		print("PROBE load timeout")
		get_tree().quit(2)
		return
	var _loader = view.get("loader")
	var _stream = _loader.get("ObjectStream")
	var _store = _loader.get("ObjectStore")
	# 找一栋同格有树 token 的建筑（或任意城内建筑）
	var _target := Vector2i(-1, -1)
	var _treeTarget := Vector2i(-1, -1)
	for _raw in _store.All():
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "prop":
			continue
		var _variant := str(_o.get("variant", ""))
		if _variant != "inn" and _variant != "cottage" and _variant != "pavilion":
			continue
		var _anchor := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		if _target.x < 0:
			_target = _anchor
		var _hasTree := false
		for _rawT in _stream.CellTokens().get(_anchor, []):
			if _rawT != null and str(_rawT.get_meta("poolKey", "")).begins_with("tree:"):
				_hasTree = true
		if _hasTree:
			_treeTarget = _anchor
			break
	if _treeTarget.x < 0:
		_treeTarget = _target
	if _treeTarget.x < 0:
		print("PROBE no building")
		get_tree().quit(2)
		return
	var _tokens: Array = []
	for _rawT in _stream.CellTokens().get(_treeTarget, []):
		if _rawT != null and is_instance_valid(_rawT):
			_tokens.append(str(_rawT.get_meta("poolKey", "")))
	print("PROBE shot target=", _treeTarget, " tokens=", _tokens)
	var _sim = _loader.get("sim")
	_sim.ApplyCommand({"kind": "heroTeleport", "cell": [_treeTarget.x - 2, _treeTarget.y + 2]})
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _path := "res://Temp/_b11_shot.png"
	_image.save_png(_path)
	print("PROBE shot saved ", _path, " size=", _image.get_width(), "x", _image.get_height())
	get_tree().quit(0)
