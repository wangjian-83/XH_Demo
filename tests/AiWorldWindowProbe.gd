extends Node

## 世界级 AI 性能探针（真地图，2026-11-14 定案第 6 项 active window 段）：
##   1) 活跃窗（英雄块 ±1，96×96 格）里实际挂上的怪执行器数量；
##   2) 逐个 brain.tick 一帧的真实耗时（决策 + 寻路 + 挪格全链）；
##   3) 真入口 _tick_monster_ai 一帧耗时（含同步节拍守卫）。
## 阈值只拦数量级退化（与决策探针同口径：每怪单拍 < 2ms），不拿机器性能当断言。
## 1024 图实测 / 真机帧率仍待真机，见总表。
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/AiWorldWindowProbe.tscn

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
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
	await get_tree().create_timer(1.0).timeout
	# 活跃窗同步节拍 0.5s：等第一次同步把执行器建起来；怪是进图现摇的，空窗多等一轮。
	var _brains: Dictionary = view.get("_monster").get("monsterBrains")
	var _waited := 0.0
	while _brains.is_empty() and _waited < 6.0:
		await get_tree().create_timer(0.5).timeout
		_waited += 0.5
		_brains = view.get("_monster").get("monsterBrains")
	Check(not _brains.is_empty(), "活跃窗有怪执行器（%d 只，等了 %.1fs）" % [_brains.size(), _waited])
	if _brains.is_empty():
		Finish()
		return
	# LOD 档位普查（2026-11-14 分级定案）：真世界逐执行器按当前镜头报档位（0=近 1=远）。
	# 只打印不拦：was_near=false 是"从外看"的原始档位，分布随镜头/地图而变，没有固定数。
	var _tierNear := 0
	var _tierFar := 0
	for _rawId in _brains.keys():
		var _probeBrain = _brains[_rawId]
		if _probeBrain == null:
			continue
		if int(view.call("AIViewTier", _probeBrain.call("Cell"), false)) == 0:
			_tierNear += 1
		else:
			_tierFar += 1
	print("PROBE LOD census: near=%d far=%d (window=%d)" % [_tierNear, _tierFar, _brains.size()])
	# 真档位断言（2026-11-15 补消费端）：_ai_view_tier 真实现首次被断言（单元探针只是镜像语义）。
	# 英雄格永远锁在镜头中心 → 必在视口矩形内 = 近档 0；普查分区自洽：near+far 必须等于
	# 活跃窗执行器总数（有空执行器说明普查没把每个 brain 归档，红）。
	var _heroCell: Vector2i = view.get("heroView").get("_heroCell")
	var _heroTier := int(view.call("AIViewTier", _heroCell, false))
	Check(_heroTier == 0, "英雄所在格真档位 == 0（实测 %d）" % _heroTier)
	Check(_tierNear + _tierFar == _brains.size(),
		"LOD 普查分区自洽：near+far == window 总数（%d + %d = %d）" % [_tierNear, _tierFar, _brains.size()])
	# 逐 brain 真跑一帧，测 60 拍：决策 + 寻路 + 挪格全链。
	# 遭遇战可能已在探针环境触发（怪顶上来开战）：战斗态下世界怪 AI 让位会空转，
	# 数字虚低。每拍前放行战斗旗（仅探针内存旗子，不落盘不碰真实战斗流程）。
	var _perBrainUs := {}
	var _maxBrainUs := 0
	for _i in range(60):
		if bool(view.get("battle").get("battleActive")):
			view.get("battle").set("battleActive", false)
		var _tickStart := Time.get_ticks_usec()
		for _rawId in _brains.keys():
			var _brain = _brains[_rawId]
			if _brain == null:
				continue
			var _brainStart := Time.get_ticks_usec()
			_brain.call("Tick", 1.0 / 60.0)
			var _brainUs := int(Time.get_ticks_usec() - _brainStart)
			_perBrainUs[_rawId] = int(_perBrainUs.get(_rawId, 0)) + _brainUs
			_maxBrainUs = maxi(_maxBrainUs, _brainUs)
		var _tickUs := int(Time.get_ticks_usec() - _tickStart)
		if _i == 0:
			print("PROBE WINDOW tick#1 total=%dus" % _tickUs)
	var _windowCount := _brains.size()
	var _totalUs := 0
	for _rawId in _perBrainUs.keys():
		_totalUs += int(_perBrainUs[_rawId])
	var _avgBrainUs := float(_totalUs) / float(maxi(_windowCount, 1) * 60)
	print("PROBE WINDOW monsters=%d avg_brain=%.1fus max_brain=%dus (60 ticks)"
		% [_windowCount, _avgBrainUs, _maxBrainUs])
	Check(_avgBrainUs < 2000.0, "每怪单拍全链 < 2ms（%.1fus）" % _avgBrainUs)
	# 真入口一帧：守卫（弹窗/战斗）在 headless 探针里可能直接早退——先放行战斗旗再测；
	# 弹窗守卫若仍早退则数字无口径，只打印不断言。
	var _modalBlocking: bool = bool(UIMgr.Instance.IsModalBlocking()) if UIMgr.IsLive() else false
	if bool(view.get("battle").get("battleActive")):
		view.get("battle").set("battleActive", false)
	var _entryStart := Time.get_ticks_usec()
	view.get("_monster").call("TickMonsterAI", 1.0 / 60.0)
	var _entryUs := int(Time.get_ticks_usec() - _entryStart)
	if _modalBlocking:
		print("PROBE WINDOW _tick_monster_ai=%dus (弹窗守卫早退，数字无口径)" % _entryUs)
	else:
		print("PROBE WINDOW _tick_monster_ai=%dus (真推一帧)" % _entryUs)
		Check(_entryUs < 10000, "真入口单帧 < 10ms（%dus）" % _entryUs)
	Finish()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
