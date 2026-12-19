class_name BattleStatusService
extends RefCounted

# 状态实例与回合行为, 状态定义由数据驱动 .
# 实例只存层数, 时长与来源 .

# 缺省最大层数 .
const DEFAULT_MAX_STACKS := 99


# 取状态定义, 兼容字典与数组两种表 .
static func StatusDef(defs: Variant, statusId: String) -> Dictionary:
	if defs == null or statusId.is_empty():
		return {}
	if defs is Dictionary:
		# 字典表按 id 直接取 .
		var _entry: Variant = (defs as Dictionary).get(statusId, {})
		return _entry as Dictionary if _entry is Dictionary else {}
	if defs is Array:
		# 数组表逐行匹配身份 .
		for _raw in defs:
			if _raw is Dictionary and RowMatches(_raw as Dictionary, statusId):
				return _raw as Dictionary
	return {}


# 状态行身份: tag 到名称到 id .
static func RowMatches(row: Dictionary, statusId: String) -> bool:
	# 依次比对三种身份字段 .
	for _key in ["tag", "name", "id"]:
		if str(row.get(_key, "")).strip_edges() == statusId:
			return true
	return false


# 施加状态, 按定义决定叠层, 重复施加刷新时长 .
static func Apply(unit: Dictionary, statusId: String, defs: Variant, duration: int = 1, stacks: int = 1, metadata: Dictionary = {}) -> Dictionary:
	if unit.is_empty() or statusId.is_empty() or float(unit.get("hp", 0.0)) <= 0.0:
		return {"applied": false, "status": statusId, "stacks": 0, "duration": 0, "added": 0, "maxStacks": 0}
	# 状态定义 .
	var _def := StatusDef(defs, statusId)
	# 定义里配置的最大层数 .
	var _configuredMax := int(_def.get("maxStacks", 1))
	# 是否可叠层, 未配置时看最大层数 .
	var _stackable := bool(_def.get("stackable", _configuredMax > 1))
	# 可叠层且未限定上限时用缺省 99 .
	var _maxStacks := DEFAULT_MAX_STACKS if _stackable and _configuredMax <= 0 else maxi(1, _configuredMax)
	if not _stackable:
		_maxStacks = 1
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 已有状态实例 .
	var _current: Dictionary = _statuses.get(statusId, {})
	# 原有层数 .
	var _oldStacks := int(_current.get("stacks", 0))
	# 本次要加的层数 .
	var _addCount := maxi(1, stacks) if _stackable else 1
	# 叠层后夹在上下限内 .
	var _newStacks := clampi(_oldStacks + _addCount, 1, _maxStacks)
	# 新时长至少 1 回合 .
	var _newDuration := maxi(1, duration)
	if _oldStacks > 0:
		_newDuration = maxi(int(_current.get("duration", 0)), _newDuration)
	# 复制旧实例, 保留来源等附加字段 .
	var _instance := _current.duplicate(true)
	_instance["stacks"] = _newStacks
	_instance["duration"] = _newDuration
	# 写入本次施加带的附加字段 .
	for _key in metadata.keys():
		_instance[str(_key)] = metadata[_key]
	_statuses[statusId] = _instance
	unit["statuses"] = _statuses
	return {
		# 返回施加后的层数与时长 .
		"applied": true,
		"status": statusId,
		"stacks": _newStacks,
		"duration": _newDuration,
		"added": _newStacks - _oldStacks,
		"maxStacks": _maxStacks,
	}


# 回合开始结算持续伤害并递减时长, 行动锁保留到跳过行动 .
static func TickRound(unit: Dictionary, defs: Variant) -> Array:
	# 结算结果列表 .
	var _result: Array = []
	if unit.is_empty() or float(unit.get("hp", 0.0)) <= 0.0:
		return _result
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 遍历状态副本, 便于边算边删 .
	for _rawId in _statuses.keys().duplicate():
		# 状态 id .
		var _statusId := str(_rawId)
		# 状态实例 .
		var _entry: Dictionary = _statuses.get(_statusId, {})
		# 层数 .
		var _stacks := maxi(1, int(_entry.get("stacks", 1)))
		# 剩余时长 .
		var _duration := maxi(1, int(_entry.get("duration", 1)))
		# 状态定义 .
		var _def := StatusDef(defs, _statusId)
		# 按最大生命比例掉血 .
		var _tickRatio := maxf(0.0, float(_entry.get("tickRatio", _def.get("tick", 0.0))))
		# 按固定值掉血 .
		var _tickValue := maxf(0.0, float(_entry.get("tickValue", _def.get("tickValue", 0.0))))
		# 本次持续伤害 .
		var _damage := 0
		if _tickRatio > 0.0:
			_damage += maxi(1, roundi(float(unit.get("maxHp", 0.0)) * _tickRatio * float(_stacks)))
		if _tickValue > 0.0:
			_damage += maxi(1, roundi(_tickValue * float(_stacks)))
		# 本次是否到期移除 .
		var _expired := false
		# 结算后的剩余时长 .
		var _remaining := _duration
		# 行动锁不在这里扣时长 .
		if not BattleModelDefine.ACTION_LOCKS.has(_statusId):
			_remaining = _duration - 1
			if _remaining <= 0:
				_statuses.erase(_statusId)
				_expired = true
			else:
				_entry["duration"] = _remaining
				_statuses[_statusId] = _entry
		# 记录本次结算条目 .
		_result.append({
			"status": _statusId,
			"name": str(_def.get("name", _statusId)),
			"stacks": _stacks,
			"damage": _damage,
			"duration": _remaining,
			"expired": _expired,
		})
	# 写回筛选后的状态表 .
	unit["statuses"] = _statuses
	return _result


# 是否有某状态 .
static func HasStatus(unit: Dictionary, statusId: String) -> bool:
	return StatusesOf(unit).has(statusId)


# 是否有列表中任一状态 .
static func HasAny(unit: Dictionary, statusIds: Array) -> bool:
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 逐个检查是否带有 .
	for _statusId in statusIds:
		if _statuses.has(str(_statusId)):
			return true
	return false


# 是否眩晕 .
static func IsStunned(unit: Dictionary) -> bool:
	return HasAny(unit, ["眩晕"])


# 是否免疫 .
static func IsImmune(unit: Dictionary) -> bool:
	return HasAny(unit, BattleModelDefine.IMMUNE_IDS)


# 是否无敌 .
static func IsInvincible(unit: Dictionary) -> bool:
	return HasAny(unit, BattleModelDefine.INVINCIBLE_IDS)


# 消耗一次眩晕 .
static func ConsumeStun(unit: Dictionary) -> bool:
	# 两种眩晕写法任选其一 .
	var _id := "stun" if HasStatus(unit, "stun") else "stunned"
	return ConsumeOne(unit, _id) if HasStatus(unit, _id) else false


# 跳过行动并消耗各硬控一次回合 .
static func ConsumeActionLocks(unit: Dictionary) -> Array:
	# 本次消耗的状态列表 .
	var _consumed: Array = []
	# 逐种行动锁各扣一回合 .
	for _statusId in BattleModelDefine.ACTION_LOCKS:
		if ConsumeOne(unit, _statusId):
			_consumed.append(_statusId)
	return _consumed


# 移除某状态 .
static func Remove(unit: Dictionary, statusId: String) -> bool:
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	if not _statuses.has(statusId):
		return false
	_statuses.erase(statusId)
	unit["statuses"] = _statuses
	return true


# 清空全部状态 .
static func Clear(unit: Dictionary) -> void:
	unit["statuses"] = {}


# 是否负面状态 .
static func IsHarmful(statusId: String, defs: Variant) -> bool:
	# 状态定义 .
	var _def := StatusDef(defs, statusId)
	if _def.has("harmful"):
		return bool(_def.get("harmful", false))
	# 定义里的类别 .
	var _category := str(_def.get("category", "")).to_lower()
	if ["debuff", "negative", "harmful"].has(_category):
		return true
	if ["buff", "positive", "beneficial"].has(_category):
		return false
	return ["灼烧", "中毒", "眩晕", "迟缓", "麻痹", "沉默", "定身", "恐惧", "冰冻", "冻结", "混乱", "封印", "昏迷"].has(statusId)


# 冻结免疫一切, 无敌只免伤害与负面, 石化只让好处失效 .
static func CanReceiveEffect(unit: Dictionary, effect: Dictionary, defs: Variant) -> bool:
	if IsImmune(unit):
		return false
	# 效果类型: 原样优先匹配驼峰写法, 全小写写法兜底 .
	var _effectTypeRaw := str(effect.get("type", "")).strip_edges().replace(" ", "_")
	var _effectType := _effectTypeRaw if _effectTypeRaw in ["trueDamage", "drainResource", "applyStatus", "modifyAttribute"] else _effectTypeRaw.to_lower()
	# 伤害与吸资源类算有害 .
	var _harmful := _effectType == "damage" or _effectType == "trueDamage" or _effectType == "truedamage" or _effectType == "drainResource" or _effectType == "drainresource"
	if _effectType == "status" or _effectType == "applyStatus" or _effectType == "applystatus":
		_harmful = IsHarmful(str(effect.get("status", "")), defs)
	elif _effectType == "modifyAttribute" or _effectType == "modifyattribute":
		_harmful = float(effect.get("amount", effect.get("value", 0.0))) < 0.0
	# 无敌只挡伤害与负面 .
	if IsInvincible(unit) and _harmful:
		return false
	if HasAny(unit, BattleModelDefine.PETRIFY_IDS) and not _harmful:
		return false
	return true


# 是否被硬控无法行动 .
static func BlocksAction(unit: Dictionary) -> bool:
	return HasAny(unit, BattleModelDefine.ACTION_LOCKS)


# 沉默封印定身按技能 category 限制 .
static func BlocksSkill(unit: Dictionary, skill: Dictionary) -> bool:
	if BlocksAction(unit):
		return true
	# 技能类别 .
	var _category := str(skill.get("category", "")).to_lower()
	# 按类别分别检查对应的封锁状态 .
	if HasAny(unit, BattleModelDefine.MAGIC_LOCK_IDS) and _category == "magic":
		return true
	if HasAny(unit, BattleModelDefine.ULTIMATE_LOCK_IDS) and _category == "ultimate":
		return true
	if HasAny(unit, BattleModelDefine.BASIC_LOCK_IDS) and _category == "basic":
		return true
	if HasAny(unit, BattleModelDefine.PHYSICAL_LOCK_IDS) and (_category == "basic" or _category == "physical"):
		return true
	return false


# 速度倍率 .
static func SpeedMultiplier(unit: Dictionary, defs: Variant, rules: Dictionary = {}) -> float:
	# 速度倍率 .
	var _multiplier := 1.0
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 逐个状态叠加减速 .
	for _rawId in _statuses.keys():
		# 状态 id .
		var _id := str(_rawId)
		# 状态实例 .
		var _entry: Dictionary = _statuses.get(_id, {})
		# 状态定义 .
		var _def := StatusDef(defs, _id)
		# 层数 .
		var _stacks := maxi(1, int(_entry.get("stacks", 1)))
		# 每层减速比例 .
		var _down := maxf(0.0, float(_def.get("speedDown", 0.0)))
		if _down > 0.0:
			_multiplier *= maxf(0.1, 1.0 - _down * float(_stacks))
	return clampf(_multiplier, 0.1, 1.0)


# 伤害加成汇总 .
static func DamageBonus(unit: Dictionary, defs: Variant, rules: Dictionary = {}) -> float:
	# 加成合计 .
	var _total := 0.0
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 逐个状态累加 .
	for _rawId in _statuses.keys():
		# 状态 id .
		var _id := str(_rawId)
		# 状态实例 .
		var _entry: Dictionary = _statuses.get(_rawId, {})
		# 状态定义 .
		var _def := StatusDef(defs, _id)
		# 该状态的伤害加成 .
		var _value := float(_def.get("damageBonus", 0.0))
		if _value == 0.0 and ["恐惧"].has(_id):
			_value = float(rules.get("frightenedDamageBonus", -0.5))
		_total += _value * float(maxi(1, int(_entry.get("stacks", 1))))
	return _total


# 伤害减免汇总 .
static func DamageReduction(unit: Dictionary, defs: Variant) -> float:
	# 减免合计 .
	var _total := 0.0
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	# 逐个状态累加 .
	for _rawId in _statuses.keys():
		# 状态实例 .
		var _entry: Dictionary = _statuses.get(_rawId, {})
		# 状态定义 .
		var _def := StatusDef(defs, str(_rawId))
		_total += float(_def.get("damageReduction", 0.0)) * float(maxi(1, int(_entry.get("stacks", 1))))
	return _total


# 目标是否混乱 .
static func TargetIsConfused(unit: Dictionary) -> bool:
	return HasAny(unit, BattleModelDefine.RANDOM_TARGET_IDS)


# 消耗某状态一回合 .
static func ConsumeOne(unit: Dictionary, statusId: String) -> bool:
	# 单位当前状态表 .
	var _statuses := StatusesOf(unit)
	if not _statuses.has(statusId):
		return false
	# 状态实例 .
	var _entry: Dictionary = _statuses.get(statusId, {})
	# 当前剩余时长 .
	var _duration := int(_entry.get("duration", 1))
	if _duration <= 1:
		_statuses.erase(statusId)
	else:
		_entry["duration"] = _duration - 1
		_statuses[statusId] = _entry
	unit["statuses"] = _statuses
	return true


# 取单位状态字典, 缺失时补空 .
static func StatusesOf(unit: Dictionary) -> Dictionary:
	# 原始状态字段 .
	var _raw: Variant = unit.get("statuses", {})
	if _raw is Dictionary:
		return _raw as Dictionary
	unit["statuses"] = {}
	return unit["statuses"] as Dictionary
