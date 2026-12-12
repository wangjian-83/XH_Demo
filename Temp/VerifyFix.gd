extends Node

## 复核：地面 map_size、台风连续帧、怪物插值、立绘回退。

var view: Node = null

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	if not await Kernel.Boot():
		print("V2 boot FAIL")
		get_tree().quit(2)
		return
	# 立绘回退
	var _tbl: Variant = DataMgr.Instance.Table("heroes")
	var _rows: Array = _tbl if _tbl is Array else []
	if not _rows.is_empty():
		var _h: Dictionary = _rows[0]
		var _tag := str(_h.get("tag","")).strip_edges()
		var _key := _tag if not _tag.is_empty() else str(_h.get("name","")).strip_edges()
		var _p := {}
		for _cand in [_tag, str(_h.get("name",""))]:
			_p = load("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd").ForHero(str(_cand))
			if not _p.is_empty(): break
		print("V2 portrait tag=", _tag, " key=", _key, " found=", not _p.is_empty())
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("V2 world FAIL"); get_tree().quit(3); return
	await get_tree().create_timer(1.0).timeout
	var _loader = view.get("loader")
	var _ground = _loader.get("Ground")
	var _mat := _ground.material as ShaderMaterial
	print("V2 ground map_size=", _mat.get_shader_parameter("map_size"), " rect_size=", _mat.get_shader_parameter("rect_size"))
	# 台风：触发后跑 90 帧
	var _env = view.get("env")
	var _dl = _loader.get("DisasterLayer")
	var _before: int = (_dl.get("disasters") as Array).size()
	_env.DebugTriggerTyphoon()
	for _i in range(90):
		await get_tree().process_frame
	var _after: int = (_dl.get("disasters") as Array).size()
	var _tr = _dl.get("typhoonRect")
	var _fade: float = _dl.get("typhoonFade")
	var _strength: Variant = (_tr.material as ShaderMaterial).get_shader_parameter("strength") if _tr != null else null
	var _items: int = 0
	if _after > 0:
		_items = ((_dl.get("disasters") as Array)[0].get("items") as Array).size()
	print("V2 typhoon before=", _before, " after=", _after, " fade=", _fade, " visible=", (_tr.visible if _tr else "NA"), " strength=", _strength, " items=", _items)
	# 怪物插值：跑 2 秒，抓每帧最大位移
	var _maxStep := 0.0
	var _sampleCount := 0
	var _monster = view.get("monster")
	var _sched = _monster.get("monsterScheduler") if _monster != null else null
	for _i in range(120):
		await get_tree().process_frame
		if _sched == null: continue
		for _b in _sched.brains:
			if _b == null: continue
			if int(_b.get("stepTo").x) < 0: continue
			var _tok: Control = _b.Token()
			if _tok == null: continue
			var _p0: Vector2 = _tok.position
			await get_tree().process_frame
			var _p1: Vector2 = _tok.position
			var _d := (_p1 - _p0).length()
			_maxStep = maxf(_maxStep, _d)
			_sampleCount += 1
			break
	print("V2 monster max_per_frame_move=", _maxStep, " samples=", _sampleCount)
	print("V2 done")
	get_tree().quit(0)
