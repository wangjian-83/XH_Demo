class_name BattleFormula
extends RefCounted

# 战斗数值计算。公式由 combatRules.json 提供。
# 兼容概率型 crit/dodge 与点数型词条 .

# 缺省公式参数 .
const DEFAULTS := {
	# 命中与闪避参数 .
	"baseHitRate": 0.95,
	"hitScale": 0.001,
	"minHitRate": 0.05,
	"maxHitRate": 1.0,
	"maxDodge": 0.75,
	# 格挡参数 .
	"blockScale": 0.001,
	"maxBlockRate": 0.75,
	"blockDamageMultiplier": 0.25,
	# 防御减伤方式与系数 .
	"defenseMode": "Divide",
	"defenseK": 100.0,
	# 暴击倍率与概率参数 .
	"baseCritMultiplier": 1.5,
	"critScale": 0.001,
	"minCritRate": 0.0,
	"maxCritRate": 1.0,
	"minCritMultiplier": 1.0,
	# 伤害浮动与最低保底 .
	"randomRange": 0.05,
	"healRandomRange": 0.0,
	"minDamage": 1.0,
	# 技能等级每高 1 级的伤害与治疗数值加成 .
	"skillLevelBonus": 0.1,
	# 异常状态概率上下限 .
	"minAbnormalChance": 0.0,
	"maxAbnormalChance": 1.0,
	# 回复与吸血上限 .
	"maxRecoveryRate": 3.0,
	"maxLifestealRate": 1.0,
}


# 伤害结算: 命中, 格挡, 基础伤害, 防御, 暴击, 减伤, 浮动, 保底 .
static func Damage(attacker: Dictionary, defender: Dictionary, skill: Dictionary, rng: RandomNumberGenerator, mods: Array = [], rules: Dictionary = {}) -> Dictionary:
	# 空随机源回退固定种子 .
	var _rollRng := RngOrSeeded(rng)
	# 是否真实伤害, 跳过命中与防御 .
	var _trueDamage := bool(skill.get("trueDamage", false))
	# 命中率, 真伤固定为 1 .
	var _hitRate := 1.0
	# 格挡率 .
	var _blockRate := 0.0
	# 本次是否被格挡 .
	var _blocked := false
	# 本次是否暴击 .
	var _crit := false
	if not _trueDamage:
		_hitRate = HitChance(attacker, defender, skill, rules)
		if not Roll(_hitRate, _rollRng):
			# 命中失败时判断是闪避还是未命中 .
			var _evaded := float(defender.get("dodge", 0.0)) > 0.0 or float(defender.get("evade", 0.0)) > float(attacker.get("hit", 0.0))
			return {
				"amount": 0,
				"hit": false,
				"crit": false,
				"blocked": false,
				# 闪避与未命中标记 .
				"dodged": _evaded,
				"evaded": _evaded,
				"missed": true,
				"trueDamage": false,
				"raw": 0.0,
				"hitChance": _hitRate,
				"blockChance": 0.0,
			}
		# 命中后再判格挡 .
		_blockRate = BlockChance(attacker, defender, rules)
		_blocked = Roll(_blockRate, _rollRng)

	# 取哪个属性作为伤害来源 .
	var _powerKey := str(skill.get("powerFrom", "atk"))
	# 来源属性值, 缺省回退攻击 .
	var _power := float(attacker.get(_powerKey, attacker.get("atk", 0.0)))
	# 技能倍率 .
	var _ratio := float(skill.get("power", skill.get("ratio", 1.0)))
	# 固定加值 .
	var _flat := float(skill.get("flat", 0.0))
	# 伤害基数 .
	var _base := maxf(0.0, _power * _ratio + _flat)
	_base *= 1.0 + SkillBonus(skill, mods)
	if not _trueDamage:
		_base = ApplyDefense(_base, maxf(0.0, float(defender.get("def", defender.get("defend", 0.0)))), rules)
		# 技能附加暴击率 .
		var _bonusCrit := float(skill.get("bonusCritRate", skill.get("critRate", 0.0)))
		if Roll(CritChance(attacker, defender, _bonusCrit, rules), _rollRng):
			_crit = true
			_base *= CritMultiplier(attacker, defender, float(skill.get("critDamageBonus", 0.0)), rules)
		if _blocked:
			_base *= maxf(0.0, float(Rule(rules, "blockDamageMultiplier")))

	# 攻击方伤害加成 .
	var _outgoing := float(attacker.get("damageBonus", 0.0))
	# 防守方伤害减免 .
	var _incoming := float(defender.get("damageReduction", 0.0))
	_base *= maxf(0.0, 1.0 + _outgoing - _incoming)
	# 伤害随机浮动幅度 .
	var _randomRange := maxf(0.0, float(Rule(rules, "randomRange")))
	_base *= _rollRng.randf_range(1.0 - _randomRange, 1.0 + _randomRange)
	# 最低伤害保底 .
	var _minimum := maxf(0.0, float(Rule(rules, "minDamage")))
	# 取整得到最终伤害 .
	var _amount := roundi(maxf(_minimum, _base))
	return {
		"amount": _amount,
		"hit": true,
		"crit": _crit,
		"blocked": _blocked,
		# 返回命中, 暴击, 格挡与概率 .
		"dodged": false,
		"trueDamage": _trueDamage,
		"raw": _base,
		"hitChance": _hitRate,
		"blockChance": _blockRate,
	}


# 命中率 .
static func HitChance(attacker: Dictionary, defender: Dictionary, skill: Dictionary, rules: Dictionary = {}) -> float:
	# 基础命中率 .
	var _rate := float(Rule(rules, "baseHitRate"))
	_rate += (float(attacker.get("hit", 0.0)) - float(defender.get("evade", 0.0))) * float(Rule(rules, "hitScale"))
	# dodge 是旧概率字段, evade 是点数型字段 .
	_rate += float(attacker.get("hitRateBonus", 0.0)) - clampf(float(defender.get("dodge", 0.0)), 0.0, float(Rule(rules, "maxDodge")))
	_rate += float(skill.get("hitRateBonus", 0.0))
	return clampf(_rate, float(Rule(rules, "minHitRate")), float(Rule(rules, "maxHitRate")))


# 格挡率 .
static func BlockChance(attacker: Dictionary, defender: Dictionary, rules: Dictionary = {}) -> float:
	# 格挡点数减去破格挡 .
	var _points := float(defender.get("block", 0.0)) - float(attacker.get("blockBreak", 0.0))
	# 点数换算成格挡率 .
	var _rate := _points * float(Rule(rules, "blockScale"))
	_rate += float(defender.get("blockRateBonus", 0.0)) - float(attacker.get("blockRateReduction", 0.0))
	return clampf(_rate, 0.0, float(Rule(rules, "maxBlockRate")))


# 暴击率 .
static func CritChance(attacker: Dictionary, defender: Dictionary, bonusRate: float = 0.0, rules: Dictionary = {}) -> float:
	# 暴击点数差换算的暴击率 .
	var _pointRate := (float(attacker.get("critRating", 0.0)) - float(defender.get("critResist", 0.0))) * float(Rule(rules, "critScale"))
	# 直接概率字段的暴击率 .
	var _directRate := float(attacker.get("crit", 0.0)) - float(defender.get("critResistRate", 0.0))
	# 点数部分不小于 0, 再加直接与附加部分 .
	var _rate := maxf(0.0, _pointRate) + _directRate + bonusRate
	return clampf(_rate, float(Rule(rules, "minCritRate")), float(Rule(rules, "maxCritRate")))


# 暴击倍率 .
static func CritMultiplier(attacker: Dictionary, defender: Dictionary, skillBonus: float = 0.0, rules: Dictionary = {}) -> float:
	# crit_damage 是总倍率, crit_damage_bonus 走加算 .
	var _base := float(attacker.get("critDamage", Rule(rules, "baseCritMultiplier")))
	# 额外暴击伤害加成与减免 .
	var _extra := float(attacker.get("critDamageBonus", 0.0)) + skillBonus - float(defender.get("critDamageReduction", 0.0))
	return maxf(float(Rule(rules, "minCritMultiplier")), _base + _extra)


# 防御减伤 .
static func ApplyDefense(raw: float, defense: float, rules: Dictionary = {}) -> float:
	if raw <= 0.0:
		return 0.0
	# 防御值不为负 .
	var _safeDefense := maxf(0.0, defense)
	if str(Rule(rules, "defenseMode")).to_lower() == "subtract":
		return maxf(0.0, raw - _safeDefense)
	# 除法的防御系数 .
	var _k := maxf(1.0, float(Rule(rules, "defenseK")))
	return raw * _k / (_k + _safeDefense)


# 治疗结算, 未配 heal 属性时回退 atk .
static func Heal(caster: Dictionary, target: Dictionary, skill: Dictionary, rng: RandomNumberGenerator, mods: Array = [], rules: Dictionary = {}) -> Dictionary:
	# 空随机源回退固定种子 .
	var _rollRng := RngOrSeeded(rng)
	# 默认按治疗属性算 .
	var _powerKey := str(skill.get("powerFrom", "heal"))
	# 来源属性值, 缺省回退攻击 .
	var _power := float(caster.get(_powerKey, caster.get("atk", 0.0)))
	# 技能倍率 .
	var _ratio := float(skill.get("power", skill.get("ratio", 1.0)))
	# 固定加值 .
	var _flat := float(skill.get("flat", 0.0))
	# 治疗基数 .
	var _base := _power * _ratio + _flat
	_base *= 1.0 + SkillBonus(skill, mods)
	_base *= maxf(0.0, 1.0 + float(caster.get("healBonus", 0.0)) - float(target.get("healReduction", 0.0)))
	# 治疗随机浮动幅度 .
	var _randomRange := maxf(0.0, float(Rule(rules, "healRandomRange")))
	if _randomRange > 0.0:
		_base *= _rollRng.randf_range(1.0 - _randomRange, 1.0 + _randomRange)
	# 取整, 不小于 0 .
	var _amount := maxi(0, roundi(maxf(0.0, _base)))
	if _base > 0.0:
		_amount = maxi(1, _amount)
	return {"amount": _amount, "raw": _base, "hit": true, "crit": false, "dodged": false}


# 按技能等级放大技能数值：等级 1 为基准，每高 1 级按规则加成放大伤害与治疗的倍率/固定值 .
static func ScaleSkill(skill: Dictionary, level: int, rules: Dictionary = {}) -> Dictionary:
	if level <= 1 or skill.is_empty():
		return skill
	# 每级加成比例 .
	var _step := float(Rule(rules, "skillLevelBonus"))
	if _step == 0.0:
		return skill
	# 等级倍率 .
	var _mult := 1.0 + _step * float(level - 1)
	# 放大后的技能副本 .
	var _scaled: Dictionary = skill.duplicate(true)
	if _scaled.has("power"):
		_scaled["power"] = float(_scaled.get("power", 1.0)) * _mult
	if _scaled.has("flat"):
		_scaled["flat"] = float(_scaled.get("flat", 0.0)) * _mult
	# 放大伤害与治疗效果的倍率/固定值 .
	var _effects: Variant = _scaled.get("effects", [])
	if _effects is Array:
		for _raw in (_effects as Array):
			if not (_raw is Dictionary):
				continue
			# 当前效果 .
			var _effect: Dictionary = _raw
			if not (str(_effect.get("type", "")).to_lower() in ["damage", "truedamage", "heal"]):
				continue
			if _effect.has("ratio"):
				_effect["ratio"] = float(_effect.get("ratio", 1.0)) * _mult
			if _effect.has("flat"):
				_effect["flat"] = float(_effect.get("flat", 0.0)) * _mult
	return _scaled


# 状态命中率 .
static func StatusChance(attacker: Dictionary, defender: Dictionary, statusId: String, baseChance: float, rules: Dictionary = {}, chanceMod: float = 0.0) -> float:
	# 状态 id 小写形式 .
	var _key := statusId.to_lower()
	# 基础概率加外接修正 .
	var _chance := baseChance + chanceMod
	_chance += float(attacker.get("statusChanceBonus", 0.0))
	_chance += float(attacker.get("dealAbnormal", 0.0)) + float(attacker.get("dealStatus", 0.0))
	_chance += float(attacker.get("deal" + _key.to_pascal_case(), 0.0))
	_chance -= float(defender.get("takeAbnormal", 0.0)) + float(defender.get("statusResist", 0.0))
	_chance -= float(defender.get("take" + _key.to_pascal_case(), 0.0)) + float(defender.get("resist" + _key.to_pascal_case(), 0.0))
	return clampf(_chance, float(Rule(rules, "minAbnormalChance")), float(Rule(rules, "maxAbnormalChance")))


# 状态持续回合 .
static func ResolveDuration(caster: Dictionary, duration: float, flatBonus: float = 0.0) -> int:
	# 时长按施法者效果延长属性放大 .
	var _scaled := duration * (1.0 + float(caster.get("effectDuration", 0.0))) + flatBonus
	return maxi(0, roundi(_scaled))


# 吸血量 .
static func Lifesteal(attacker: Dictionary, actualDamage: float, rules: Dictionary = {}) -> int:
	if actualDamage <= 0.0:
		return 0
	# 吸血率, 夹在 0 与上限之间 .
	var _rate := clampf(float(attacker.get("blood", attacker.get("lifesteal", 0.0))), 0.0, float(Rule(rules, "maxLifestealRate")))
	return maxi(0, roundi(actualDamage * _rate))


# 回复量 .
static func Regen(unit: Dictionary, baseAmount: float, rules: Dictionary = {}) -> int:
	if baseAmount <= 0.0:
		return 0
	# 回复修正, 夹在负一与规则上限之间 .
	var _recovery := clampf(float(unit.get("recovery", 0.0)), -1.0, float(Rule(rules, "maxRecoveryRate")))
	return maxi(0, roundi(baseAmount * (1.0 + _recovery)))


# 反伤量 .
static func Reflect(defender: Dictionary, damageAmount: int) -> int:
	# 反伤比例 .
	var _ratio := maxf(0.0, float(defender.get("thorns", 0.0)))
	if _ratio <= 0.0 or damageAmount <= 0:
		return 0
	return maxi(1, roundi(float(damageAmount) * _ratio))


# 技能伤害词条加成 .
static func SkillBonus(skill: Dictionary, mods: Array) -> float:
	# 技能标签列表 .
	var _tags: Array = []
	# 原始标签字段, 可能是数组或单个字符串 .
	var _rawTags: Variant = skill.get("tags", [])
	if _rawTags is Array:
		_tags = _rawTags
	elif _rawTags is String:
		_tags = [_rawTags]
	# 加成合计 .
	var _total := 0.0
	# 逐条词条筛选 .
	for _rawMod in mods:
		if not (_rawMod is Dictionary):
			continue
		# 当前词条 .
		var _mod: Dictionary = _rawMod
		if str(_mod.get("type", "")) != "skillDamage":
			continue
		# 词条限定标签, 空表示通用 .
		var _tag := str(_mod.get("tag", ""))
		if _tag.is_empty() or _tags.has(_tag):
			_total += float(_mod.get("value", 0.0))
	return _total


# 取规则值, 缺省回退 DEFAULTS .
static func Rule(rules: Dictionary, key: String) -> Variant:
	return rules.get(key, DEFAULTS.get(key))


# 空随机数发生器回退固定种子 .
static func RngOrSeeded(rng: RandomNumberGenerator) -> RandomNumberGenerator:
	if rng != null:
		return rng
	# 新建固定种子发生器 .
	var _fallback := RandomNumberGenerator.new()
	_fallback.seed = 0
	return _fallback


# 按概率掷一次 .
static func Roll(chance: float, rng: RandomNumberGenerator) -> bool:
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	return rng.randf() < chance
