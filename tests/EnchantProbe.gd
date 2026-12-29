extends Node

## 附魔探针（WOW 口径）：
##  1) 附魔带属性词条：穿上后英雄属性按词条叠加。
##  2) 附魔带触发：触发时机（攻击/受击）+ 技能编辑器里已有的附加技能；
##     范围技能对每个敌方目标独立结算附魔；受击触发即反击。
##  3) 只认已学会图纸；一件装备一个附魔位；重附覆盖旧附魔。
##  4) 制作面板附魔页：列出已学会配方，选已穿戴目标，完成附魔。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EnchantProbe.tscn

const GRID_BATTLE_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	ProbeContent(_data)
	await ProbeMetaMods(_meta, _data)
	await ProbeBlueprintGate(_meta, _data)
	await ProbeCraftPanel(_meta, _data)
	ProbeBattleTriggers()
	ProbeSkillLevels()
	ProbeCounterSkill()
	ProbeAttackPerTarget()
	await ProbeRealBattleChain()
	await ProbeSwordStarterLoadout()
	Finish()


func ProbeContent(data) -> void:
	var _attribute: Dictionary = data.Affix("主手武器·属性附魔")
	Check((_attribute.get("mods", {}) as Dictionary).get("atk", 0) == 4, "数据：烈焰属性附魔带 atk 4 词条")
	var _recipe: Dictionary = data.EnchantRecipe("主手武器·触发效果")
	Check(str(_recipe.get("blueprint", "")) == "主手武器·触发效果图纸", "数据：烈焰配方要图纸")
	Check(not data.Item("主手武器·触发效果图纸").is_empty(), "数据：附魔图纸物品存在")
	Check(str(_recipe.get("door", "")) == "enchant", "数据：配方门类为附魔")


func ProbeMetaMods(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	var _worn: Dictionary = await meta.EquipFromStack("剑客", _uid)
	Check(bool(_worn.get("ok", false)), "穿戴：武器已穿上")
	var _equipUid := str(_worn.get("uid", ""))
	var _before: Dictionary = meta.HeroSummary("剑客")
	var _applied: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·属性附魔")
	Check(bool(_applied.get("ok", false)), "附魔：属性附魔写入成功")
	var _afterAttribute: Dictionary = meta.HeroSummary("剑客")
	Check(is_equal_approx(float(_afterAttribute.get("atk", 0.0)) - float(_before.get("atk", 0.0)), 4.0),
		"属性：附魔 atk 词条叠加到英雄（%.1f → %.1f）" % [
			float(_before.get("atk", 0.0)), float(_afterAttribute.get("atk", 0.0))])
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·属性附魔",
		"附魔位：装备记录属性附魔")
	var _effectApplied: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·触发效果")
	Check(bool(_effectApplied.get("ok", false)), "重附：效果附魔覆盖成功")
	var _afterEffect: Dictionary = meta.HeroSummary("剑客")
	Check(is_equal_approx(float(_afterEffect.get("atk", 0.0)), float(_before.get("atk", 0.0))),
		"重附：旧属性附魔被覆盖")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·触发效果",
		"重附：只保留一个效果附魔位")
	var _unit := HeroUnit(meta.BuildWorldParty(), "剑客")
	var _triggers: Array = _unit.get("triggers", [])
	var _firstTrigger: Dictionary = _triggers[0] if not _triggers.is_empty() else {}
	var _firstSkills: Array = _firstTrigger.get("skills", [])
	Check(_triggers.size() == 1 and str(_firstTrigger.get("when", "")) == "attack"
		and not _firstSkills.is_empty(),
		"战斗单位：附魔触发时机与附加技能已带入")
	var _reapply: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·属性附魔")
	Check(bool(_reapply.get("ok", false)), "重附：属性附魔覆盖效果附魔")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·属性附魔",
		"重附：只保留一个附魔位")
	var _unitAfter := HeroUnit(meta.BuildWorldParty(), "剑客")
	Check((_unitAfter.get("triggers", []) as Array).is_empty(), "重附：旧触发效果被覆盖")


func ProbeBlueprintGate(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	var _worn: Dictionary = await meta.EquipFromStack("剑客", _uid)
	var _equipUid := str(_worn.get("uid", ""))
	var _locked: Dictionary = await meta.CraftEnchant(_equipUid, "主手武器·触发效果")
	Check(str(_locked.get("error", "")) == "blueprintLocked", "图纸：未学会时拦下附魔")
	data.LearnRecipe("主手武器·触发效果图纸")
	data.AddCurrency("enchantDust", 10)
	var _dustBefore: int = data.GetCurrency("enchantDust")
	var _ok: Dictionary = await meta.CraftEnchant(_equipUid, "主手武器·触发效果")
	Check(bool(_ok.get("ok", false)), "图纸：学会后可附魔")
	Check(int(data.GetCurrency("enchantDust")) == _dustBefore - 3, "消耗：附魔尘扣 3")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·触发效果",
		"落点：附魔写到装备实例")


func ProbeCraftPanel(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	await meta.EquipFromStack("剑客", _uid)
	data.LearnRecipe("主手武器·触发效果图纸")
	data.AddCurrency("enchantDust", 10)
	var _ui = Kernel.GetService("ui")
	var _view = _ui.OpenPopup(&"craft")
	Check(_view != null, "面板：制作面板打开")
	if _view == null:
		return
	await get_tree().process_frame
	_view.call("SelectDoor", "enchant")
	await get_tree().process_frame
	var _row = _view.get("enchantRow")
	var _craftButton = _view.get("craftButton")
	Check(_row != null and _row.visible, "面板：附魔页显示目标选择")
	Check(_craftButton != null and not _craftButton.disabled, "面板：可制作状态")
	_craftButton.pressed.emit()
	await get_tree().process_frame
	var _charView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_charView = (_entry as Dictionary).get("view")
			break
	Check(_charView != null, "面板：附魔时带出角色面板")
	if _charView != null:
		_charView.call("SelectHero", "剑客")
		_charView.call("OnDollSlotPressed", "weapon")
	await get_tree().create_timer(2.8).timeout
	var _enchanted: Dictionary = meta.EquipmentInstance(str(meta.Equipped("剑客").get("weapon", "")))
	var _hintNode = _view.get("hint")
	var _diag := "hint=%s crafting=%s pending=%s" % [
		str(_hintNode.text) if _hintNode != null else "?",
		str(_view.get("crafting")), str(_view.get("pendingEnchantUid"))]
	Check(str(_enchanted.get("enchantId", "")) == "主手武器·触发效果",
		"面板：读条后附魔写入装备（%s）" % _diag)
	_view.Close()
	await get_tree().process_frame


func ProbeBattleTriggers() -> void:
	var _core = GRID_BATTLE_SCRIPT.new()
	var _party := [{
		"uid": "hero:c", "side": "blue", "name": "附魔者", "hp": 50.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 10.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {},
		"triggers": [
			{"when": "attack", "skills": [{"skillId": "7", "chance": 0.0}]},
			{"when": "attack", "skills": [{"skillId": "5", "chance": 1.0}]},
			{"when": "attack", "skills": [{"skillId": "8", "chance": 1.0}, {"skillId": "4", "chance": 1.0}]},
			{"when": "attack", "skills": [{"skillId": "2", "chance": 1.0}]},
		],
	}]
	var _enemies := [{
		"uid": "enemy:t", "side": "red", "name": "木桩", "hp": 200.0, "maxHp": 200.0,
		"atk": 1.0, "def": 0.0, "speed": 1.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"skills": [], "statuses": {},
		"crit": 0.0, "dodge": 0.0,
		"triggers": [
			{"when": "hit", "skills": [{"skillId": "6", "chance": 1.0}]},
		],
	}]
	var _content := {
		"skills": {
			"2": {"id": 2, "name": "附魔火球", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9, "power": 0.0,
				"effects": [{"type": "damage", "ratio": 0.0, "flat": 5}]},
			"4": {"id": 4, "name": "附魔迟缓", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9,
				"effects": [{"type": "status", "status": "slow", "chance": 1.0, "duration": 2, "stacks": 1}]},
			"5": {"id": 5, "name": "附魔回复", "category": "magic", "targetSide": "self",
				"shape": "point", "gridRange": 9, "power": 0.0, "flat": 10,
				"effects": [{"type": "heal", "ratio": 0.0, "flat": 0}]},
			"6": {"id": 6, "name": "附魔受击测试", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9,
				"effects": [{"type": "trueDamage", "ratio": 0.0, "flat": 7}]},
			"7": {"id": 7, "name": "附魔零几率测试", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9,
				"effects": [{"type": "trueDamage", "ratio": 0.0, "flat": 99}]},
			"8": {"id": 8, "name": "附魔测试12", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9,
				"effects": [{"type": "trueDamage", "ratio": 0.0, "flat": 12}]},
		},
		"statuses": {"slow": {"id": "slow", "name": "迟缓"}},
		"combatRules": {"randomRange": 0.0, "minDamage": 1.0, "baseHitRate": 1.0,
			"hitScale": 0.0, "minHitRate": 1.0, "maxHitRate": 1.0,
			"critScale": 0.0, "minCritRate": 0.0, "maxCritRate": 0.0, "counterChance": 1.0},
	}
	_core.Setup(_party, _enemies, _content, 7)
	_core.Occupied.clear()
	var _battlePos := {"hero:c": Vector2i(4, 4), "enemy:t": Vector2i(5, 4)}
	for _unit in _core.Units:
		_unit["pos"] = _battlePos.get(str(_unit.get("uid", "")), Vector2i(-1, -1))
		_core.Occupy(_unit)
	_core.CurrentUid = "hero:c"
	var _events: Array = []
	_core.call("ApplyEnchantTriggers", _core.ByUid["hero:c"], "attack", _core.ByUid["enemy:t"], _events)
	var _target: Dictionary = _core.ByUid["enemy:t"]
	Check(int(_target.get("hp", 200.0)) == 183, "触发：技能12 + 技能5 扣血（%d）" % int(_target.get("hp", 200.0)))
	Check((_target.get("statuses", {}) as Dictionary).has("slow"), "触发：概率状态已附加")
	Check(int(_core.ByUid["hero:c"].get("hp", 0.0)) == 60, "触发：附加技能回复 10（%d）" % int(_core.ByUid["hero:c"].get("hp", 0.0)))
	var _enchantEvents := 0
	var _enchantDamage := 0
	for _event in _events:
		if not (_event is Dictionary):
			continue
		if str((_event as Dictionary).get("type", "")) == "enchant":
			_enchantEvents += 1
		elif str((_event as Dictionary).get("type", "")) == "damage" \
				and bool((_event as Dictionary).get("enchant", false)):
			_enchantDamage += 1
	Check(_enchantEvents >= 4 and _enchantDamage >= 1,
		"HUD：附魔触发事件与附魔伤害标记已产生（事件 %d / 伤害 %d）" % [_enchantEvents, _enchantDamage])
	var _hitSkill := {"id": 9, "name": "受击测试", "shape": "point",
		"effects": [{"type": "damage", "ratio": 0.0, "flat": 1}]}
	_core.call("ApplySkillEffects", _core.ByUid["hero:c"], _target, _hitSkill, _events)
	Check(int(_core.ByUid["hero:c"].get("hp", 0.0)) == 53,
		"受击触发：木桩附魔追加伤害 7（%d）" % int(_core.ByUid["hero:c"].get("hp", 0.0)))
	_core.call("MaybeCounter", _core.ByUid["hero:c"], _target, _events)
	Check(int(_core.ByUid["hero:c"].get("hp", 0.0)) == 52,
		"反击：木桩普攻命中扣 1（%d）" % int(_core.ByUid["hero:c"].get("hp", 0.0)))


## 技能等级：主动释放按角色掌握的最高等级放大，附魔触发按附魔数据配置的等级放大。
func ProbeSkillLevels() -> void:
	var _meta = Kernel.GetService("meta")
	# 附魔数据等级带入触发列表，缺省为 1 .
	var _stats: Dictionary = {}
	var _mods: Array = []
	var _triggers: Array = []
	_meta.ApplyAffixDef({"name": "测试触发", "trigger": "attack", "mods": {},
		"skills": [{"skillId": "2", "chance": 1.0, "level": 3}, {"skillId": "4", "chance": 0.5},
			{"skillId": "5", "chance": 1.0, "level": 0}]},
		_stats, _mods, _triggers)
	var _rows: Array = (_triggers[0] as Dictionary).get("skills", []) if not _triggers.is_empty() else []
	Check(_rows.size() == 3 and int((_rows[0] as Dictionary).get("level", 0)) == 3
		and int((_rows[1] as Dictionary).get("level", 0)) == 1
		and int((_rows[2] as Dictionary).get("level", 0)) == 1,
		"附魔数据：触发技能等级带入触发列表，未填与小于 1 都按 1")
	# 战斗核心：同一技能 Lv.3 主动释放、Lv.2 附魔触发 .
	var _skill := {"id": 2, "name": "等级测试斩", "category": "physical", "targetSide": "enemy",
		"shape": "point", "gridRange": 9, "power": 1.0, "flat": 10,
		"effects": [{"type": "damage", "ratio": 1.0, "flat": 10}]}
	var _rules := {"randomRange": 0.0, "minDamage": 1.0, "baseHitRate": 1.0,
		"hitScale": 0.0, "minHitRate": 1.0, "maxHitRate": 1.0,
		"critScale": 0.0, "minCritRate": 0.0, "maxCritRate": 0.0, "counterChance": 0.0,
		"skillLevelBonus": 0.1}
	var _core = GRID_BATTLE_SCRIPT.new()
	var _hero := {"uid": "hero:s", "side": "blue", "name": "等级测试者", "hp": 100.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 10.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "statuses": {},
		"skills": [{"id": "2", "level": 1}, {"id": "2", "level": 3}],
		"triggers": [{"when": "attack", "skills": [{"skillId": "2", "chance": 1.0, "level": 2}]}]}
	var _foe := {"uid": "enemy:s", "side": "red", "name": "等级木桩", "hp": 200.0, "maxHp": 200.0,
		"atk": 1.0, "def": 0.0, "speed": 1.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {}}
	_core.Setup([_hero], [_foe], {"skills": {"2": _skill}, "statuses": {}, "combatRules": _rules}, 7)
	_core.Occupied.clear()
	var _positions := {"hero:s": Vector2i(4, 4), "enemy:s": Vector2i(5, 4)}
	for _unit in _core.Units:
		_unit["pos"] = _positions.get(str(_unit.get("uid", "")), Vector2i(-1, -1))
		_core.Occupy(_unit)
	Check(_core.SkillLevelFor(_core.ByUid["hero:s"], "2") == 3, "技能等级：同技能多条取最高等级")
	Check(_core.SkillLevelFor({"skills": [{"id": "2", "level": 0}]}, "2") == 1, "技能等级：小于 1 按 1 计算")
	_core.CurrentUid = "hero:s"
	_core.UseSkill("2", "enemy:s")
	# 主动 Lv.3：10 × 1.2 + 12 = 24；攻击触发 Lv.2：10 × 1.1 + 11 = 22 .
	Check(int(_core.ByUid["enemy:s"].get("hp", 200.0)) == 154,
		"技能等级：主动释放按最高等级放大，附魔触发按附魔等级放大（剩余 %d）" % int(_core.ByUid["enemy:s"].get("hp", 200.0)))
	# 技能表自身等级作为主动释放基线：角色掌握 1 级也按技能表 3 级算 .
	_core.skillBook["2"]["level"] = 3
	Check(_core.SkillLevelFor({"skills": [{"id": "2", "level": 1}]}, "2") == 3,
		"技能等级：技能表自身等级作为基线（实测 Lv.%d）" % _core.SkillLevelFor({"skills": [{"id": "2", "level": 1}]}, "2"))
	_core.skillBook["2"]["level"] = 1
	# 角色数据：技能配置为技能到等级映射，独立等级写入角色单位 .
	var _data = Kernel.GetService("data")
	var _heroDef: Dictionary = _data.Hero("剑客")
	var _heroSkills: Variant = _heroDef.get("skills", null)
	Check(_heroSkills is Dictionary and not (_heroSkills as Dictionary).is_empty(), "角色数据：技能配置为技能到等级映射")
	if _heroSkills is Dictionary:
		var _skillKey: Variant = null
		for _rawKey in (_heroSkills as Dictionary).keys():
			if str(_rawKey) == "2":
				_skillKey = _rawKey
		Check(_skillKey != null, "角色数据：剑客技能配置含烈焰斩")
		if _skillKey != null:
			var _oldLevel: Variant = (_heroSkills as Dictionary)[_skillKey]
			(_heroSkills as Dictionary)[_skillKey] = 4
			var _jkUnit: Dictionary = _meta.BuildHeroUnit("剑客")
			(_heroSkills as Dictionary)[_skillKey] = _oldLevel
			var _gotLevel := 0
			for _rawEntry in _jkUnit.get("skills", []):
				if _rawEntry is Dictionary and str((_rawEntry as Dictionary).get("id", "")) == "2":
					_gotLevel = int((_rawEntry as Dictionary).get("level", 0))
			Check(_gotLevel == 4, "角色数据：独立技能等级写入角色单位（实测 Lv.%d）" % _gotLevel)


## 反击释放配置的反击技能：攻击技能打回原攻击者，治疗技能作用于自身。
func ProbeCounterSkill() -> void:
	var _core = GRID_BATTLE_SCRIPT.new()
	var _hero := {
		"uid": "hero:p", "side": "blue", "name": "进攻者", "hp": 100.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 10.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {},
	}
	var _enemy := {
		"uid": "enemy:q", "side": "red", "name": "反击者", "hp": 60.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 5.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [{"id": "2"}, {"id": "3"}],
		"counterSkillId": "2", "statuses": {},
	}
	var _content := {
		"skills": {
			"2": {"id": 2, "name": "反击斩", "category": "physical", "targetSide": "enemy",
				"shape": "point", "power": 0.0,
				"effects": [{"type": "damage", "ratio": 0.0, "flat": 5}]},
			"3": {"id": 3, "name": "自愈", "category": "magic", "targetSide": "self",
				"shape": "point", "power": 0.0, "flat": 15,
				"effects": [{"type": "heal", "ratio": 0.0, "flat": 0}]},
		},
		"statuses": {},
		"combatRules": {"randomRange": 0.0, "minDamage": 1.0, "baseHitRate": 1.0,
			"hitScale": 0.0, "minHitRate": 1.0, "maxHitRate": 1.0,
			"critScale": 0.0, "minCritRate": 0.0, "maxCritRate": 0.0, "counterChance": 1.0},
	}
	_core.Setup([_hero], [_enemy], _content, 7)
	_core.Occupied.clear()
	var _positions := {"hero:p": Vector2i(4, 4), "enemy:q": Vector2i(5, 4)}
	for _unit in _core.Units:
		_unit["pos"] = _positions.get(str(_unit.get("uid", "")), Vector2i(-1, -1))
		_core.Occupy(_unit)
	_core.CurrentUid = "hero:p"
	var _events: Array = []
	_core.call("MaybeCounter", _core.ByUid["hero:p"], _core.ByUid["enemy:q"], _events)
	var _counterFlagged := false
	for _event in _events:
		if _event is Dictionary and bool((_event as Dictionary).get("counter", false)) \
				and str((_event as Dictionary).get("type", "")) == "damage":
			_counterFlagged = true
	Check(int(_core.ByUid["hero:p"].get("hp", 100.0)) == 95 and _counterFlagged,
		"反击技能：用配置的攻击技能打回原攻击者（%d）" % int(_core.ByUid["hero:p"].get("hp", 100.0)))
	_core.ByUid["hero:p"]["hp"] = 100.0
	_core.ByUid["enemy:q"]["hp"] = 60.0
	_core.ByUid["enemy:q"]["counterSkillId"] = "3"
	var _healEvents: Array = []
	_core.call("MaybeCounter", _core.ByUid["hero:p"], _core.ByUid["enemy:q"], _healEvents)
	Check(int(_core.ByUid["enemy:q"].get("hp", 0.0)) == 75
		and int(_core.ByUid["hero:p"].get("hp", 0.0)) == 100,
		"反击技能：治疗类技能只作用于自身（敌 %d / 我 %d）" % [
			int(_core.ByUid["enemy:q"].get("hp", 0.0)), int(_core.ByUid["hero:p"].get("hp", 0.0))])


## 范围技能：每个敌方目标各自独立结算一次附魔（不合并，不重复范围放大）。
func ProbeAttackPerTarget() -> void:
	var _core = GRID_BATTLE_SCRIPT.new()
	var _hero := {
		"uid": "hero:a", "side": "blue", "name": "群攻者", "hp": 100.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 10.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [{"id": "1"}], "statuses": {},
		"triggers": [
			{"when": "attack", "skills": [{"skillId": "9", "chance": 1.0}]},
		],
	}
	var _foeA := {
		"uid": "enemy:a", "side": "red", "name": "敌一", "hp": 100.0, "maxHp": 100.0,
		"atk": 1.0, "def": 0.0, "speed": 1.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {},
	}
	var _foeB := {
		"uid": "enemy:b", "side": "red", "name": "敌二", "hp": 100.0, "maxHp": 100.0,
		"atk": 1.0, "def": 0.0, "speed": 1.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {},
	}
	var _skill := {"id": 1, "name": "群体斩", "category": "physical", "target": "enemy",
		"targetSide": "enemy", "shape": "all", "gridRange": 9, "maxTargets": 9, "power": 0.0,
		"effects": [{"type": "damage", "ratio": 0.0, "flat": 0}]}
	var _enchantSkill := {"id": 9, "name": "附魔真伤5", "category": "magic", "targetSide": "enemy",
		"shape": "point", "gridRange": 9,
		"effects": [{"type": "trueDamage", "ratio": 0.0, "flat": 5}]}
	_core.Setup([_hero], [_foeA, _foeB], {
		"skills": {"1": _skill, "9": _enchantSkill}, "statuses": {},
		"combatRules": {"randomRange": 0.0, "minDamage": 1.0, "critScale": 0.0,
			"minCritRate": 0.0, "maxCritRate": 0.0, "counterChance": 0.0},
	}, 7)
	_core.Occupied.clear()
	var _positions := {"hero:a": Vector2i(4, 4), "enemy:a": Vector2i(6, 4), "enemy:b": Vector2i(7, 4)}
	for _unit in _core.Units:
		var _pos: Vector2i = _positions.get(str(_unit.get("uid", "")), Vector2i(-1, -1))
		_unit["pos"] = _pos
		_core.Occupy(_unit)
	_core.CurrentUid = "hero:a"
	_core.UseSkill("1")
	Check(int(_core.ByUid["enemy:a"].get("hp", 100.0)) == 94,
		"范围附魔：敌一单独结算 1+5（%d）" % int(_core.ByUid["enemy:a"].get("hp", 100.0)))
	Check(int(_core.ByUid["enemy:b"].get("hp", 100.0)) == 94,
		"范围附魔：敌二单独结算 1+5（%d）" % int(_core.ByUid["enemy:b"].get("hp", 100.0)))


## 真实链路：养成数据穿装备并附魔 → 真实 BattleService 建战斗 → 英雄抬手命中触发附加技能。
func ProbeRealBattleChain() -> void:
	ResetSave()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	_data.AddItem("青锋剑", 1)
	var _uid := FindUid(_data, "青锋剑")
	var _worn: Dictionary = await _meta.EquipFromStack("剑客", _uid)
	Check(bool(_worn.get("ok", false)), "实战：武器已穿戴")
	var _equipUid := str(_worn.get("uid", ""))
	var _ench: Dictionary = _meta.ApplyEnchant(_equipUid, "主手武器·触发效果")
	Check(bool(_ench.get("ok", false)), "实战：附魔已写入装备")
	var _party: Array = _meta.BuildWorldParty()
	var _heroUnit := HeroUnit(_party, "剑客")
	var _hasAttach := false
	for _trigger in _heroUnit.get("triggers", []):
		if not (_trigger is Dictionary):
			continue
		if str((_trigger as Dictionary).get("when", "")) != "attack":
			continue
		for _row in (_trigger as Dictionary).get("skills", []):
			if _row is Dictionary and str((_row as Dictionary).get("skillId", "")) == "2":
				_hasAttach = true
	Check(_hasAttach, "实战：世界队伍单位带上了附魔附加技能")
	var _battle = Kernel.GetService("battle")
	var _built: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": _party, "enemies": ["白泽"], "level": 1, "seed": 7,
	}, true)
	Check(bool(_built.get("ok", false)), "实战：真实战斗服务建成")
	if not bool(_built.get("ok", false)):
		return
	var _runtime = _built.get("runtime")
	var _heroUid := str(_heroUnit.get("uid", ""))
	var _hero: Dictionary = _runtime.ByUid.get(_heroUid, {})
	Check(not _hero.is_empty(), "实战：战斗核心里找到该英雄")
	var _foe: Dictionary = {}
	for _key in _runtime.ByUid.keys():
		var _unit: Dictionary = _runtime.ByUid[_key]
		if str(_unit.get("side", "")) == "red":
			_foe = _unit
			break
	Check(not _foe.is_empty(), "实战：战斗核心里有敌人")
	if _hero.is_empty() or _foe.is_empty():
		return
	# 只改运行态副本的几率，避免 30% 随机让探针不稳定。
	for _trigger in _hero.get("triggers", []):
		if not (_trigger is Dictionary):
			continue
		for _row in (_trigger as Dictionary).get("skills", []):
			if _row is Dictionary and str((_row as Dictionary).get("skillId", "")) == "2":
				(_row as Dictionary)["chance"] = 1.0
	_runtime.Occupied.clear()
	_hero["pos"] = Vector2i(4, 4)
	_foe["pos"] = Vector2i(5, 4)
	_runtime.Occupy(_hero)
	_runtime.Occupy(_foe)
	var _skillId := ""
	for _entry in _hero.get("skills", []):
		if not (_entry is Dictionary):
			continue
		var _entryId := str((_entry as Dictionary).get("id", ""))
		if not _runtime.skillBook.get(_entryId, {}).is_empty():
			_skillId = _entryId
			break
	Check(not _skillId.is_empty(), "实战：英雄有可用技能")
	if _skillId.is_empty():
		return
	_runtime.CurrentUid = _heroUid
	var _beforeHp := float(_foe.get("hp", 0.0))
	var _battleEvents: Array = _runtime.UseSkill(_skillId, str(_foe.get("uid", "")))
	var _afterHp := float(_foe.get("hp", 0.0))
	var _hasEnchantEvent := false
	var _seenEnchant := false
	var _attackBeforeEnchant := false
	for _event in _battleEvents:
		if not (_event is Dictionary):
			continue
		var _eventData: Dictionary = _event
		if str(_eventData.get("type", "")) == "enchant":
			_hasEnchantEvent = true
			_seenEnchant = true
		elif str(_eventData.get("type", "")) == "damage" and not bool(_eventData.get("enchant", false)) \
				and not _seenEnchant:
			_attackBeforeEnchant = true
	Check(_hasEnchantEvent, "实战：战斗事件流带附魔标识")
	Check(_attackBeforeEnchant, "实战：普通攻击伤害先结算，附魔后触发")
	var _logFound := false
	for _line in _runtime.battleLog:
		if str(_line).contains("触发「烈焰斩」"):
			_logFound = true
			break
	Check(_logFound and _beforeHp - _afterHp > 0.0,
		"实战：真实战斗命中后触发附魔技能（掉血 %.0f）" % (_beforeHp - _afterHp))


## 剑客初始全套：14 部位都有装备与附魔，攻击/受击/属性分开，受击三类效果齐。
func ProbeSwordStarterLoadout() -> void:
	ResetSave()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	await _meta.call("SeedSwordStarterLoadout")
	var _equipped: Dictionary = _meta.Equipped("剑客")
	var _slots := ["weapon", "weaponOff", "helmet", "shoulderL", "shoulderR", "armor",
		"gloveL", "gloveR", "belt", "legs", "boots", "necklace", "ring", "bracelet"]
	var _missing: Array = []
	var _attackCount := 0
	var _hitCount := 0
	var _attributeCount := 0
	var _hitSkillIds: Array = []
	var _skillRefs: Array = []
	for _slot in _slots:
		var _uid := str(_equipped.get(_slot, ""))
		if _uid.is_empty():
			_missing.append(_slot)
			continue
		var _instance: Dictionary = _meta.EquipmentInstance(_uid)
		var _enchantId := str(_instance.get("enchantId", ""))
		if _enchantId.is_empty():
			_missing.append(_slot)
			continue
		var _enchantDef: Dictionary = _data.Affix(_enchantId)
		if _enchantDef.is_empty():
			_missing.append(_slot)
			continue
		var _skills: Array = _enchantDef.get("skills", [])
		if _skills.is_empty():
			_attributeCount += 1
			continue
		var _when := str(_enchantDef.get("trigger", ""))
		if _when == "attack":
			_attackCount += 1
		elif _when == "hit":
			_hitCount += 1
		for _row in _skills:
			if _row is Dictionary:
				var _skillId := str((_row as Dictionary).get("skillId", ""))
				_skillRefs.append(_skillId)
				if _when == "hit":
					_hitSkillIds.append(_skillId)
	Check(_missing.is_empty(), "初始装备：剑客 14 部位全部有附魔（缺 %s）" % str(_missing))
	Check(_attackCount == 3 and _hitCount == 2 and _attributeCount == 9,
		"初始装备：攻击 %d / 受击 %d / 属性 %d 分开配置" % [_attackCount, _hitCount, _attributeCount])
	Check(_hitSkillIds.has("2") and _hitSkillIds.has("4"),
		"初始装备：受击引用真实技能（反烈焰斩/回春诀）（%s）" % str(_hitSkillIds))
	var _badSkillRefs: Array = []
	for _skillId in _skillRefs:
		if _data.Skill(_skillId).is_empty():
			_badSkillRefs.append(_skillId)
	Check(_badSkillRefs.is_empty(), "初始装备：附加技能全部来自技能表（坏引用 %s）" % str(_badSkillRefs))


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func HeroUnit(party: Array, heroId: String) -> Dictionary:
	for _raw in party:
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == heroId:
			return _raw
	return {}


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
