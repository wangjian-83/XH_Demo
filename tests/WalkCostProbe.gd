extends Node

const WORLD_LOGIC_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

## 临时性能测量（2026-11-15）：把 WorldView._process 的「走路」大段拆开计时。
## 只读测量：加载真世界后把视图 _process 关掉，手动重复调用各子函数，不改数据/存档。
## 用法：godot --headless --path . res://tests/WalkCostProbe.tscn

var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	# 站到社交测试组，让 6 个 NPC 与附近怪都处于活跃窗。
	view.get("inputView").call("TeleportHero", Vector2i(132, 295))
	await get_tree().create_timer(1.5).timeout
	view.set_process(false)
	var _units: Dictionary = view.get("_npc").get("npcUnits")
	var _monsters: Dictionary = view.get("_monster").get("monsterBrains")
	print("== scene: npcs=%d monster_brains=%d objects=%d"
		% [_units.size(), _monsters.size(), view.get("loader").get("objectStore").count()])

	Bench("tickNpcUnits", func() -> void: view.get("_npc").call("TickNpcUnits", 0.016), 60)
	Bench("tickMonsterAi", func() -> void: view.get("_monster").call("TickMonsterAI", 0.016), 60)
	Bench("tickMemberAi", func() -> void: view.get("_team").call("TickMemberAI", 0.016), 60)
	Bench("updateHeroWalk", func() -> void: view.get("heroView").call("UpdateHeroWalk", 0.016), 60)
	Bench("tickWorldMarkers", func() -> void: view.get("_npc").call("TickWorldMarkers", 0.016), 60)
	Bench("syncHeroXray", func() -> void: view.get("heroView").call("SyncHeroXray"), 60)
	var _interaction = view.get("loader").get("interaction")
	if _interaction != null:
		Bench("interaction.poll", func() -> void: _interaction.PollInteractions(), 60)

	# 逐 NPC：ctx 扫描 / 遮挡 / 到主角的寻路（A*）
	for _rawKey in _units.keys():
		var _unit: Dictionary = _units[_rawKey]
		var _label := "%s(%s)" % [str(_rawKey), str(_unit.get("ai", ""))]
		Bench("  ctx " + _label, func() -> void: view.get("_npc").call("NpcCtx", _unit), 30)
		Bench("  occlusion " + _label, func() -> void: view.get("_npc").call("UpdateNpcOcclusion", _unit), 30)
		var _from: Vector2i = _unit.get("cell", Vector2i(-1, -1))
		var _to: Vector2i = view.get("heroView").get("_heroCell")
		if _from.x >= 0 and _to.x >= 0:
			Bench("  path " + _label + "→hero", func() -> void: view.call("FindPath", _from, _to), 5)
	# 怪：逐只到主角寻路（monster_brain 追人时同一入口）
	var _store = view.get("loader").get("objectStore")
	var _slowCell := Vector2i(-1, -1)
	var _monsterKeys: Array = _monsters.keys()
	for _key in _monsterKeys:
		var _keyS := str(_key)
		var _obj: Dictionary = {}
		for _raw in _store.All():
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _keyS:
				_obj = _raw
				break
		if _obj.is_empty():
			continue
		var _from := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _to: Vector2i = view.get("heroView").get("_heroCell")
		if _from.x >= 0:
			Bench("  path monster %s→hero" % _keyS, func() -> void: view.call("FindPath", _from, _to), 3)
	if _monsterKeys.size() > 0:
		# 找最慢的那只做预算测试
		var _worstMs := 0.0
		for _key in _monsterKeys:
			var _keyS := str(_key)
			var _obj: Dictionary = {}
			for _raw in _store.All():
				if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _keyS:
					_obj = _raw
					break
			if _obj.is_empty():
				continue
			var _from := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			var _to: Vector2i = view.get("heroView").get("_heroCell")
			if _from.x < 0:
				continue
			var _t0 := Time.get_ticks_usec()
			view.call("FindPath", _from, _to)
			var _ms := float(Time.get_ticks_usec() - _t0) / 1000.0
			if _ms > _worstMs:
				_worstMs = _ms
				_slowCell = _from
		print("== worst monster path %.2fms from %s" % [_worstMs, str(_slowCell)])
		if _slowCell.x >= 0:
			var _to: Vector2i = view.get("heroView").get("_heroCell")
			var _monsterWorldFacade = view.get("_monster").get("monsterWorld")
			if _monsterWorldFacade != null:
				Bench("  monster facade path (settings budget)",
					func() -> void: _monsterWorldFacade.path.call(_slowCell, _to), 3)
			Bench("  view _find_path_budgeted(400)",
				func() -> void: view.get("loader").call("FindPathBudgeted", _slowCell, _to, 400), 3)
			for _budget in [-1, 2000, 1200, 600, 300]:
				var _grid = view.get("loader").get("_grid")
				var _gates: Array = view.get("loader").get("gatePairs")
				var _mp: Dictionary = view.get("loader").get("map")
				var _mw := int(view.get("loader").get("_mapW"))
				var _mh := int(view.get("loader").get("_mapH"))
				var _label := "  budgeted path budget=%s" % str(_budget)
				Bench(_label, func() -> void:
					WORLD_LOGIC_SCRIPT.FindPath(_slowCell, _to, _grid, _gates, _mp, _mw, _mh,
						Vector2(176.0, 88.0), _budget), 5)
	Finish()


func Bench(label: String, fn: Callable, times: int) -> void:
	# 先热一次，避免首次缓存/分页混进均值。
	Measure(fn, 1)
	var _result := Measure(fn, times)
	print("BENCH %-42s avg=%7.2fms max=%7.2fms (%d)" % [label, _result[0], _result[1], times])


func Measure(fn: Callable, times: int) -> Array:
	var _total := 0
	var _worst := 0
	for _i in range(times):
		var _t0 := Time.get_ticks_usec()
		fn.call()
		var _elapsed := Time.get_ticks_usec() - _t0
		_total += _elapsed
		_worst = maxi(_worst, _elapsed)
	return [float(_total) / 1000.0 / float(maxi(times, 1)), float(_worst) / 1000.0]


func Finish() -> void:
	get_tree().quit(0)
