extends SceneTree

## NPC 社交动作探针（2026-11-15 社交场景）：
##   1) 条件词表 npcNear / npcAngryNear / propNear 的 ctx 语义（缺失自然落空）；
##   2) 执行器三个动作的消费端：挑衅（insult+taunt），安抚（soothe），搞破坏（attacked 目击），
##      同状态只发一次；躲藏（回家隐藏 / 离状态显形）；
##   3) ctx 社交距离快照（最近 NPC / 最近发怒 NPC / 最近可破坏物）；
##   4) 三张真图走真 AiService：泼皮 idle→provoke，贤妻 calm→angry→hiding→angry，商贩 idle→soothe。
## 全部假世界 + 真门面类 + 真 emotions.json / ai/*.json；不写存档，不碰真实地图。
## 运行：godot --headless --path . --script res://tests/NpcSocialProbe.gd，退出码 0 = 全绿。

const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const AILOGIC_SCRIPT := preload("res://Assets/Scripts/AI/AILogic.gd")
const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const NPC_SPEECH := preload("res://Assets/Scripts/Adventure/NpcSpeech.gd")

var ok := 0
var bad := 0

var scanNpcs: Array = []
var scanProps: Array = []
var firedEvents: Array = []


class FakeAssets:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + str(path)
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw := FileAccess.get_file_as_string(_full)
		if _raw.is_empty():
			return fallback
		return JSON.parse_string(_raw)


class FakeModule:
	var assets: FakeAssets
	func _init(Assets: FakeAssets) -> void:
		assets = Assets
	func Assets() -> FakeAssets:
		return assets


class FakeControl:
	var moving := false
	var requested: Array = []
	func IsMoving() -> bool:
		return moving
	func RequestMove(path: Array, _pos: Vector2) -> void:
		requested = path.duplicate()
		moving = true
	func Abort() -> void:
		moving = false
	func Position() -> Vector2:
		return Vector2.ZERO
	func SegmentCells() -> Dictionary:
		return {}
	func CurrentCell() -> Vector2i:
		return Vector2i(-1, -1)
	func Tick(_delta: float) -> void:
		pass


func Check(cond: bool, label: String) -> void:
	if cond:
		ok += 1
		print("PASS %02d: %s" % [ok, label])
	else:
		bad += 1
		printerr("FAIL: %s" % label)


func _initialize() -> void:
	TestConditions()
	TestSocialActions()
	TestSayTarget()
	TestFollowAndSpeed()
	TestCtxScan()
	TestGraphs()
	TestSpeechSelector()
	if bad == 0:
		print("RESULT: ALL PASS (%d)" % ok)
	else:
		print("RESULT: %d passed, %d failed" % [ok, bad])
	quit(0 if bad == 0 else 1)


# ------------------------------------------------------------------ 1) 条件

func TestConditions() -> void:
	var _actor := {"uid": "probe:a", "name": "a", "side": "neutral", "hp": 1.0, "maxHp": 1.0}
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "npcNear", "value": 6}, _actor, {"npcDist": 5.0}, 0.4),
		"npcNear：5 格 ≤ 6 → true")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "npcNear", "value": 6}, _actor, {"npcDist": 7.0}, 0.4),
		"npcNear：7 格 > 6 → false")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "npcNear", "value": 6}, _actor, {}, 0.4),
		"npcNear：ctx 缺失 → false（安全落空）")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "npcAngryNear", "value": 9},
		_actor, {"npcAngryDist": 8.0}, 0.4), "npcAngryNear：8 格 ≤ 9 → true")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "npcAngryNear", "value": 9},
		_actor, {"npcAngryDist": 10.0}, 0.4), "npcAngryNear：10 格 > 9 → false")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "propNear", "value": 4},
		_actor, {"propDist": 2.0}, 0.4), "propNear：2 格 ≤ 4 → true")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "propNear", "value": 4},
		_actor, {"propDist": 5.0}, 0.4), "propNear：5 格 > 4 → false")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "eq", "left": "bb", "key": "target.npc", "value": "5"},
		_actor, {"bb": {"target.npc": "5"}}, 0.4), "eq(黑板变量)：文本相等")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "eq", "left": "bb", "key": "target.npc", "value": "5"},
		_actor, {"bb": {"target.npc": "6"}}, 0.4), "eq(黑板变量)：不同文本不成立")


# ------------------------------------------------------------------ 2) 动作消费端

func TestSocialActions() -> void:
	var _world = MakeWorld()
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	var _unit := Unit("me", Vector2i(50, 50))
	_unit["aiAction"] = {"action": "provoke", "dist": 6, "targetTags": ["npc"]}
	scanProps = []

	# 挑衅：最近 NPC 在 1 格内 -> insult + 自己 taunt，只发一次。
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "target1", "cell": Vector2i(51, 50), "dist": 1.0, "angry": false, "variant": "target1", "tags": ["npc"]},
	]
	firedEvents.clear()
	_brain.TickNpcProvoke(_unit)
	Check(firedEvents.size() == 2, "provoke：一次发两条情绪事件（实际 %d）" % firedEvents.size())
	Check(EventOf("insult") == "target1", "provoke：目标收 insult（%s）" % EventOf("insult"))
	Check(EventOf("taunt") == "me", "provoke：自己收 taunt（%s）" % EventOf("taunt"))
	_brain.TickNpcProvoke(_unit)
	Check(firedEvents.size() == 2, "provoke：同状态重复拍不再发（act_fired）")

	# 安抚：最近发怒 NPC -> soothe。
	var _soother := Unit("me", Vector2i(50, 50))
	_soother["aiAction"] = {"action": "soothe", "dist": 9, "targetTags": ["npc"]}
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "angry1", "cell": Vector2i(49, 50), "dist": 1.0, "angry": true, "variant": "angry1", "tags": ["npc"]},
	]
	firedEvents.clear()
	_brain.TickNpcSoothe(_soother)
	Check(firedEvents.size() == 1 and EventOf("soothe") == "angry1",
		"soothe：目标收 soothe（%s，共 %d 条）" % [EventOf("soothe"), firedEvents.size()])
	_brain.TickNpcSoothe(_soother)
	Check(firedEvents.size() == 1, "soothe：同状态重复拍不再发")

	# 搞破坏：prop 在 1 格内 -> 范围内目击 NPC 收 attacked，自己不算目击者。
	var _vandal := Unit("me", Vector2i(50, 50))
	_vandal["aiAction"] = {"action": "vandalize", "dist": 4}
	scanProps = [{"id": "prop1", "cell": Vector2i(50, 51), "dist": 1.0, "variant": "lantern"}]
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false},
		{"id": "witness1", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false},
		{"id": "witnessFar", "cell": Vector2i(60, 50), "dist": 10.0, "angry": false},
	]
	firedEvents.clear()
	_brain.TickNpcVandalize(_vandal)
	Check(firedEvents.size() == 1 and EventOf("attacked") == "witness1",
		"vandalize：只让 6 格内目击者收 attacked（%s，共 %d 条）"
			% [EventOf("attacked"), firedEvents.size()])

	# 躲藏：到家 -> hidden + 贴图/黄环隐藏；离状态 -> 显形。
	var _hider := Unit("wife", Vector2i(10, 10))
	_hider["aiAction"] = {"action": "hide", "speed": 95}
	_brain.TickNpcHide(_hider)
	Check(bool(_hider.get("hidden", false)), "hide：到家 -> hidden 标记")
	Check(not (_hider.get("token") as Control).visible, "hide：角色贴图隐藏")
	Check(not (_hider.get("xrayLayer") as Control).visible, "hide：黄环层隐藏")
	_brain.NpcLifeVisualExit(_hider)
	Check(not bool(_hider.get("hidden", false)), "hide：离状态 -> hidden 清除")
	Check((_hider.get("token") as Control).visible, "hide：离状态 -> 角色显形")

	# 隐藏中的 NPC 不参与社交扫描（WorldView 口径在真世界探针里锁；这里锁执行器标记的消费）。
	Check(NPC_BRAIN.LIFE_ACTION_MARKS.has("provoke") and NPC_BRAIN.LIFE_ACTION_MARKS.has("hide"),
		"社交动作有头顶状态字（挑 / 躲）")

	# 交谈：目标按 targetTags 解析（不再默认主角）；目标在触发距离内就发起一次
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "hero:剑客", "cell": Vector2i(51, 50), "dist": 1.0, "angry": false, "variant": "剑客", "kind": "player", "tags": ["player"]},
	]
	var _talker := Unit("me", Vector2i(50, 50))
	_talker["row"] = {"dialogue": "probeDialogue", "ai": "probeBt", "name": "测试"}
	_talker["aiAction"] = {"action": "talk", "dist": 2, "targetTags": ["player"]}
	_brain.TickNpcTalk(_talker)
	Check(bool(_talker.get("talkFired", false)), "talk：按目标类别触达目标后发起交谈")
	var _noTargetTalker := Unit("me", Vector2i(50, 50))
	_noTargetTalker["row"] = {"dialogue": "probeDialogue", "ai": "probeBt", "name": "测试"}
	_noTargetTalker["aiAction"] = {"action": "talk", "dist": 2}
	_brain.TickNpcTalk(_noTargetTalker)
	Check(not bool(_noTargetTalker.get("talkFired", false)), "talk：没写目标/类别时不触发（不再默认主角）")

	# 通用表演动作：type=subdue 只发配置的 insult，不额外发 taunt；targetFilter=angry 只挑怒者。
	var _subdue := Unit("me", Vector2i(50, 50))
	_subdue["aiAction"] = {"action": "perform", "type": "subdue", "anim": "subdue",
		"dist": 6, "event": "insult", "targetTags": ["npc"]}
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "target1", "cell": Vector2i(51, 50), "dist": 1.0, "angry": false, "variant": "target1", "tags": ["npc"]},
	]
	firedEvents.clear()
	_brain.TickNpcPerform(_subdue)
	Check(firedEvents.size() == 1 and EventOf("insult") == "target1",
		"perform(subdue)：目标收 insult，且不默认发 taunt（%d 条）" % firedEvents.size())
	_brain.TickNpcPerform(_subdue)
	Check(firedEvents.size() == 1, "perform(subdue)：同状态重复拍不再发")
	var _angryPick := Unit("me", Vector2i(50, 50))
	_angryPick["aiAction"] = {"action": "perform", "type": "subdue",
		"targetFilter": "angry", "dist": 9, "event": "insult", "targetTags": ["npc"]}
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "calm1", "cell": Vector2i(51, 50), "dist": 1.0, "angry": false, "variant": "calm1", "tags": ["npc"]},
		{"id": "angry1", "cell": Vector2i(53, 50), "dist": 3.0, "angry": true, "variant": "angry1", "tags": ["npc"]},
	]
	firedEvents.clear()
	_brain.TickNpcPerform(_angryPick)
	Check(firedEvents.size() == 1 and EventOf("insult") == "angry1",
		"perform(targetFilter=angry)：只挑发怒者（%s）" % EventOf("insult"))


# ------------------------------------------------------------------ 3) ctx 距离快照

## npc_brain 配对：follow 分支，动作 speed 写回模型，天气 ctx。
func TestFollowAndSpeed() -> void:
	var _world = MakeWorld()
	_world.InRain = func(_cell: Vector2i) -> bool: return true
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	# 跟随目标来自类别/身份参数解析（targetTags 玩家角色）；留空且无黑板目标时不移动
	scanNpcs = [
		{"id": "walker", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "walker", "tags": ["npc"]},
		{"id": "hero:1", "cell": Vector2i(56, 50), "dist": 6.0, "angry": false, "variant": "1", "name": "剑客", "kind": "player", "tags": ["player"]},
	]
	var _unit := Unit("walker", Vector2i(50, 50))
	var _control := FakeControl.new()
	_unit["control"] = _control
	_unit["home"] = Vector2i(50, 50)
	_unit["aiAction"] = {"action": "follow", "stop": 2.0, "repath": 0.5, "targetTags": ["player"]}
	_brain.TickNpcFollow(_unit)
	Check(not _control.requested.is_empty(), "follow: 离玩家角色远时发起移动")
	var _untargeted := Unit("walker", Vector2i(50, 50))
	var _untargetedCtrl := FakeControl.new()
	_untargeted["control"] = _untargetedCtrl
	_untargeted["aiAction"] = {"action": "follow", "stop": 2.0, "repath": 0.5}
	_brain.TickNpcFollow(_untargeted)
	Check(_untargetedCtrl.requested.is_empty(), "follow: 没写目标/类别时不移动（不再默认主角）")
	# 进入 stop 距离后不再发起新移动
	scanNpcs = [
		{"id": "near", "cell": Vector2i(79, 80), "dist": 0.0, "angry": false, "variant": "near", "tags": ["npc"]},
		{"id": "hero:1", "cell": Vector2i(80, 80), "dist": 1.0, "angry": false, "variant": "1", "kind": "player", "tags": ["player"]},
	]
	var _near := Unit("near", Vector2i(79, 80))
	var _nearControl := FakeControl.new()
	_near["control"] = _nearControl
	_near["home"] = Vector2i(79, 80)
	_near["aiAction"] = {"action": "follow", "stop": 2.0, "targetTags": ["player"]}
	_brain.TickNpcFollow(_near)
	Check(_nearControl.requested.is_empty(), "follow: 已在 stop 距离内不移动")
	# 动作 speed 写回模型走速（无情绪层时乘数 1）
	var _fast := Unit("fast", Vector2i(10, 10))
	_fast["model"] = {"byMode": {"ground": {"tiers": {"walk": {"speed": 0.0}}}}}
	_fast["walkSpeedBase"] = 100.0
	_fast["aiSpeedBase"] = 140.0
	_brain.NpcApplyEmotionModulation(_fast)
	var _walk: Dictionary = _fast["model"]["byMode"]["ground"]["tiers"]["walk"]
	Check(is_equal_approx(float(_walk.get("speed", 0.0)), 140.0),
		"动作 speed: ai_speed_base 140 写回模型（实际 %s）" % str(_walk.get("speed")))
	var _ctx: Dictionary = _brain.NpcCtx(_fast)
	Check(bool(_ctx.get("inRain", false)), "天气 ctx: inRain 从世界门面读入")
	# wander 锚点：home 在远处，anchor=current 时所有落点都贴近当前位置
	var _anchored := Unit("anchored", Vector2i(10, 10))
	_anchored["home"] = Vector2i(90, 90)
	var _anchorOk := true
	for _i in range(20):
		var _pick: Vector2i = _brain.NpcPickTarget(_anchored, 1, "current")
		if _pick.x >= 0 and Vector2(_pick - Vector2i(10, 10)).length() > 2.0:
			_anchorOk = false
	Check(_anchorOk, "wander 锚点：anchor=current 绕当前位置")
	# 朝向目标：按身份/类别解析的目标与指定点方向不同；都没写就不动
	var _faceDir := [-99]
	_world.SetFacing = func(_u: Dictionary, direction: int) -> void: _faceDir[0] = direction
	scanNpcs = [
		{"id": "face", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "face", "tags": ["npc"]},
		{"id": "hero:1", "cell": Vector2i(60, 50), "dist": 10.0, "angry": false, "variant": "1", "kind": "player", "tags": ["player"]},
	]
	var _faceUnit := Unit("face", Vector2i(50, 50))
	_faceUnit["aiPoint"] = Vector2i(49, 50)
	_faceUnit["aiAction"] = {"action": "face", "target": "1", "dist": 12}
	_brain.TickNpcFace(_faceUnit)
	var _heroDir: int = int(_faceDir[0])
	_faceDir[0] = -99
	_faceUnit["aiAction"] = {"action": "face"}
	_brain.TickNpcFace(_faceUnit)
	Check(_heroDir != -99 and _heroDir != int(_faceDir[0]), "face 目标：身份目标 / 指定点方向不同")
	var _none := Unit("face2", Vector2i(50, 50))
	_none["aiAction"] = {"action": "face"}
	_none["aiPoint"] = Vector2i(-1, -1)
	_faceDir[0] = -99
	_brain.TickNpcFace(_none)
	Check(int(_faceDir[0]) == -99, "face：没写目标也没指定点时不转（不再默认主角）")
	# 社交 once/repeat 闸门
	var _socialUnit := Unit("social", Vector2i(1, 1))
	_socialUnit["aiAction"] = {"action": "provoke", "once": false, "repeat": 4}
	_socialUnit["actRepeatLeft"] = 0.0
	Check(_brain.SocialReadyToFire(_socialUnit, _socialUnit["aiAction"]), "社交 once=false 冷却到点可发")
	_socialUnit["actRepeatLeft"] = 2.0
	Check(not _brain.SocialReadyToFire(_socialUnit, _socialUnit["aiAction"]), "社交 once=false 冷却中不发")


func TestCtxScan() -> void:
	var _world = MakeWorld()
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	var _unit := Unit("me", Vector2i(50, 50))
	_unit["home"] = Vector2i(50, 50)
	_unit["gotoTarget"] = Vector2i(52, 50)
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false},
		{"id": "near1", "cell": Vector2i(53, 50), "dist": 3.0, "angry": false},
		{"id": "angry1", "cell": Vector2i(56, 50), "dist": 6.0, "angry": true},
	]
	scanProps = [{"id": "prop1", "cell": Vector2i(50, 52), "dist": 2.0, "variant": "lantern"}]
	var _ctx: Dictionary = _brain.NpcCtx(_unit)
	Check(is_equal_approx(float(_ctx.get("npcDist", -1)), 3.0),
		"ctx.npcDist = 最近 NPC 3 格（实际 %s）" % str(_ctx.get("npcDist")))
	Check(is_equal_approx(float(_ctx.get("npcAngryDist", -1)), 6.0),
		"ctx.npcAngryDist = 最近发怒 NPC 6 格（实际 %s）" % str(_ctx.get("npcAngryDist")))
	Check(is_equal_approx(float(_ctx.get("propDist", -1)), 2.0),
		"ctx.propDist = 最近可破坏物 2 格（实际 %s）" % str(_ctx.get("propDist")))


# ------------------------------------------------------------------ 4) 真图走真 AiService

func TestGraphs() -> void:
	var _assets := FakeAssets.new()
	var _service = AISERVICE_SCRIPT.new()
	Check(_service.Setup(FakeModule.new(_assets)), "真 AiService setup（emotions.json 已载入）")
	var _baseCtx := {
		"actorDist": 3.0, "homeDist": 0.0, "pointDist": 9999.0,
		"isDay": true, "hour": 12.0, "stateTime": 0.0, "roll": 0.5,
		"gold": 0, "items": {}, "quests": {}, "dialogue": false,
	}

	# 贤妻：平静 -> 挑逗 3 次（60）生气 -> 第 4 次（80）躲藏 -> 躲 30 秒后探头 -> 探头 3 秒后回生气。
	# 阶段推进靠 self.state（只读镜像）：每拍由调用方把上一拍的状态名喂回 ctx，
	# 和 npc_brain 里 unit.ai_state 的喂法一致；不喂就永远停在「没有过渡命中」的阶段体。
	var _wife := Actor("wife", "贤妻Bt", "kind")
	var _calm: Dictionary = _service.ChooseIntent(_wife, _baseCtx)
	Check(str(_calm.get("state", "")) == "calm", "贤妻：初始 calm（实际 %s）" % str(_calm.get("state")))
	Check(str((_calm.get("action", {}) as Dictionary).get("action", "")) == "wander",
		"贤妻：calm 跑 贤妻平静Bt → wander")
	for _i in range(3):
		_service.ApplyEmotionEvent(_wife, "insult")
	var _angry: Dictionary = _service.ChooseIntent(_wife, WithState(_baseCtx, _calm))
	Check(str(_angry.get("state", "")) == "angry",
		"贤妻：挑逗 3 次（怒 %.0f）→ angry（实际 %s）"
			% [float(_service.EmotionValues(_wife).get("angry", 0.0)), str(_angry.get("state"))])
	_service.ApplyEmotionEvent(_wife, "insult")
	var _hiding: Dictionary = _service.ChooseIntent(_wife, WithState(_baseCtx, _angry))
	Check(str(_hiding.get("state", "")) == "hiding",
		"贤妻：挑逗 4 次（怒 %.0f）→ hiding（实际 %s）"
			% [float(_service.EmotionValues(_wife).get("angry", 0.0)), str(_hiding.get("state"))])
	Check(str((_hiding.get("action", {}) as Dictionary).get("action", "")) == "hide",
		"贤妻：hiding 动作是 hide")
	# 躲 30 秒 → 探头 peek → 探头 3 秒 → 回 angry。
	var _hideWait := WithState(_baseCtx, _hiding)
	_hideWait["stateTime"] = 46.0
	var _out: Dictionary = _service.ChooseIntent(_wife, _hideWait)
	Check(str(_out.get("state", "")) == "peek",
		"贤妻：躲 30 秒后探头（实际 %s）" % str(_out.get("state")))
	var _peekWait := WithState(_baseCtx, _out)
	_peekWait["stateTime"] = 4.0
	var _back: Dictionary = _service.ChooseIntent(_wife, _peekWait)
	Check(str(_back.get("state", "")) == "angry",
		"贤妻：探头 3 秒后回 angry（实际 %s）" % str(_back.get("state")))

	# 泼皮：附近有人（7 格内）→ provoke。
	var _rogue := Actor("rogue", "泼皮Bt", "rogue")
	var _rogueCtx := _baseCtx.duplicate(true)
	_rogueCtx["npcDist"] = 3.0
	var _poke: Dictionary = _service.ChooseIntent(_rogue, _rogueCtx)
	Check(str(_poke.get("state", "")) == "provoke", "泼皮：附近有人 → provoke（实际 %s）" % str(_poke.get("state")))
	Check(str((_poke.get("action", {}) as Dictionary).get("action", "")) == "provoke",
		"泼皮：provoke 动作透传执行器")

	# 商贩：附近有人发怒（9 格内）→ soothe。
	var _vendor := Actor("vendor", "商贩Bt", "shrewd")
	var _vendorCtx := _baseCtx.duplicate(true)
	_vendorCtx["npcAngryDist"] = 4.0
	var _smooth: Dictionary = _service.ChooseIntent(_vendor, _vendorCtx)
	Check(str(_smooth.get("state", "")) == "soothe", "商贩：附近有怒者 → soothe（实际 %s）" % str(_smooth.get("state")))
	Check(str((_smooth.get("action", {}) as Dictionary).get("action", "")) == "soothe",
		"商贩：soothe 动作透传执行器")

	# 情绪事件幅度（数据驱动）：泼皮 taunt 让自己上头；商贩 soothe 让泼皮降怒。
	var _target := Actor("target", "泼皮Bt", "rogue")
	_service.ApplyEmotionEvent(_target, "taunt")
	_service.ApplyEmotionEvent(_target, "taunt")
	var _before: float = float(_service.EmotionValues(_target).get("angry", 0.0))
	_service.ApplyEmotionEvent(_target, "soothe")
	var _after: float = float(_service.EmotionValues(_target).get("angry", 0.0))
	Check(_before > 0.0 and _after < _before,
		"情绪数据：taunt 上头 %.1f → soothe 降回 %.1f" % [_before, _after])


# ------------------------------------------------------------------ 5) 对话库选择器

## 真 NpcSpeech + 真 npcSpeech.json：先查说话人自己的分块（states / emotions / targets），
## 再落公共 lines 兜底；筛选先只按当前状态名跟情绪名。
func TestSpeechSelector() -> void:
	var _raw := FileAccess.get_file_as_string("res://Assets/Config/data/npcSpeech.json")
	var _data: Variant = JSON.parse_string(_raw) if not _raw.is_empty() else null
	Check(_data is Dictionary, "npcSpeech.json 可读")
	if not (_data is Dictionary):
		return
	var _spoken: Array = []
	var _units := {
		"npc_rogue": {"obj": {"id": "npc_rogue", "name": "癞三", "variant": "4"},
			"row": {"id": "4"}},
		"npc_wife": {"obj": {"id": "npc_wife", "name": "柳氏", "variant": "5"},
			"row": {"id": "5"}},
		"npc_vendor": {"obj": {"id": "npc_vendor", "name": "王二", "variant": "6"},
			"row": {"id": "6"}},
	}
	var _state := {"npc_rogue": "provoke", "npc_wife": "hiding", "npc_vendor": "soothe"}
	var _emotion := {"npc_rogue": "angry", "npc_wife": "angry", "npc_vendor": "calm"}
	var _speech = NPC_SPEECH.new()
	_speech.Setup(_units, _data,
		func(speaker: String, text: String, _sec: float, _tone: String,
				_sn: String, _tn: String, _tid: String) -> void:
			_spoken.append({"speaker": speaker, "text": text}),
		func(npcId: String) -> String: return str(_emotion.get(npcId, "")),
		func(npcId: String) -> String: return str(_state.get(npcId, "")))
	# 泼皮处于 provoke 状态, 不带目标: 命中自己的 states.provoke
	# 不指定行 ID 时走说话人自己的分块（树里 say 不带 line 的情况）
	var _meta: Dictionary = _speech.SayLine("npc_rogue", "", "")
	var _stateLines: Array = _data["4"]["states"]["provoke"]
	Check(_spoken.size() == 1 and _stateLines.has((_spoken[0] as Dictionary).get("text", "")),
		"泼皮 provoke → 取自己分块 states.provoke 的句子（%s）" % str(_spoken))
	Check(str(_meta.get("lineId", "")) == "", "不带行 ID 时回传空 lineId")
	# 泼皮挑衅目标王二: targets.6.states.provoke 优先于整块状态
	_speech.SayLine("npc_rogue", "", "npc_vendor")
	var _tLine: Array = _data["4"]["targets"]["6"]["states"]["provoke"]
	Check(_spoken.size() == 2 and _tLine.has((_spoken[1] as Dictionary).get("text", "")),
		"泼皮对王二 provoke → 取 targets.6.states.provoke（%s）" % str(_spoken[1]))
	# 贤妻处于 hiding 状态, 情绪 angry: 状态优先于情绪
	_speech.SayLine("npc_wife", "", "")
	var _wifeLines: Array = _data["5"]["states"]["hiding"]
	Check(_spoken.size() == 3 and _wifeLines.has((_spoken[2] as Dictionary).get("text", "")),
		"贤妻 hiding（情绪 angry）→ states.hiding 优先（%s）" % str(_spoken[2]))
	# 状态名没配时按情绪取: 无名状态 + 情绪 calm → 商贩 emotions.calm
	_state["npc_vendor"] = "idle"
	_emotion["npc_vendor"] = "calm"
	_speech.SayLine("npc_vendor", "", "")
	var _vLines: Array = _data["6"]["emotions"]["calm"]
	Check(_spoken.size() == 4 and _vLines.has((_spoken[3] as Dictionary).get("text", "")),
		"商贩状态未配 → 按情绪 emotions.calm 取句（%s）" % str(_spoken[3]))
	# 分块没词时落公共 lines 兜底: 无对应分块的说话人按 lineId 取
	var _npcX := {"obj": {"id": "npc_x", "name": "路人", "variant": "9"}, "row": {"id": "9"}}
	_units["npc_x"] = _npcX
	_speech.SayLine("npc_x", "vendor.retort", "")
	var _fallbackLines: Array = _data["lines"]["vendor.retort"]["text"]
	Check(_spoken.size() == 5 and _fallbackLines.has((_spoken[4] as Dictionary).get("text", "")),
		"无分块的 NPC 落公共 lines 兜底（%s）" % str(_spoken[4]))
	# 未知 lineId 且分块没词: 走公共默认行, 不崩
	var _unknown: Dictionary = _speech.SayLine("npc_x", "no.such.line", "")
	Check(str(_unknown.get("lineId", "")) == "vendor.default"
		and _spoken.size() == 6 and (_data["lines"]["vendor.default"]["text"] as Array).has(
			(_spoken[5] as Dictionary).get("text", "")),
		"未知 ID 走公共默认行兜底（%s）" % str(_unknown))


# ------------------------------------------------------------------ 2b) 说话目标校验

func TestSayTarget() -> void:
	var _said: Array = []
	var _world = MakeWorld()
	_world.SayLine = func(speakerId: String, lineId: String, targetId: String) -> Dictionary:
		_said.append({"speaker": speakerId, "line": lineId, "target": targetId})
		return {"seconds": 1.0}
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "me", "tags": ["npc"]},
		{"id": "npc_friend", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false, "variant": "14", "tags": ["npc"]},
	]
	# 需要听众但周围没人：不说空话，直接收住本步
	var _u1 := Unit("me", Vector2i(50, 50))
	_u1["obj"]["variant"] = "15"
	_u1["aiAction"] = {"action": "say", "line": "greet", "target": "", "dist": 4, "needTarget": true}
	_brain.TickNpcSay(_u1)
	Check(_said.is_empty() and bool(_u1.get("sayFired", false)),
		"say needTarget=true 且无目标：不说空话（实际 %d 句）" % _said.size())
	# 有明确目标且在距离内：面向并说给对方
	var _u2 := Unit("me", Vector2i(50, 50))
	_u2["obj"]["variant"] = "15"
	_u2["aiAction"] = {"action": "say", "line": "greet", "target": "14", "dist": 4, "needTarget": true}
	_brain.TickNpcSay(_u2)
	Check(_said.size() == 1 and str((_said[0] as Dictionary).get("target", "")) == "npc_friend",
		"say 写了目标且距离内：对目标说（%s）" % str(_said))
	# 目标超出距离：不算有听众，不说
	_said.clear()
	var _u3 := Unit("me", Vector2i(50, 50))
	_u3["obj"]["variant"] = "15"
	_u3["aiAction"] = {"action": "say", "line": "greet", "target": "14", "dist": 1, "needTarget": true}
	_brain.TickNpcSay(_u3)
	Check(_said.is_empty() and bool(_u3.get("sayFired", false)),
		"say 目标超出 dist：不开口（实际 %d 句）" % _said.size())
	# 旧口径兼容：不需要听众且没目标时仍独白
	_said.clear()
	var _u4 := Unit("me", Vector2i(50, 50))
	_u4["obj"]["variant"] = "15"
	_u4["aiAction"] = {"action": "say", "line": "npc.default", "target": ""}
	_brain.TickNpcSay(_u4)
	Check(_said.size() == 1 and str((_said[0] as Dictionary).get("target", "")) == "",
		"say 未要求听众且无目标：保留独白行为（%s）" % str(_said))


# ------------------------------------------------------------------ 工具

## 把上一拍回复的状态名喂成 ctx.selfState（世界侧由 unit.ai_state 喂，见 npc_brain）。
func WithState(base: Dictionary, last: Dictionary) -> Dictionary:
	var _ctx := base.duplicate(true)
	_ctx["selfState"] = str(last.get("state", ""))
	return _ctx


func MakeWorld():
	var _world = NPC_WORLD_SCRIPT.new()
	_world.rng = RandomNumberGenerator.new()
	_world.rng.seed = 7
	_world.HeroCell = func() -> Vector2i: return Vector2i(80, 80)
	_world.MapSize = func() -> Vector2i: return Vector2i(200, 200)
	_world.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array: return [fromCell, toCell]
	_world.solid = func(_cell: Vector2i) -> bool: return false
	_world.occupied = func(_cell: Vector2i) -> bool: return false
	_world.NowHour = func() -> float: return 12.0
	_world.IsDay = func() -> bool: return true
	_world.items = func() -> Dictionary: return {}
	_world.quests = func() -> Dictionary: return {}
	_world.QuestIds = func() -> Array: return []
	_world.gold = func() -> int: return 0
	_world.talk = func(_payload: Dictionary) -> void: pass
	_world.ViewTier = func(_cell: Vector2i, wasNear: bool) -> int: return 0
	_world.SetFacing = func(Unit: Dictionary, _direction: int) -> void: pass
	_world.ObjectChildren = func() -> Array: return []
	_world.DrawsInFront = func(_occ: Control, _token: Control) -> bool: return false
	_world.AlphaAt = func(_texture: Texture2D, _drawn: Rect2, _local: Vector2) -> float: return 0.0
	_world.NpcScan = Callable(self, "ScanNpcsFn")
	_world.PropScan = Callable(self, "ScanPropsFn")
	_world.EmotionEvent = Callable(self, "EmotionEventFn")
	return _world


func ScanNpcsFn(_cell: Vector2i, _radius: float) -> Array:
	return scanNpcs


func ScanPropsFn(_cell: Vector2i, _radius: float) -> Array:
	return scanProps


func EmotionEventFn(payload: Dictionary) -> void:
	firedEvents.append(payload.duplicate(true))


func Unit(id: String, cell: Vector2i) -> Dictionary:
	return {
		"obj": {"id": id, "name": id, "type": "npc"},
		"row": {}, "token": Control.new(), "sprite": null, "control": null,
		"xrayLayer": Control.new(),
		"cell": cell, "home": cell, "facing": -1,
		"timer": 0.0, "walking": false, "aiPaused": false, "ai": "",
		"aiState": "", "aiKind": "", "aiStateTime": 0.0,
		"aiIdle": 0.0, "aiRepath": 0.0, "aiActLeft": 0.0,
		"aiAction": {}, "gotoTarget": Vector2i(-1, -1),
		"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
		"aiRoll": 0.0, "talkFired": false, "actFired": false,
	}


func Actor(uid: String, ai: String, personality: String) -> Dictionary:
	return {
		"uid": "probe:" + uid, "name": uid, "side": "neutral",
		"ai": ai, "personality": personality, "hp": 1.0, "maxHp": 1.0,
	}


func EventOf(eventId: String) -> String:
	for _raw in firedEvents:
		if _raw is Dictionary and str((_raw as Dictionary).get("event", "")) == eventId:
			return str((_raw as Dictionary).get("npcId", ""))
	return ""
