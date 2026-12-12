extends Node

## 只读诊断：地面/tiles、迷雾、台风触发、怪物插值、英雄 tag。

var view: Node = null

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	if not await Kernel.Boot():
		print("D2 boot FAIL")
		get_tree().quit(2)
		return
	# 英雄 tag
	var _tbl: Variant = DataMgr.Instance.Table("heroes")
	var _rows: Array = _tbl if _tbl is Array else []
	print("D2 heroes0 tag=", _rows[0].get("tag") if not _rows.is_empty() else "N/A", " name=", _rows[0].get("name") if not _rows.is_empty() else "N/A")
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")):
			break
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("D2 world FAIL")
		get_tree().quit(3)
		return
	await get_tree().create_timer(1.0).timeout
	var _loader = view.get("loader")
	var _map: Dictionary = _loader.get("Map") if _loader != null else {}
	var _tiles: Array = _map.get("tiles", [])
	print("D2 mapW=", _loader.get("MapW"), " mapH=", _loader.get("MapH"), " tiles_rows=", _tiles.size())
	var _ground = _loader.get("Ground")
	if _ground != null:
		var _mat := _ground.material as ShaderMaterial
		print("D2 ground type_map=", _mat.get_shader_parameter("type_map") != null,
			" map_size=", _mat.get_shader_parameter("map_size"),
			" rect_size=", _mat.get_shader_parameter("rect_size"))
	var _fog = view.get("FogLayer")
	if _fog != null:
		print("D2 fog explored cells=", (_fog.get("explored") as Dictionary).size())
	# 怪物插值：找一只行走中的
	var _monster = view.get("monster")
	if _monster != null:
		var _wd = _monster.get("monsterWorld")
		if _wd != null:
			var _sched = _monster.get("monsterScheduler")
			var _brains: Array = _sched.brains if _sched != null else []
			print("D2 brains=", _brains.size())
			var _moved := false
			for _b in _brains:
				var _br = _b
				if _br == null: continue
				if int(_br.get("stepTo").x) >= 0:
					var _tok: Control = _br.Token()
					if _tok != null:
						var _p1: Vector2 = _tok.position
						await get_tree().process_frame
						await get_tree().process_frame
						var _p2: Vector2 = _tok.position
						print("D2 brain step cell=", _br.get("cell"), " stepTo=", _br.get("stepTo"), " delta1_2=", (_p2-_p1).length())
						_moved = true
						break
			if not _moved:
				print("D2 no walking brain sampled")
	# 台风
	var _env = view.get("env")
	var _dl = _loader.get("DisasterLayer") if _loader != null else null
	if _env != null and _dl != null:
		var _before: int = (_dl.get("disasters") as Array).size()
		_env.DebugTriggerTyphoon()
		await get_tree().process_frame
		var _after: int = (_dl.get("disasters") as Array).size()
		print("D2 typhoon before=", _before, " after=", _after)
		var _tr = _dl.get("typhoonRect")
		print("D2 typhoonRect=", _tr, " visible=", (_tr.visible if _tr != null else "N/A"))
	print("D2 done")
	get_tree().quit(0)
