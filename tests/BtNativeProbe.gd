extends SceneTree

## 六张图 BT 原生结构·行为探针（2026-11-16）
##   1) 结构：根必须是选择器，没有黑板阶段变量，没有 set/add 阶段写入；
##   2) 行为：按 §16.4 的优先级，用直接喂 ctx 的方式验证每张图的守卫顺序与产出；
##   3) 对话：事件 ID 能命中各自的回应支线（say 动作只带 ID）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/BtNativeProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const AI_DIR := "res://Assets/Config/ai"
const GRAPHS := ["monsterGuardBt", "birdFlightBt", "bossControlBt",
	"贤妻Bt", "泼皮Bt", "商贩Bt", "小翠Bt", "城镇日常Bt", "寇仲Bt", "宋玉致Bt"]
const SUBS := ["泼皮选目标Bt", "贤妻平静Bt", "贤妻生气Bt", "monsterCombatBt"]

var passCount := 0
var fail := 0
var firstFail := ""
var service = null
var assets = null
var skillTable = null


class SkillTable extends RefCounted:
	var rows: Dictionary = {}

	func Skill(skillId: String) -> Dictionary:
		return (rows.get(str(skillId).strip_edges(), {}) as Dictionary).duplicate(true)


class FakeAssets extends RefCounted:
	var trees: Dictionary = {}

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _id := path.get_file().get_basename()
		if trees.has(_id):
			return (trees[_id] as Dictionary).duplicate(true)
		return fallback


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


func _initialize() -> void:
	Run()


func Run() -> void:
	service = AISERVICE_SCRIPT.new()
	assets = FakeAssets.new()
	var _module := FakeModule.new()
	_module.assetsRef = assets
	Check(bool(service.Setup(_module)), "service.setup 成功")
	skillTable = BuildSkillTable()
	for _id in GRAPHS + SUBS:
		var _path := "%s/%s.json" % [AI_DIR, str(_id)]
		if not FileAccess.file_exists(_path):
			Check(false, "图文件存在：" + _path)
			continue
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _raw is Dictionary:
			assets.trees[str(_id)] = _raw
		else:
			Check(false, "图文件可解析：" + _path)

	# ---- 结构断言：八张树（六张 + 小翠 + 日常）全部是纯守卫骨架 ----
	for _id in GRAPHS:
		if not assets.trees.has(str(_id)):
			continue
		var _graph: Dictionary = assets.trees[str(_id)]
		var _root: Dictionary = _graph.get("tree", {}).get("root", {})
		Check(str(_root.get("type", "")) == "selector", "%s 根是选择器" % _id)
		var _vars: Array = _graph.get("blackboard", {}).get("vars", [])
		Check(_vars.is_empty(), "%s 没有黑板阶段变量" % _id)
		var _writes: Array = []
		CollectWrites(_root, _writes)
		Check(_writes.is_empty(), "%s 没有 set/add 阶段写入（发现：%s）"
			% [_id, " / ".join(_writes) if not _writes.is_empty() else "无"])
		Check(not JSON.stringify(_graph).contains("advanceThenBody")
			and not JSON.stringify(_graph).contains("fallbackUnknownMode"),
			"%s 没有 advance_then_body / fallback_unknown_mode 旧骨架" % _id)

	# ---- 行为断言 ----
	CheckMonster()
	CheckBird()
	CheckBoss()
	CheckVendor()
	CheckRogue()
	CheckWife()
	CheckKouZhong()
	CheckSongYuzhi()
	CheckDialogue()

	Finish()


func CheckMonster() -> void:
	var _id := "monsterGuardBt"
	Expect(_id, {"selfState": "guard"}, "guard", "wait", "刚进图/待机：站住")
	Expect(_id, {"selfState": "chase", "actorDist": 1.0}, "engage", "engage",
		"追踪中主角贴脸：交战")
	Expect(_id, {"selfState": "guard", "actorDist": 5.0}, "chase", "chase",
		"待机中主角 6 格内：追踪")
	Expect(_id, {"selfState": "chase", "chaseDist": 30.0, "homeDist": 3.0},
		"return", "home", "追踪中目标离追逐起点超过 14 格：回家")
	Expect(_id, {"selfState": "return", "homeDist": 0.5}, "patrol", "wander",
		"回家到家门口：闲逛")


func CheckBird() -> void:
	var _id := "birdFlightBt"
	Expect(_id, {"enemyDist": 5.0}, "flee", "flee", "敌人靠近：惊飞")
	Expect(_id, {"inRain": true}, "rainEscape", "flee", "下雨：避雨飞离")
	Expect(_id, {"selfState": "rainEscape", "perchNear": 2.0}, "land", "land",
		"避雨中出雨且附近有落点：降落")
	Expect(_id, {"selfState": "land", "mode": "perched"}, "perch", "perch",
		"降落到位：栖息")
	Expect(_id, {"selfState": "perch", "mode": "airborne"}, "takeoff", "takeoff",
		"栖息中离枝：起飞")
	Expect(_id, {"selfState": "takeoff", "stateTime": 3.0}, "cruise", "path",
		"起飞满 2 秒：巡飞")
	Expect(_id, {"mode": "airborne", "perchNear": 0.0}, "cruise", "path",
		"巡航中（附近没有落点）：巡飞")


func CheckBoss() -> void:
	var _id := "bossControlBt"
	# 棋战图动作字典是 {skillId,targetUid}（没有 action 字段），状态名才是阶段口径。
	var _probe := Choose(_id, {"round": 1})
	Check(str(_probe.get("state", "")) == "probe"
		and not str((_probe.get("action", {}) as Dictionary).get("skillId", "")).is_empty(),
		"第 1 回合：试探（state=%s skill=%s）" % [str(_probe.get("state", "")),
			str((_probe.get("action", {}) as Dictionary).get("skillId", ""))])
	var _control := Choose(_id, {"round": 3})
	var _controlAction: Dictionary = _control.get("action", {})
	Check(str(_control.get("state", "")) == "control"
		and int(_controlAction.get("skillId", 0)) == 9,
		"第 3 回合：控场且先试 9 号技能（state=%s skill=%s）"
		% [str(_control.get("state", "")), str(_controlAction.get("skillId", ""))])
	var _finish := Choose(_id, {"round": 8})
	Check(str(_finish.get("state", "")) == "finish"
		and not str((_finish.get("action", {}) as Dictionary).get("skillId", "")).is_empty(),
		"第 8 回合：收尾（state=%s skill=%s）" % [str(_finish.get("state", "")),
			str((_finish.get("action", {}) as Dictionary).get("skillId", ""))])


func CheckVendor() -> void:
	var _id := "商贩Bt"
	Expect(_id, {"selfState": "idle", "isDay": true, "npcAngryDist": 5.0},
		"soothe", "soothe", "守摊中附近有人发怒：安抚")
	Expect(_id, {"selfState": "soothe", "stateTime": 7.0}, "idle", "wander",
		"安抚满 6 秒：回守摊")
	Expect(_id, {"selfState": "idle", "isDay": true, "npcAngryDist": 999999.0},
		"idle", "wander", "守摊中没人发怒：守摊")
	Expect(_id, {"selfState": "idle", "isDay": false}, "night", "home", "守摊中天黑：回家")


func CheckRogue() -> void:
	var _id := "泼皮Bt"
	Expect(_id, {"selfState": "idle", "isDay": false}, "night", "home",
		"闲逛中天黑：回家")
	Expect(_id, {"selfState": "idle", "isDay": true, "npcDist": 5.0},
		"provoke", "provoke", "闲逛中街上有 NPC：挑衅")
	Expect(_id, {"selfState": "idle", "isDay": true, "npcDist": 999999.0,
		"propDist": 2.0}, "vandalize", "vandalize", "闲逛中附近有可破坏物：搞破坏")
	Expect(_id, {"selfState": "provoke", "stateTime": 9.0}, "idle", "wander",
		"挑衅满 8 秒：回闲逛")
	Expect(_id, {"selfState": "idle", "isDay": true, "npcDist": 999999.0,
		"propDist": 999999.0}, "idle", "wander", "都没有：闲逛")


func CheckWife() -> void:
	var _id := "贤妻Bt"
	Expect(_id, {"selfState": "calm", "emotion.angry": 0.0}, "calm", "wander",
		"平静：门口小逛")
	Expect(_id, {"selfState": "calm", "emotion.angry": 70.0}, "angry", "wander",
		"平静中怒气 > 59：生气踱步")
	Expect(_id, {"selfState": "angry", "emotion.angry": 85.0}, "hiding", "hide",
		"生气中怒气 > 79：躲藏")
	Expect(_id, {"selfState": "hiding", "emotion.angry": 85.0, "stateTime": 31.0},
		"peek", "wait", "躲藏满 30 秒：探头")
	Expect(_id, {"selfState": "peek", "emotion.angry": 85.0, "stateTime": 4.0},
		"angry", "wander", "探头满 3 秒：回生气")
	Expect(_id, {"selfState": "hiding", "emotion.angry": 30.0}, "calm", "wander",
		"躲藏中怒气 < 40：回平静")


func CheckKouZhong() -> void:
	var _id := "寇仲Bt"
	Expect(_id, {"selfState": "", "isDay": false, "npcDists": {"npcSongYuzhi": 3.0}},
		"subdue", "perform", "夜行中宋玉致靠近：制住")
	Expect(_id, {"selfState": "", "isDay": false, "npcDists": {"npcSongYuzhi": 999.0}},
		"nightWalk", "wander", "夜行中没人：继续夜行")
	Expect(_id, {"selfState": "nightWalk", "isDay": true},
		"idle", "wander", "天亮：回白天闲逛")
	Expect(_id, {"selfState": "stay", "stateTime": 7.0},
		"nightWalk", "wander", "僵持满 6 秒：回夜行")


func CheckSongYuzhi() -> void:
	var _id := "宋玉致Bt"
	Expect(_id, {"selfState": "", "isDay": false},
		"nightWalk", "wander", "夜里：夜行")
	Expect(_id, {"selfState": "reply1", "stateTime": 2.0},
		"stay", "wait", "回嘴后停留等下一句")
	Expect(_id, {"selfState": "stay", "stateTime": 6.0},
		"nightWalk", "wander", "僵持满 5 秒：回夜行")


func CheckDialogue() -> void:
	# 商贩：挑衅 → 回怼；招呼 → 招呼；未知 → 默认
	ExpectEvent("商贩Bt", "rogue.taunt", "vendor.retort")
	ExpectEvent("商贩Bt", "greet", "vendor.greet")
	ExpectEvent("商贩Bt", "unknown.event", "vendor.default")
	# 泼皮：收到回怼 → 收场
	ExpectEvent("泼皮Bt", "vendor.retort", "vendor.ignore")
	# 贤妻 / 小翠 / 日常：招呼与未知兜底共用 npc.greet / npc.default
	ExpectEvent("贤妻Bt", "greet", "npc.greet")
	ExpectEvent("小翠Bt", "greet", "npc.greet")
	ExpectEvent("城镇日常Bt", "greet", "npc.greet")
	ExpectEvent("贤妻Bt", "unknown.event", "npc.default")
	ExpectEvent("小翠Bt", "unknown.event", "npc.default")
	ExpectEvent("城镇日常Bt", "unknown.event", "npc.default")
	# 大唐双龙传对话链：六句台词按事件 ID 逐句轮转。
	ExpectEvent("寇仲Bt", "songyuzhi.trade", "kouzhong.tease", "reply1")
	ExpectEvent("寇仲Bt", "songyuzhi.warn", "kouzhong.mock", "reply2")
	ExpectEvent("宋玉致Bt", "kouzhong.startle", "songyuzhi.trade", "reply1")
	ExpectEvent("宋玉致Bt", "kouzhong.tease", "songyuzhi.warn", "reply2")
	ExpectEvent("宋玉致Bt", "kouzhong.mock", "songyuzhi.calm", "reply3")


func Expect(graphId: String, frame: Dictionary, wantState: String,
		wantAction: String, label: String) -> void:
	var _reply := Choose(graphId, frame)
	var _state := str(_reply.get("state", ""))
	var _action: Variant = _reply.get("action", {})
	var _kind := str((_action as Dictionary).get("action", "")) if _action is Dictionary else ""
	Check(_state == wantState and _kind == wantAction,
		"%s：%s（state=%s action=%s）" % [graphId, label, _state, _kind])


func ExpectEvent(graphId: String, eventId: String, wantLine: String,
		wantState: String = "reply") -> void:
	if not assets.trees.has(graphId):
		return
	var _actor := Actor("ev:%s:%s" % [graphId, eventId], graphId)
	service.DeliverEvent(_actor, eventId, {"uid": "ev:source"}, _actor, true, 5.0)
	var _reply: Dictionary = service.ChooseIntentFromTree(_actor, Ctx({}), assets.trees[graphId])
	service.ConsumeEvent(_actor)
	var _state := str(_reply.get("state", ""))
	var _action: Variant = _reply.get("action", {})
	var _kind := str((_action as Dictionary).get("action", "")) if _action is Dictionary else ""
	var _line := str((_action as Dictionary).get("line", "")) if _action is Dictionary else ""
	Check(_state == wantState and _kind == "say" and _line == wantLine,
		"%s：事件 %s → 说 %s（state=%s action=%s line=%s）"
		% [graphId, eventId, wantLine, _state, _kind, _line])


func Choose(graphId: String, frame: Dictionary) -> Dictionary:
	if not assets.trees.has(graphId):
		return {}
	var _actor := Actor("native:%s" % graphId, graphId)
	var _ctx := Ctx(frame)
	var _board: Dictionary = service.Blackboard(_actor)
	if frame.has("emotion.angry"):
		_board["emotion.angry"] = float(frame["emotion.angry"])
	if str(assets.trees[graphId].get("unit", "")) == "battle":
		# 棋战图：cast 要解析技能表，挂在 ctx.data 上（真实运行时由数据服务提供）。
		_ctx["data"] = skillTable
	return service.ChooseIntentFromTree(_actor, _ctx, assets.trees[graphId])


func Ctx(frame: Dictionary) -> Dictionary:
	var _ctx := {
		"round": 1, "actorDist": 999999.0, "homeDist": 0.5, "pointDist": 999999.0,
		"stateTime": 0.0, "hour": 12.0, "isDay": true, "isNight": false,
		"roll": 0.5, "inRain": false, "perchNear": 0.0, "mode": "airborne",
		"enemyDist": 999999.0, "npcDist": 999999.0, "npcAngryDist": 999999.0,
		"propDist": 999999.0, "dialogue": false,
		"enemies": [{"uid": "foe", "hp": 100.0, "maxHp": 100.0}],
		"allies": [{"uid": "me", "hp": 100.0, "maxHp": 100.0}],
	}
	for _key in frame.keys():
		_ctx[_key] = frame[_key]
	_ctx["isNight"] = not bool(_ctx.get("isDay", true))
	return _ctx


func Actor(uid: String, ai: String) -> Dictionary:
	var _actor := {"uid": uid, "name": "native", "side": "neutral", "ai": ai,
		"hp": 10.0, "maxHp": 10.0}
	if str(assets.trees.get(ai, {}).get("unit", "")) == "battle":
		_actor["side"] = "enemy"
		_actor["skills"] = [{"id": 9, "name": "9"}, {"id": 8, "name": "8"}, {"id": 1, "name": "1"}]
		_actor["cooldowns"] = {}
	return _actor


func CollectWrites(node: Variant, out: Array) -> void:
	if not (node is Dictionary):
		return
	var _props: Dictionary = (node as Dictionary).get("props", {})
	if _props.get("action") in ["set", "add"]:
		out.append(str((node as Dictionary).get("id", "")))
	for _child in (node as Dictionary).get("children", []):
		CollectWrites(_child, out)


func BuildSkillTable():
	var _table := SkillTable.new()
	var _path := "res://Assets/Config/data/skills.json"
	if not FileAccess.file_exists(_path):
		return _table
	var _rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (_rows is Array):
		return _table
	for _row in _rows:
		if _row is Dictionary:
			# 表里的 id 是 JSON 数字（9.0），运行时按 ConstDefine.IdText 归一成 "9"。
			var _key := str((_row as Dictionary).get("id", ""))
			if _key.is_valid_float() and is_equal_approx(float(_key), roundf(float(_key))):
				_key = str(int(float(_key)))
			_table.rows[_key] = _row
	return _table


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
