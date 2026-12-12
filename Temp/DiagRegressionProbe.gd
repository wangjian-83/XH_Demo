extends Node

## 回归诊断：英雄 tag/立绘、场景格、世界物件流、怪物移动、台风落灾。

const PORTRAIT_DEFINE := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")
const WORLD_EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("DIAG boot FAIL")
		get_tree().quit(2)
		return
	# --- A. 英雄表字段与立绘映射
	var _tables: Variant = DataMgr.Instance.Table("heroes")
	var _rows: Array = _tables if _tables is Array else []
	print("DIAG heroes rows=", _rows.size())
	var _withTag := 0
	for _r in _rows:
		var _h: Dictionary = _r
		var _tag := str(_h.get("tag", ""))
		if not _tag.is_empty():
			_withTag += 1
	print("DIAG heroes_with_tag=", _withTag)
	if not _rows.is_empty():
		var _h0: Dictionary = _rows[0]
		print("DIAG hero0 name=", _h0.get("name"), " tag=", _h0.get("tag"), " sprite=", _h0.get("sprite"), " portrait_size=", PORTRAIT_DEFINE.ForHero(str(_h0.get("tag", ""))).size())
	# --- B. 场景表
	var _scenes: Variant = DataMgr.Instance.Table("scenes")
	print("DIAG scenes rows=", (_scenes as Array).size() if _scenes is Array else type_string(typeof(_scenes)))
	# --- C. 世界事件配置（台风池）
	var _cfg: Dictionary = WORLD_EVENT_RUNTIME.LoadConfig()
	var _dis: Dictionary = _cfg.get("disaster", {})
	var _rp: Dictionary = _cfg.get("randomParams", {})
	print("DIAG worldEvents config_keys=", _cfg.keys().size(), " disaster_pool=", _dis.get("pool"), " random_disasterPool=", _rp.get("disasterPool"))
	# --- D. 起世界看物件流与怪物
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		var _loadedValue: Variant = view.get("loaded")
		if _loadedValue is bool and bool(_loadedValue):
			break
		await get_tree().process_frame
	var _loaded: Variant = view.get("loaded")
	if not (_loaded is bool and bool(_loaded)):
		print("DIAG world load FAIL")
		get_tree().quit(3)
		return
	await get_tree().create_timer(1.0).timeout
	# 物件流 token
	var _loader = view.get("loader")
	if _loader != null:
		var _stream = _loader.get("ObjectStream")
		if _stream != null:
			var _tokens: Dictionary = _stream.CellTokens()
			var _cells_with := 0
			for _k in _tokens.keys():
				var _arr: Array = _tokens[_k]
				if _arr.size() > 0:
					_cells_with += 1
			print("DIAG objectstream cells=", _tokens.size(), " nonempty=", _cells_with)
			var _specs: Dictionary = _stream.Specs()
			print("DIAG specs cells=", _specs.size())
	# 怪物调度
	var _monster = view.get("monster")
	if _monster != null:
		var _sched: Variant = _monster.get("monsterScheduler")
		print("DIAG monster scheduler=", _sched != null, " alive=", (_sched.Size() if _sched != null else -1))
	# --- E. 台风落灾：直接走视图壳（测试按钮同一条路径）
	var _disLayer = _loader.get("DisasterLayer") if _loader != null else null
	if _disLayer == null:
		print("DIAG DisasterLayer null on loader; try view")
	var _env = view.get("env")
	if _env != null and _env.has_method("DebugTriggerTyphoon"):
		var _before: int = 0
		var _ev = _loader.get("worldEvents")
		if _ev != null:
			_before = (_ev.disasters as Array).size() if "disasters" in _ev else -1
		_env.DebugTriggerTyphoon()
		await get_tree().process_frame
		await get_tree().process_frame
		var _after: int = -1
		if _ev != null and "disasters" in _ev:
			_after = (_ev.disasters as Array).size()
		print("DIAG typhoon before=", _before, " after=", _after)
		var _dl = view.get("env")
	print("DIAG done")
	get_tree().quit(0)
