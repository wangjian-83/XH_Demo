extends Node

## 首次生成（无快照）后建筑是否挂出 token：复现“新图进世界看不到建筑”。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _packed := load(WORLD_SCENE) as PackedScene
	view = _packed.instantiate() as Control
	_host.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 40000:
			print("FPROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(1.0).timeout
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _stream = view.get("loader").get("objectStream")
	var _store = view.get("loader").get("objectStore")
	var _fog = view.get("_fogLayer")
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	print("FPROBE hero=%s map=%dx%d" % [str(_hero), int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH"))])
	print("FPROBE stream_rect=%s" % str(_stream.get("streamRect")))
	var _objectSpecs: Dictionary = _stream.get("objectSpecs")
	var _cellTokens: Dictionary = _stream.get("cellTokens")
	var _near := 0
	var _hidden := 0
	var _noSpec := 0
	var _noToken := 0
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop" and str(_obj.get("type", "")) != "town":
			continue
		var _cell := Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0)))
		if absi(_cell.x - _hero.x) > 22 or absi(_cell.y - _hero.y) > 22:
			continue
		_near += 1
		var _hasSpec := _objectSpecs.has(_cell)
		var _tokens: Array = _cellTokens.get(_cell, [])
		var _explored := _fog != null and bool(_fog.call("IsExplored", _cell))
		var _vis := -1
		for _rawToken in _tokens:
			var _token := _rawToken as Control
			if _token != null and is_instance_valid(_token):
				_vis = 1 if _token.visible else 0
				break
		if not _hasSpec:
			_noSpec += 1
		if _tokens.is_empty():
			_noToken += 1
		if _vis == 0:
			_hidden += 1
		print("FPROBE obj=%s:%s@%s explored=%s spec=%s tokens=%d visible=%s blocked=%s stream=%s"
			% [str(_obj.get("type", "")), str(_obj.get("variant", _obj.get("owner", ""))), str(_cell),
				str(_explored), str(_hasSpec), _tokens.size(), str(_vis),
				str(_grid.is_point_solid(_cell)), str((_stream.get("streamCells") as Dictionary).has(_cell))])
	print("FPROBE near=%d no_spec=%d no_token=%d hidden=%d" % [_near, _noSpec, _noToken, _hidden])
	get_tree().quit(0)
