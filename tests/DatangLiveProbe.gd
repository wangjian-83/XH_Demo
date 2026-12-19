extends Node

## 大唐双龙传真世界活体探针：装载真实世界，找到寇仲/宋玉致，把时钟拨到 22:00 入夜，
## 逐秒记录两人状态、距离、气泡台词，验证真世界里确实会走近制住并说完六句。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/DatangLiveProbe.tscn

const SAVE_SLOT := "datangLiveProbeSlot"
const SAVE_PATH := "user://saves/datangLiveProbeSlot.json"

var view: Node = null
var passCount := 0
var fail := 0
var kz: Dictionary = {}
var syz: Dictionary = {}
var spoken: Array = []


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _absPath := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(_absPath):
		DirAccess.remove_absolute(_absPath)
	Kernel.Saves.SlotId = SAVE_SLOT
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		FailNow("Kernel 启动失败")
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
		FailNow("世界装载超时")
		return
	FindPair()
	Check(not kz.is_empty() and not syz.is_empty(), "真实世界里找到了寇仲和宋玉致")
	if kz.is_empty() or syz.is_empty():
		Finish()
		return
	var _clock = view.get("loader").get("clock")
	if _clock == null:
		_clock = ClockMgr.Instance
	LogState("装载后")
	var _sim = view.get("loader").get("sim")
	var _hourSeconds := float(_sim.HourSeconds()) if _sim != null else 15.0
	# 若装载时是白天，先原地跑 3 秒让两人走进白天 idle 闲逛，复现玩家截图里的状态
	if bool(_clock.IsDay()):
		await get_tree().create_timer(3.0).timeout
		LogState("白天3秒后")
		Check(str(kz.get("aiState", "")) == "idle" and str(syz.get("aiState", "")) == "idle",
			"白天两人进入 idle 闲逛（寇仲=%s 宋玉致=%s）"
			% [str(kz.get("aiState", "")), str(syz.get("aiState", ""))])
	# 把时钟拨到 20:56，只等几秒自然跨过 21:00 入夜，验证 idle 状态线能切回夜行
	var _daySeconds := _hourSeconds * 24.0
	if _sim != null:
		_sim.ImportClockState({"totalSeconds": _daySeconds + 20.94 * _hourSeconds, "days": 1})
		if not bool(_sim.ClockRunning()):
			_sim.StartClock(-1.0)
	await get_tree().create_timer(2.0).timeout
	Check(not bool(_clock.IsDay()) and float(_clock.TimeHours()) >= 21.0,
		"时钟自然跨入夜里（%.2f 点）" % float(_clock.TimeHours()))
	# 每 0.25 秒观察一次，最多 60 秒，同时统计同一时刻最多几个气泡
	var _seenKey := {}
	var _lastKzState := ""
	var _lastSyzState := ""
	var _maxSpeech := 0
	for _step in range(240):
		await get_tree().create_timer(0.25).timeout
		SampleSpeech(_seenKey)
		var _count := (view.get("npc").get("worldMarkers").get("speech") as Dictionary).size()
		_maxSpeech = maxi(_maxSpeech, _count)
		var _kzState := str(kz.get("aiState", ""))
		var _syzState := str(syz.get("aiState", ""))
		if _step % 8 == 0 or _kzState != _lastKzState or _syzState != _lastSyzState:
			LogState("t+%.0fs" % (_step * 0.25))
		_lastKzState = _kzState
		_lastSyzState = _syzState
		if spoken.size() >= 6:
			break
	Check(_maxSpeech <= 1, "对话期间同一时刻最多一个气泡（最大 %d 个）" % _maxSpeech)
	# 再等 1.5 秒收尾，看是否回到夜行
	await get_tree().create_timer(1.5).timeout
	SampleSpeech(_seenKey)
	Check(spoken.size() == 6, "真世界入夜后说出六句对白（实际 %d 句）" % spoken.size())
	if spoken.size() == 6:
		var _want := ["寇仲:", "宋玉致:", "寇仲:", "宋玉致:", "寇仲:", "宋玉致:"]
		var _ok := true
		for _i in range(6):
			if not str(spoken[_i]).begins_with(str(_want[_i])):
				_ok = false
		Check(_ok, "六句按寇仲/宋玉致交替：%s" % str(spoken))
	# 不手动改冷却，等 60 秒冷却自然到期，验证整段会自动再演一轮
	var _actor: Dictionary = view.get("npc").call("NpcActor", kz)
	var _board: Dictionary = AIMgr.Instance.Blackboard(_actor)
	Check(_board.has("cd.meetSongYuzhi"), "真世界首轮会面写入冷却时间戳")
	var _cdAt := float(_board.get("cd.meetSongYuzhi", 0.0))
	# 先等上一轮气泡全部消失，避免把残留台词当成第二轮
	var _markers = view.get("npc").get("worldMarkers")
	for _wait in range(20):
		await get_tree().create_timer(1.0).timeout
		if (_markers.get("speech") as Dictionary).is_empty():
			break
	Check((_markers.get("speech") as Dictionary).is_empty(), "首轮气泡已全部收掉")
	spoken.clear()
	_seenKey.clear()
	var _firstAt := -1
	var _sinceCd := -1.0
	var _maxSpeech2 := 0
	for _step in range(360):
		await get_tree().create_timer(0.25).timeout
		SampleSpeech(_seenKey)
		_maxSpeech2 = maxi(_maxSpeech2,
			(view.get("npc").get("worldMarkers").get("speech") as Dictionary).size())
		if spoken.size() > 0 and _firstAt < 0:
			_firstAt = _step / 4
			_sinceCd = float(Time.get_ticks_msec()) / 1000.0 - _cdAt
		if spoken.size() >= 6:
			break
	Check(spoken.size() == 6, "真世界冷却到期后自然重演六句（实际 %d 句）" % spoken.size())
	Check(_sinceCd >= 55.0 and _sinceCd <= 90.0,
		"第二轮在 60 秒冷却到期后才开始（冷却后 %.1f 秒）" % _sinceCd)
	Check(_maxSpeech2 <= 1, "重演期间同一时刻最多一个气泡（最大 %d 个）" % _maxSpeech2)
	LogState("重演结束")
	Finish()


func FindPair() -> void:
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	for _rawKey in _units.keys():
		var _unit: Dictionary = _units[_rawKey]
		var _obj: Dictionary = _unit.get("obj", {})
		var _variant := str(_obj.get("variant", ""))
		if _variant == "npcKouZhong":
			kz = _unit
		elif _variant == "npcSongYuzhi":
			syz = _unit


func SampleSpeech(seen: Dictionary) -> void:
	var _markers = view.get("npc").get("worldMarkers")
	if _markers == null:
		return
	var _table: Dictionary = _markers.get("speech")
	for _rawId in _table.keys():
		var _entry: Dictionary = _table[_rawId]
		var _node := _entry.get("node") as Control
		if _node == null or not is_instance_valid(_node):
			continue
		var _label := _node.get_node_or_null("SpeechText") as Label
		if _label == null:
			continue
		var _text := _label.text
		var _stamp := "%s|%s" % [str(_rawId), _text]
		if seen.has(_stamp):
			continue
		seen[_stamp] = true
		var _who := "?"
		if str(_rawId) == str(kz.get("obj", {}).get("id", "")):
			_who = "寇仲"
		elif str(_rawId) == str(syz.get("obj", {}).get("id", "")):
			_who = "宋玉致"
		spoken.append("%s:%s" % [_who, _text.left(12)])


func LogState(tag: String) -> void:
	var _clock = view.get("loader").get("clock")
	var _hour := float(_clock.TimeHours()) if _clock != null else -1.0
	var _isDay := bool(_clock.IsDay()) if _clock != null else true
	var _kc: Vector2i = kz.get("cell", Vector2i(-1, -1))
	var _sc: Vector2i = syz.get("cell", Vector2i(-1, -1))
	var _dist := Vector2(_kc - _sc).length() if _kc.x >= 0 and _sc.x >= 0 else -1.0
	var _markers = view.get("npc").get("worldMarkers")
	var _speechCount := 0
	if _markers != null:
		_speechCount = (_markers.get("speech") as Dictionary).size()
	print("DATANG_LIVE [%s] hour=%.2f isDay=%s dist=%.2f speech=%d" % [
		tag, _hour, str(_isDay), _dist, _speechCount])
	print("DATANG_LIVE   寇仲 state=%s/%s st=%.1f cell=%s action=%s hold=%s soc=%.1f" % [
		str(kz.get("aiState", "")), str(kz.get("aiKind", "")), float(kz.get("aiStateTime", 0.0)),
		str(_kc), str(kz.get("aiAction", {})), str(kz.get("holdByPlayer", false)),
		float(kz.get("socialUntil", 0.0))])
	print("DATANG_LIVE   宋玉致 state=%s/%s st=%.1f cell=%s action=%s hold=%s soc=%.1f" % [
		str(syz.get("aiState", "")), str(syz.get("aiKind", "")), float(syz.get("aiStateTime", 0.0)),
		str(_sc), str(syz.get("aiAction", {})), str(syz.get("holdByPlayer", false)),
		float(syz.get("socialUntil", 0.0))])


func FailNow(text: String) -> void:
	Check(false, text)
	Finish()


func Finish() -> void:
	print("PROBE datang_live done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
