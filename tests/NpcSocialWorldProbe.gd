extends Node

## NPC 社交场景真世界探针（2026-11-15）：
##   1) 固定组 grp_ai_test3 真落成：泼皮 / 贤妻 / 商贩 三个 NPC 物件在锚点 + 局部坐标上；
##   2) 三个 NPC 单位真挂上 npc_rogue / npc_wife / npc_vendor 图；
##   3) 真近邻快照：泼皮的 ctx 能扫到其他 NPC 与可破坏物；
##   4) 真事件链路：taunt ×4 → 泼皮 angry → 商贩行为树切 soothe；
##       insult ×4 → 贤妻行为树切 hiding → hide 动作把她藏起来（token 不可见），
##       把状态时间顶到 31 秒 → 先探头并显形，再顶 4 秒 → 回 angry。
## 只改探针内存（单位字典 / 情绪值），不写存档，不改地图文件。
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NpcSocialWorldProbe.tscn

const GROUP_ID := "grp_ai_test3"
## 独立 AI 测试模板夹具（world.json 副本 + grp_ai_test3 + 精英测试组），不动正式世界模板。
const FIXTURE_MAP := "res://tests/fixtures/world_ai_probe.json"
const ANCHOR := Vector2i(132, 295)
## 与 world.json 组里的成员局部坐标一一对应（锚点 + local = 世界格）。
const EXPECT := {
	"5": Vector2i(137, 297),
	"4": Vector2i(139, 299),
	"6": Vector2i(145, 304),
}

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Kernel.Saves.SlotId = "npcSocialWorldProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
		get_tree().quit(1)
		return
	if AdventureMgr.Instance != null:
		AdventureMgr.Instance.SetPendingMapPath(FIXTURE_MAP)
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
	await get_tree().create_timer(0.8).timeout
	PinClock(10.0)
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	if _units.is_empty():
		await get_tree().create_timer(2.0).timeout
		_units = view.get("npc").get("NpcUnits")

	# ---- 1) 固定组物件：位置 = 锚点 + 局部坐标
	var _groupObjs: Array = []
	var _store = view.get("loader").get("ObjectStore")
	if _store != null:
		for _raw in _store.All():
			if _raw is Dictionary and str((_raw as Dictionary).get("group", "")) == GROUP_ID:
				_groupObjs.append(_raw)
	Check(_groupObjs.size() >= 5, "固定组 %s 落成（物件 %d 个，期望 5）" % [GROUP_ID, _groupObjs.size()])
	var _npcObjs := {}
	for _raw in _groupObjs:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "npc":
			continue
		_npcObjs[str(_obj.get("variant", ""))] = Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	for _npcId in EXPECT.keys():
		Check(_npcObjs.get(_npcId, Vector2i(-1, -1)) == EXPECT[_npcId],
			"%s 固定落点 %s（实测 %s）" % [str(_npcId), str(EXPECT[_npcId]),
				str(_npcObjs.get(_npcId, Vector2i(-1, -1)))])

	# ---- 2) 三个单位真挂上对应图
	var _found := {}
	for _rawKey in _units.keys():
		var _unit: Dictionary = _units[_rawKey]
		var _ai := str(_unit.get("ai", ""))
		# 2026-11-16 起全部 AI 已切行为树：挂的是 _bt 图。
		if _ai in ["泼皮Bt", "贤妻Bt", "商贩Bt"] and not _found.has(_ai):
			_found[_ai] = {"key": str(_rawKey), "unit": _unit}
	var _rogue: Dictionary = _found.get("泼皮Bt", {})
	var _wife: Dictionary = _found.get("贤妻Bt", {})
	var _vendor: Dictionary = _found.get("商贩Bt", {})
	Check(not _rogue.is_empty(), "泼皮单位存在并挂 泼皮Bt")
	Check(not _wife.is_empty(), "贤妻单位存在并挂 贤妻Bt")
	Check(not _vendor.is_empty(), "商贩单位存在并挂 商贩Bt")
	if _rogue.is_empty() or _wife.is_empty() or _vendor.is_empty():
		Finish()
		return
	# 把主角传送到测试组旁，让三名 NPC 进入活跃窗，近邻扫描与真实 AI 拍才会跑。
	var _heroSpot := FindHeroSpot(Vector2i(132, 295))
	Check(_heroSpot.x >= 0, "测试组旁有可站落脚格")
	if _heroSpot.x >= 0:
		view.get("InputView").call("TeleportHero", _heroSpot)
		await get_tree().process_frame
	var _rogueUnit: Dictionary = _rogue["unit"]
	var _wifeUnit: Dictionary = _wife["unit"]
	var _vendorUnit: Dictionary = _vendor["unit"]

	# ---- 3) 真近邻快照
	var _rogueCtx: Dictionary = view.get("npc").call("NpcCtx", _rogueUnit)
	Check(float(_rogueCtx.get("npcDist", 9999.0)) < 9999.0,
		"真近邻：泼皮扫到其他 NPC（npcDist=%.1f）" % float(_rogueCtx.get("npcDist", 9999.0)))
	Check(float(_rogueCtx.get("propDist", 9999.0)) < 9999.0,
		"真近邻：泼皮扫到可破坏物（propDist=%.1f）" % float(_rogueCtx.get("propDist", 9999.0)))
	# 四类范围快照：受控角色（身份键 = 角色名）与怪/精英都在同一份范围名单/快照里
	var _heroKey: String = str(view.get("npc").call("ControlledRoleScopeKey"))
	var _nearKeys: Array = (_rogueCtx.get("npcDists", {}) as Dictionary).keys()
	Check(not _heroKey.is_empty() and _nearKeys.has(_heroKey),
		"真近邻：范围快照含受控角色（身份键=%s，%s）" % [_heroKey, str(_nearKeys)])
	var _monRows: Array = view.get("npc").call("ScopeMonsterRows")
	var _monOk := false
	for _rawRow in _monRows:
		if _rawRow is Dictionary and not str((_rawRow as Dictionary).get("variant", "")).is_empty() \
				and not ((_rawRow as Dictionary).get("tags", []) as Array).is_empty():
			_monOk = true
			break
	Check(not _monRows.is_empty() and _monOk,
		"范围快照：怪物/精英行带身份键与类别（%d 行）" % _monRows.size())

	# ---- 4a) 商贩安抚：先把贤妻摘出世界拍，避免她成为最近的怒者；
	#       对泼皮发 taunt ×4 → angry，等世界拍让商贩切 soothe。
	var _activeWin = view.get("npc").get("npcActiveWindow")
	_activeWin.call("removeUnit", str(_wife["key"]))
	for _i in range(4):
		Kernel.Events.Dispatch(Topics.EMOTION_EVENT,
			{"event": "taunt", "npcId": str(_rogue["key"])})
	await get_tree().create_timer(0.4).timeout
	Check(EmotionOf(_rogueUnit, "angry") > 60.0,
		"泼皮 taunt ×4 → angry %.1f" % EmotionOf(_rogueUnit, "angry"))
	# 远档决策一秒一拍：给 4 秒轮询，别用固定短等待赌节拍。
	var _smoothState := await WaitState(_vendorUnit, "soothe", 4.0)
	Check(_smoothState,
		"商贩行为树：附近有怒者 → ai_state == soothe（实测 %s）" % str(_vendorUnit.get("aiState", "")))

	# ---- 4b) 贤妻躲藏：放回贤妻，摘掉商贩，insult ×4 → hiding → hide（token 不可见）。
	_activeWin.call("registerUnit", str(_wife["key"]), _wifeUnit)
	_activeWin.call("removeUnit", str(_vendor["key"]))
	for _i in range(4):
		Kernel.Events.Dispatch(Topics.EMOTION_EVENT,
			{"event": "insult", "npcId": str(_wife["key"])})
	_wifeUnit["aiAskAcc"] = 999.0
	# 从平静起跳要两拍（calm→angry→hiding）；远档 1 秒一拍，轮询 5 秒。
	var _hideState := await WaitState(_wifeUnit, "hiding", 5.0)
	Check(_hideState,
		"贤妻行为树：insult ×4（怒 %.1f）→ ai_state == hiding（实测 %s）"
			% [EmotionOf(_wifeUnit, "angry"), str(_wifeUnit.get("aiState", ""))])
	var _hidden := await WaitHidden(_wifeUnit, 10.0)
	Check(_hidden, "贤妻 hide：回到家 → hidden 标记")
	var _token := _wifeUnit.get("token") as Control
	var _layer := _wifeUnit.get("xrayLayer") as Control
	Check(_token != null and not _token.visible, "贤妻 hide：角色贴图不可见")
	Check(_layer == null or not _layer.visible, "贤妻 hide：黄环层不可见")
	# 把躲藏状态时间顶到 31 秒（过 30 秒阈值），强制本拍一问 → 先探头并显形。
	_wifeUnit["aiStateTime"] = 31.0
	_wifeUnit["aiAskAcc"] = 999.0
	await get_tree().create_timer(0.8).timeout
	Check(str(_wifeUnit.get("aiState", "")) == "peek",
		"贤妻行为树：躲 30 秒后先探头（实测 %s）" % str(_wifeUnit.get("aiState", "")))
	Check(not bool(_wifeUnit.get("hidden", false)) and (_token == null or _token.visible),
		"贤妻探头 → 显形")
	# 探头站 3 秒后回生气（原状态机口径，守卫式 BT 已完整复现）。
	_wifeUnit["aiStateTime"] = 4.0
	_wifeUnit["aiAskAcc"] = 999.0
	await get_tree().create_timer(0.8).timeout
	Check(str(_wifeUnit.get("aiState", "")) == "angry",
		"贤妻探头 3 秒后回 angry（实测 %s）" % str(_wifeUnit.get("aiState", "")))

	Finish()


func WaitHidden(unit: Dictionary, seconds: float) -> bool:
	var _waited := 0.0
	while _waited < seconds:
		if bool(unit.get("hidden", false)):
			return true
		await get_tree().create_timer(0.25).timeout
		_waited += 0.25
	return bool(unit.get("hidden", false))


func WaitState(unit: Dictionary, wanted: String, seconds: float) -> bool:
	var _waited := 0.0
	while _waited < seconds:
		if str(unit.get("aiState", "")) == wanted:
			return true
		await get_tree().create_timer(0.2).timeout
		_waited += 0.2
	return str(unit.get("aiState", "")) == wanted


func EmotionOf(unit: Dictionary, emotion: String) -> float:
	if not AIMgr.IsLive() or not AIMgr.Instance.has_method("EmotionValues"):
		return 0.0
	var _actor: Dictionary = view.get("npc").call("NpcActor", unit)
	var _reply: Variant = AIMgr.Instance.EmotionValues(_actor)
	var _values: Dictionary = _reply as Dictionary if _reply is Dictionary else {}
	return float(_values.get(emotion, 0.0))


func FindHeroSpot(anchor: Vector2i) -> Vector2i:
	var _loader = view.get("loader")
	var _grid: AStarGrid2D = _loader.get("grid")
	var _store = _loader.get("ObjectStore")
	for _radius in range(0, 10):
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := anchor + Vector2i(_dx, _dy)
				if _grid != null and _grid.is_point_solid(_cell):
					continue
				if _store != null and _store.Has(_cell):
					continue
				return _cell
	return Vector2i(-1, -1)


func PinClock(hour: float) -> void:
	# 探针不赌真实系统时间：固定到白天，避免晚上跑就切夜间状态。
	var _clock = view.get("loader").get("clock") if view != null else null
	if _clock == null:
		return
	if _clock.has_method("HourSeconds"):
		_clock.set("totalSeconds", hour * float(_clock.call("HourSeconds")))
	_clock.set("initialized", true)
	_clock.set("running", true)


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
