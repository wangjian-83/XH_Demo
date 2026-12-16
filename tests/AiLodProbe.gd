extends SceneTree

## AI LOD 探针（2026-11-14 分级定案）：档位判定 / 决策降频 / 滞回不翻档 / enabled=false 回旧行为，
## 感知 fear 注入与边缘复位，目睹开战，情绪调制乘区（走速 / 下限 / 闲逛半径），
## 无情绪层与旧行为一致。纯执行器层：假世界 + 真门面类（NpcWorld/MonsterWorld）+
## 真 AiService + 真 emotions.json。--script 无头跑（执行器 lodfix 后不引 autoload，可独立编译）：
## godot --headless --path . --script res://tests/AiLodProbe.gd，退出码 0 = 全绿。
## 情绪板原值 0–100（attacked = fear+20 / angry+15），执行器归一到 0–1 再乘。

const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const MONSTER_BRAIN := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
const NPC_WORLD_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const MONSTER_WORLD_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")
const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")

var ok := 0
var bad := 0


func Check(cond: bool, label: String) -> void:
	if cond:
		ok += 1
		print("PASS %02d: %s" % [ok, label])
	else:
		bad += 1
		printerr("FAIL: %s" % label)


## 完整设置表：与 Assets/Config/data/aiSettings.json 同值；over 只覆写给出的键。
## 直接走执行器 ApplySettings（WorldNpcView.AISettings 的文件加载由默认值一致性覆盖）。
func FullSettings(over: Dictionary = {}) -> Dictionary:
	var _out := {
		"enabled": true,
		"nearDecisionInterval": 0.0,
		"farDecisionInterval": 1.0,
		"viewHysteresisCells": 2,
		"perceiveRadiusCells": 8,
		"modulation": {
			"angerSpeedBonus": 0.5,
			"fearSpeedBonus": -0.2,
			"angerWanderRadiusBonus": 1.0,
		},
	}
	for _key in over.keys():
		if _key == "modulation":
			for _mkey in (over[_key] as Dictionary).keys():
				(_out["modulation"] as Dictionary)[_mkey] = (over[_key] as Dictionary)[_mkey]
		else:
			_out[_key] = over[_key]
	return _out


## 决策计数服务：choose_intent 恒空回复（怪/NPC 原地，纯数决策次数）。
class CountService:
	var count := 0
	func ChooseIntent(_actor: Dictionary, _ctx: Dictionary) -> Dictionary:
		count += 1
		return {}


## 假模块/假资产：喂真 emotions.json（与 tests/EmotionProbe.gd 同套路）。
class FakeAssets:
	var emotions: Variant = null
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		if str(path) == "data/emotions.json":
			return emotions
		return fallback


class FakeModule:
	var assets: FakeAssets
	func _init(Assets: FakeAssets) -> void:
		assets = Assets
	func Assets() -> FakeAssets:
		return assets


## 视野档位闭包（镜像 WorldView._ai_view_tier 的滞回语义），探针可控：
## exact = expand0 视口矩形内？hyst = expand滞回矩形内？wasNear = 上一拍近档？
func TierFn(view: Dictionary) -> Callable:
	return func(_cell: Vector2i, wasNear: bool) -> int:
		if bool(wasNear):
			return 0 if bool(view["hyst"]) else 1
		return 0 if bool(view["exact"]) else 1


func LoadJson(path: String) -> Variant:
	var _raw := FileAccess.get_file_as_string(path)
	if _raw.is_empty():
		return null
	return JSON.parse_string(_raw)


## 最小 NPC 单元（_tick_npc_ai / tick_perception 触到的键全给齐，控制件给 null）。
func NpcUnit(id: String) -> Dictionary:
	return {
		"obj": {"id": id, "name": "n", "type": "npc"},
		"row": {},
		"token": null, "sprite": null, "control": null,
		"cell": Vector2i(50, 50), "home": Vector2i(50, 50), "facing": -1,
		"timer": 0.0, "walking": false, "aiPaused": false, "ai": "",
		"aiState": "", "aiKind": "", "aiStateTime": 0.0,
		"aiIdle": 0.0, "aiRepath": 0.0, "aiActLeft": 0.0,
		"aiAction": {}, "gotoTarget": Vector2i(-1, -1),
		"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
		"aiRoll": 0.0, "talkFired": false,
	}


func _initialize() -> void:
	# 决策节拍用 δ=0.25（二进制精确，4 拍正好 1.0 秒），避开 0.1 累积误差。
	var _view := {"exact": true, "hyst": true}
	var _tierFn := TierFn(_view)

	# ---------- 真 AiService（真 emotions.json） ----------
	var _assets := FakeAssets.new()
	_assets.emotions = LoadJson("res://Assets/Config/data/emotions.json")
	var _service = AISERVICE_SCRIPT.new()
	Check(_service.setup(FakeModule.new(_assets)), "真 AiService setup（情绪层已载入）")

	var _counter := CountService.new()

	# ---------- 怪：档位与决策节拍 ----------
	var _mworld := MONSTER_WORLD_SCRIPT.new()
	_mworld.HeroCell = func() -> Vector2i: return Vector2i(500, 500)
	_mworld.ViewTier = _tierFn
	var _mbrain = MONSTER_BRAIN.new()
	_mbrain.Setup(_mworld, {"x": 5, "y": 5, "name": "m"}, "testAi", "mon1", Vector2i(5, 5), _counter)
	_mbrain.ApplySettings(FullSettings())

	for _i in range(20):
		_mbrain.Tick(0.25)
	Check(_counter.count == 20, "怪·近档 20 拍决策 20 次（每拍，实测 %d）" % _counter.count)

	_mbrain.ApplySettings(FullSettings())
	_counter.count = 0
	_view["exact"] = false
	_view["hyst"] = false
	for _i in range(32):
		_mbrain.Tick(0.25)
	Check(_counter.count == 8, "怪·远档 32 拍（8 秒）决策 8 次（far 间隔 1 秒，实测 %d）" % _counter.count)
	Check(_counter.count < 20, "怪·远档决策次数 < 近档")

	_mbrain.ApplySettings(FullSettings({"enabled": false}))
	_counter.count = 0
	for _i in range(20):
		_mbrain.Tick(0.25)
	Check(_counter.count == 20, "怪·enabled=false 远视野仍每拍决策（旧行为，实测 %d）" % _counter.count)
	_mbrain.ApplySettings(FullSettings())

	# ---------- 滞回：档位判定（闭包与 WorldView._ai_view_tier 同语义） ----------
	_view["exact"] = false
	_view["hyst"] = true
	Check(int(_tierFn.call(Vector2i.ZERO, true)) == 0, "滞回：近档走出视口但仍在滞回矩形 → 不翻远")
	Check(int(_tierFn.call(Vector2i.ZERO, false)) == 1, "滞回：远档在滞回矩形内但不进视口 → 不升近")
	_view["exact"] = true
	Check(int(_tierFn.call(Vector2i.ZERO, false)) == 0, "滞回：远档走进视口矩形 → 升近")
	_view["exact"] = true
	_view["hyst"] = true

	# ---------- 怪：情绪调制 ----------
	AIMgr.Bind(_service)
	var _mmod = MONSTER_BRAIN.new()
	_mmod.Setup(_mworld, {"x": 5, "y": 5, "name": "m"}, "testAi", "mod1", Vector2i(5, 5), null)
	_mmod.ApplySettings(FullSettings())
	_mmod._kind = "wander"
	_mmod._action = {}
	Check(is_equal_approx(_mmod.Speed(), 90.0), "怪·无情绪 _speed = 基准 90")
	AIMgr.Instance.ApplyEmotionEvent({"uid": "mod1"}, "attacked")
	# attacked: angry+15 fear+20 → mult = 1 + 0.15×0.5 + 0.2×(-0.2) = 1.035
	var _mult1 := 1.0 + 0.15 * 0.5 + 0.2 * (-0.2)
	Check(is_equal_approx(_mmod.Speed(), 90.0 * _mult1),
		"怪·attacked×1 _speed = 90×1.035 = %0.2f（实测 %0.2f）" % [90.0 * _mult1, _mmod.Speed()])

	# 下限：fear 减成改 -5 → mult = 1.075 − 1.0 = 0.075 → 地板 0.3
	var _mfloor = MONSTER_BRAIN.new()
	_mfloor.Setup(_mworld, {"x": 5, "y": 5, "name": "m"}, "testAi", "floor1", Vector2i(5, 5), null)
	_mfloor.ApplySettings(FullSettings({"modulation": {"fearSpeedBonus": -5.0}}))
	_mfloor._kind = "wander"
	_mfloor._action = {}
	AIMgr.Instance.ApplyEmotionEvent({"uid": "floor1"}, "attacked")
	Check(is_equal_approx(_mfloor.Speed(), 90.0 * 0.3),
		"怪·深负减成触发 0.3 下限：90×0.3 = 27（实测 %0.2f）" % _mfloor.Speed())

	# 闲逛半径：angry 60（attacked×4）→ 3 + 0.6×1.0 = 3.6 → 4 格
	_mworld.CellFree = func(_cell: Vector2i) -> bool: return true
	var _mrad = MONSTER_BRAIN.new()
	_mrad.Setup(_mworld, {"x": 5, "y": 5, "name": "m"}, "testAi", "rad1", Vector2i(5, 5), null)
	_mrad.ApplySettings(FullSettings())
	for _i in range(4):
		AIMgr.Instance.ApplyEmotionEvent({"uid": "rad1"}, "attacked")
	var _maxCheb := 0
	for _i in range(200):
		var _picked: Vector2i = _mrad.PickWanderCell()
		if _picked.x >= 0:
			_maxCheb = maxi(_maxCheb, maxi(absi(_picked.x - 5), absi(_picked.y - 5)))
	Check(_maxCheb == 4, "怪·怒 0.6 闲逛半径 3→4（实测最远切比雪夫 %d）" % _maxCheb)
	_mworld.CellFree = Callable()

	# ---------- NPC：决策节拍（计数走 AIMgr → CountService） ----------
	var _nworld := NPC_WORLD_SCRIPT.new()
	_nworld.ViewId = 12345
	_nworld.rng = RandomNumberGenerator.new()
	_nworld.ViewTier = _tierFn
	var _nbrain = NPC_BRAIN.new()
	_nbrain.Setup(_nworld)
	_nbrain.ApplySettings(FullSettings())

	AIMgr.Bind(_counter)
	var _nunit := NpcUnit("cad1")
	_counter.count = 0
	for _i in range(20):
		_nbrain.get("_npc").call("TickNpcAI", _nunit, 0.25)
	Check(_counter.count == 20, "NPC·近档 20 拍决策 20 次（每拍，实测 %d）" % _counter.count)

	_counter.count = 0
	_view["exact"] = false
	_view["hyst"] = false
	for _i in range(32):
		_nbrain.get("_npc").call("TickNpcAI", _nunit, 0.25)
	Check(_counter.count == 8, "NPC·远档 32 拍（8 秒）决策 8 次（far 间隔 1 秒，实测 %d）" % _counter.count)

	_nbrain.ApplySettings(FullSettings({"enabled": false}))
	_counter.count = 0
	for _i in range(20):
		_nbrain.get("_npc").call("TickNpcAI", _nunit, 0.25)
	Check(_counter.count == 20, "NPC·enabled=false 每拍决策（旧行为，实测 %d）" % _counter.count)
	_nbrain.ApplySettings(FullSettings())
	_view["exact"] = true
	_view["hyst"] = true

	# ---------- NPC 感知 fear：接近注入 + 边缘复位 ----------
	AIMgr.Bind(_service)
	var _punit := NpcUnit("per1")
	_nworld.HeroCell = func() -> Vector2i: return Vector2i(80, 80)
	_nbrain.TickPerception(_punit)
	var _pv: Dictionary = _service.EmotionValues({"uid": "npc:12345:per1"})
	Check(float(_pv.get("fear", 0.0)) == 0.0, "感知·英雄远（42 格）不发")

	_nworld.HeroCell = func() -> Vector2i: return Vector2i(55, 50)
	_nbrain.TickPerception(_punit)
	_pv = _service.EmotionValues({"uid": "npc:12345:per1"})
	Check(float(_pv.get("fear", 0.0)) == 20.0 and float(_pv.get("angry", 0.0)) == 15.0,
		"感知·进 8 格发一次 attacked（fear+20 / angry+15）")

	_nworld.HeroCell = func() -> Vector2i: return Vector2i(58, 50)
	_nbrain.TickPerception(_punit)
	_pv = _service.EmotionValues({"uid": "npc:12345:per1"})
	Check(float(_pv.get("fear", 0.0)) == 20.0, "感知·贴边（8 格）不重发")

	_nworld.HeroCell = func() -> Vector2i: return Vector2i(60, 50)
	_nbrain.TickPerception(_punit)
	_pv = _service.EmotionValues({"uid": "npc:12345:per1"})
	Check(float(_pv.get("fear", 0.0)) == 20.0 and bool(_punit.get("percepArmed", true)) == false,
		"感知·半径+2 边界（10 格）仍不复位")

	_nworld.HeroCell = func() -> Vector2i: return Vector2i(62, 50)
	_nbrain.TickPerception(_punit)
	Check(bool(_punit.get("percepArmed", false)) == true, "感知·出半径+2（12 格）复位")

	_nworld.HeroCell = func() -> Vector2i: return Vector2i(55, 50)
	_nbrain.TickPerception(_punit)
	_pv = _service.EmotionValues({"uid": "npc:12345:per1"})
	Check(float(_pv.get("fear", 0.0)) == 40.0, "感知·再进半径再发一次（fear 40）")

	# ---------- 目睹开战（独立计，不占接近冷却） ----------
	var _bunit := NpcUnit("wit1")
	_nworld.HeroCell = func() -> Vector2i: return Vector2i(52, 50)
	_nbrain.PerceiveBattle(_bunit, Vector2i(52, 50))
	var _bv: Dictionary = _service.EmotionValues({"uid": "npc:12345:wit1"})
	Check(float(_bv.get("fear", 0.0)) == 20.0, "目睹开战·半径内发 attacked")
	_nbrain.PerceiveBattle(_bunit, Vector2i(61, 50))
	_bv = _service.EmotionValues({"uid": "npc:12345:wit1"})
	Check(float(_bv.get("fear", 0.0)) == 20.0, "目睹开战·开战点在半径外（11 格）不发")

	# ---------- NPC 走速调制（走 _tick_npc_ai 真路径写回 walk tier） ----------
	var _wunit := NpcUnit("walk1")
	_wunit["model"] = {"byMode": {"ground": {"tiers": {"walk": {"speed": 100.0}}}}}
	_wunit["walkSpeedBase"] = 100.0
	AIMgr.Instance.ApplyEmotionEvent({"uid": "npc:12345:walk1"}, "attacked")
	_nbrain.get("_npc").call("TickNpcAI", _wunit, 0.016)
	Check(is_equal_approx(
		float(_wunit["model"]["byMode"]["ground"]["tiers"]["walk"]["speed"]), 100.0 * _mult1),
		"NPC·走速 = 100×1.035（model 引用写回）")

	# ---------- 无情绪层（空装）= 旧行为 ----------
	AIMgr.Unbind(_service)
	Check(not AIMgr.IsLive(), "AIMgr 解绑 → 空装态")
	var _mold = MONSTER_BRAIN.new()
	_mold.Setup(_mworld, {"x": 5, "y": 5, "name": "m"}, "testAi", "old1", Vector2i(5, 5), null)
	_mold.ApplySettings(FullSettings())
	_mold._kind = "wander"
	_mold._action = {}
	Check(is_equal_approx(_mold.Speed(), 90.0), "空装·怪 _speed = 基准 90")

	var _w2 := NpcUnit("walk2")
	_w2["model"] = {"byMode": {"ground": {"tiers": {"walk": {"speed": 100.0}}}}}
	_w2["walkSpeedBase"] = 100.0
	_nbrain.get("_npc").call("TickNpcAI", _w2, 0.016)
	Check(is_equal_approx(float(_w2["model"]["byMode"]["ground"]["tiers"]["walk"]["speed"]), 100.0),
		"空装·NPC 走速写回基准值（不变）")

	var _p2 := NpcUnit("per2")
	_nbrain.TickPerception(_p2)
	Check(bool(_p2.get("percepArmed", true)), "空装·感知空转不炸（armed 保持）")

	AIMgr.Unbind(_counter)
	print("AI LOD probe: %d pass / %d fail" % [ok, bad])
	quit(1 if bad > 0 else 0)
