class_name AILogic
extends RefCounted

# AI 纯计算层：图定义归一化，条件判定，技能只读判断，目标选择与安全取值。
# 只吃传进来的字典，不读文件，不发信号，不碰节点；随机数由调用方传入。

# 世界侧没给距离时的兜底值：当成“无限远”，让所有 *_near 条件自然落空。
const UNKNOWN_DISTANCE := 999999.0
# 条件节点注册表：按 id 找实现文件。这里只派发，不认识任何具体条件。
const NODE_CATALOG := preload("res://Assets/Scripts/AI/nodes/NodeCatalog.gd")


# ------------------------------------------------------------------ 图定义

# 统一 type 别名，补齐 id / version，并把 root 收进 tree。只认行为树（状态机已移除）。
static func NormalizeTree(raw: Dictionary, fallbackId: String) -> Dictionary:
	# 深拷贝原始定义 , 避免整理数据时改动调用方的字典 .
	var _out: Dictionary = raw.duplicate(true)
	_out["type"] = "behaviorTree"
	if str(_out.get("id", "")).strip_edges().is_empty():
		_out["id"] = fallbackId
	_out["version"] = int(Num(_out.get("version", 1), 1.0))
	# 取出 tree 字段, 下面统一收拢成带 root 的结构
	var _tree: Variant = _out.get("tree")
	if _tree is Dictionary:
		# 收窄成字典, 便于检查 root 是否存在
		var _treeDict: Dictionary = _tree
		if not (_treeDict.get("root") is Dictionary):
			if _treeDict.has("type"):
				_out["tree"] = {"root": _treeDict}
			elif _out.get("root") is Dictionary:
				_out["tree"] = {"root": _out.get("root")}
			else:
				return {}
		return _out
	# tree 不是字典时退回把顶层 root 收进 tree, 都没有就返回空
	if _out.get("root") is Dictionary:
		_out["tree"] = {"root": _out.get("root")}
		return _out
	return {}


# ------------------------------------------------------------------ 条件

# 条件判定：支持数组，all / any / not 组合与白名单 check。
# low_hp_ratio 由调用方传入，避免纯计算层自己再存一份玩法数值。
static func CheckCondition(condition: Variant, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	if condition is Array:
		# 数组条件按全部成立处理, 收窄类型后逐项判定
		var _conditionList: Array = condition
		# 任一子条件不成立就立刻返回假
		for _entry in _conditionList:
			if not CheckCondition(_entry, actor, ctx, lowHpRatio):
				return false
		return true
	if not (condition is Dictionary):
		return false
	# 收窄字典类型, 下面按组合键或叶子条件处理
	var _cond: Dictionary = condition
	if _cond.has("all"):
		# all 组合, 逐项检查全部子条件
		for _entry in AsArray(_cond.get("all", [])):
			if not CheckCondition(_entry, actor, ctx, lowHpRatio):
				return false
		return true
	if _cond.has("any"):
		# any 组合, 找到任一成立的子条件就返回真
		for _entry in AsArray(_cond.get("any", [])):
			if CheckCondition(_entry, actor, ctx, lowHpRatio):
				return true
		return false
	if _cond.has("not"):
		return not CheckCondition(_cond.get("not"), actor, ctx, lowHpRatio)
	# 叶子条件：按 id 查注册表，交给那个条件自己的实现；这里不认识任何具体条件。
	var _checkRaw := str(_cond.get("check", _cond.get("type", ""))).strip_edges()
	# 先按原样查注册表, 查不到再用小写形式兜底
	var _check := _checkRaw.to_lower()
	# 查框架条件实现, 找不到再试小写 id
	var _node := NODE_CATALOG.Condition(_checkRaw)
	if _node == null:
		_node = NODE_CATALOG.Condition(_check)
	if _node == null:
		# 组合条件里的叶子可以引用业务条件（在雨中 / 靠近主角 …）：按注册表找它的实现，
		# 逻辑仍在那个业务节点自己的文件里，框架表里没有它。
		_node = NODE_CATALOG.Business(_checkRaw)
	if _node == null:
		_node = NODE_CATALOG.Business(_check)
	# 先取条件节点实例, 找不到时结果为假
	var _result := false
	if _node != null:
		_result = _node.Evaluate(_cond, actor, ctx, lowHpRatio)
	if bool(_cond.get("invert", false)):
		_result = not _result
	return _result


# 距离型 ctx 取值的读法：非数值或缺失一律当“很远”，保证 *_near 条件安全落空。
static func CtxDistance(ctx: Dictionary, key: String) -> float:
	# 读取原始值, 只有数字类型才当作有效距离
	var _raw: Variant = ctx.get(key, null)
	if _raw is int or _raw is float:
		return float(_raw)
	return UNKNOWN_DISTANCE


# 指定目标的距离表（npcDists / npcAngryDists）：缺表/缺目标给“很远”。
static func CtxMapDistance(ctx: Dictionary, field: String, targetKey: String) -> float:
	# 读取距离表, 缺失或非字典一律给很远
	var _raw: Variant = ctx.get(field, null)
	if not (_raw is Dictionary):
		return UNKNOWN_DISTANCE
	# 从距离表取指定目标的距离, 非数字视为很远
	var _value: Variant = (_raw as Dictionary).get(targetKey, null)
	if _value is int or _value is float:
		return float(_value)
	return UNKNOWN_DISTANCE


# 小时型 ctx 取值的读法：缺失或非数字给 NAN，hour_gt / hour_lt 自然落空。
static func CtxHour(ctx: Dictionary) -> float:
	# 读取小时值, 缺失或非数字返回 NAN 让时间条件落空
	var _raw: Variant = ctx.get("hour", null)
	if _raw is int or _raw is float:
		return float(_raw)
	return NAN


# 数组型 ctx 里是否含 cond.key（状态 ID / 技能 ID 这类字符串列表）。
static func CtxArrayHas(ctx: Dictionary, field: String, cond: Dictionary) -> bool:
	# 取条件里的 key 并去掉首尾空白, 空串直接判否
	var _key := str(cond.get("key", "")).strip_edges()
	if _key.is_empty():
		return false
	# 读取 ctx 里的字符串列表, 不是数组判否
	var _raw: Variant = ctx.get(field, [])
	if not (_raw is Array):
		return false
	return (_raw as Array).has(_key)


# 布尔型 ctx 取值的读法：真布尔直接返回，0 / 1 这类数值也认，缺失一律 false。
static func CtxFlag(ctx: Dictionary, key: String) -> bool:
	# 读取布尔值, 缺失时默认假
	var _raw: Variant = ctx.get(key, false)
	if _raw is bool:
		return bool(_raw)
	if _raw is int or _raw is float:
		return float(_raw) != 0.0
	return false


# 法力比例的读法：ctx 提供 mp / max_mp；没有法力池（max_mp 缺席或 ≤ 0）视为满，
# 让 mp_below 在世界侧 / 无蓝单位上安全落空，不会凭空触发。
static func MpRatio(ctx: Dictionary) -> float:
	# 取法力上限, 小于等于 0 表示没有法力池, 直接当满蓝
	var _ceiling := Num(ctx.get("maxMp", 0.0), 0.0)
	if _ceiling <= 0.0:
		return 1.0
	return clampf(Num(ctx.get("mp", 0.0), 0.0) / _ceiling, 0.0, 1.0)


# 黑板读取：ctx.bb 是 AIService 挂上来的活引用；没有就返回空字典（条件自然落空）。
static func BlackboardOf(ctx: Dictionary) -> Dictionary:
	# 取 ctx 挂载的黑板引用, 不是字典时返回空字典
	var _raw: Variant = ctx.get("bb", null)
	return _raw if _raw is Dictionary else {}


# 黑板数值：键不存在或不是数字就当 NAN，gt / lt / eq 全部自然落空。
static func BlackboardNum(ctx: Dictionary, cond: Dictionary) -> float:
	# 取黑板键名, 空键直接返回 NAN
	var _key := str(cond.get("key", "")).strip_edges()
	if _key.is_empty():
		return NAN
	# 取黑板字典, 键不存在返回 NAN
	var _board := BlackboardOf(ctx)
	if not _board.has(_key):
		return NAN
	# 黑板值不是数字也返回 NAN, 让比较自然落空
	var _raw: Variant = _board[_key]
	if _raw is int or _raw is float:
		return float(_raw)
	return NAN


# value / ratio / threshold 三种写法都认，大于 1 当百分数。
static func RatioParam(cond: Dictionary, fallback: float) -> float:
	# 依次尝试 value / ratio / threshold, 都没有就用兜底值
	var _raw: Variant = cond.get("value", cond.get("ratio", cond.get("threshold", fallback)))
	# 转成数字, 大于 1 的字面量按百分数折算
	var _value := Num(_raw, fallback)
	if _value > 1.0:
		_value = _value / 100.0
	return _value


# ------------------------------------------------------------------ 技能只读判断

# 冷却读法：直接数值或 {remaining: x} 都算冷却中。
static func SkillReady(actor: Dictionary, skillId: String) -> bool:
	# 读单位冷却表, 不是字典时视为全部就绪
	var _cooldowns: Variant = actor.get("cooldowns", {})
	if not (_cooldowns is Dictionary):
		return true
	# 收窄冷却表, 兼容字符串键和 StringName 键
	var _cooldownMap: Dictionary = _cooldowns
	# 取出该技能的冷却剩余值
	var _value: Variant = null
	if _cooldownMap.has(skillId):
		_value = _cooldownMap[skillId]
	elif _cooldownMap.has(StringName(skillId)):
		_value = _cooldownMap[StringName(skillId)]
	if _value is Dictionary:
		# 冷却值是字典时读 remaining 字段, 缺省 0
		var _detail: Dictionary = _value
		_value = _detail.get("remaining", 0)
	return Num(_value, 0.0) <= 0.0


# 判断是否治疗技能 .
static func IsHealSkill(definition: Dictionary) -> bool:
	if TagsContain(definition, "heal"):
		return true
	# 遍历技能效果, 任一效果类型为 heal 即治疗技能
	for _effect in AsArray(definition.get("effects", [])):
		if _effect is Dictionary and str((_effect as Dictionary).get("type", "")).to_lower() == "heal":
			return true
	return false


# 判断是否伤害技能 .
static func IsDamageSkill(definition: Dictionary) -> bool:
	if TagsContain(definition, "attack"):
		return true
	# 复用效果列表, 逐项找 damage 类型
	var _effects := AsArray(definition.get("effects", []))
	# 效果为字典且类型是 damage 就算伤害技能
	for _effect in _effects:
		if _effect is Dictionary and str((_effect as Dictionary).get("type", "")).to_lower() == "damage":
			return true
	return _effects.is_empty() and not IsHealSkill(definition)


# 判断技能是否指向友方 .
static func SkillTargetsAlly(definition: Dictionary) -> bool:
	if str(definition.get("target", "")).to_lower() == "ally":
		return true
	if str(definition.get("targetMode", "")).to_lower().contains("ally"):
		return true
	return IsHealSkill(definition)


# 判断技能是否带某标签 .
static func TagsContain(definition: Dictionary, tag: String) -> bool:
	# 标签统一转小写比较
	var _wanted := tag.to_lower()
	# 取技能标签列表, 空列表且查 attack 时回退看类别
	var _tags := AsArray(definition.get("tags", []))
	if _tags.is_empty() and _wanted == "attack":
		# 无标签时 basic 或 physical 类别视作 attack
		var _category := str(definition.get("category", ""))
		return _category == "basic" or _category == "physical"
	# 逐个标签比较小写值, 命中即返回真
	for _entry in _tags:
		if str(_entry).to_lower() == _wanted:
			return true
	return false


# ------------------------------------------------------------------ 单位与目标

static func HealNeeded(actor: Dictionary, ctx: Dictionary) -> bool:
	# 遍历全部存活友方, 有人血量未满就需要治疗
	for _unit in LivingAllies(actor, ctx):
		if Hp(_unit) < MaxHp(_unit) - 0.001:
			return true
	return false


# 取存活敌人 .
static func LivingEnemies(ctx: Dictionary) -> Array:
	# 收集存活敌人的结果数组
	var _result: Array = []
	# 遍历 ctx 敌人列表, 只保留字典且存活的单位
	for _unit in AsArray(ctx.get("enemies", [])):
		if _unit is Dictionary:
			# 收窄为字典后检查存活
			var _enemy: Dictionary = _unit
			if IsAlive(_enemy):
				_result.append(_enemy)
	return _result


# 自己排在最前，ctx.allies 里重复的 uid 只留一次。
static func LivingAllies(actor: Dictionary, ctx: Dictionary) -> Array:
	# 收集友方列表的结果数组
	var _result: Array = []
	# 记录已加入的 uid, 防止重复
	var _seen: Dictionary = {}
	if IsAlive(actor):
		_result.append(actor)
		# 自己存活时排在最前, 并记下 uid 去重
		var _actorUid := Uid(actor)
		if not _actorUid.is_empty():
			_seen[_actorUid] = true
	# 遍历 ctx 友军, 跳过非字典和已见过的 uid
	for _unit in AsArray(ctx.get("allies", [])):
		if not (_unit is Dictionary):
			continue
		# 收窄为字典后取 uid 并检查存活
		var _ally: Dictionary = _unit
		# 取友军 uid, 非空时用 visited 集合去重
		var _allyUid := Uid(_ally)
		if not _allyUid.is_empty() and _seen.has(_allyUid):
			continue
		if not IsAlive(_ally):
			continue
		if not _allyUid.is_empty():
			_seen[_allyUid] = true
		_result.append(_ally)
	return _result


# 血量最低者；血量相同看血量比例。
static func LowestHp(units: Array) -> Dictionary:
	# 当前血量最低的单位, 空字典表示还没有候选
	var _best: Dictionary = {}
	# 记录最低血量的绝对值和比例
	var _bestHp := 1.0e20
	# 记录最低血量比例, 绝对值相同时用比例比较
	var _bestRatio := 1.0e20
	# 遍历候选单位, 跳过非字典项
	for _unit in units:
		if not (_unit is Dictionary):
			continue
		# 收窄候选单位并计算血量与比例
		var _candidate: Dictionary = _unit
		# 取候选单位当前血量
		var _candidateHp := Hp(_candidate)
		# 取候选单位血量比例
		var _ratio := HpRatio(_candidate)
		if _best.is_empty() or _candidateHp < _bestHp - 0.0001 or (is_equal_approx(_candidateHp, _bestHp) and _ratio < _bestRatio):
			_best = _candidate
			_bestHp = _candidateHp
			_bestRatio = _ratio
	return _best


# 在单位表里按 uid 查找 .
static func FindUnit(units: Array, targetUid: String) -> bool:
	# 遍历单位表, 找到 uid 相同返回真
	for _unit in units:
		if _unit is Dictionary and Uid(_unit) == targetUid:
			return true
	return false


# 目标是否仍然有效：治疗看友方，self 看自己，其余看敌方。
static func TargetValid(definition: Dictionary, targetUid: String, actor: Dictionary, ctx: Dictionary) -> bool:
	if targetUid.is_empty():
		return false
	if SkillTargetsAlly(definition):
		return FindUnit(LivingAllies(actor, ctx), targetUid)
	if str(definition.get("target", "")).to_lower() == "self":
		return targetUid == Uid(actor)
	return FindUnit(LivingEnemies(ctx), targetUid)


# target_mode / target 决定选谁：self，ally，random，默认最低血。
# _skill_id 只为与服务的调用位对齐，纯计算不需要；rng 由调用方传入。
static func PickTarget(_skillId: String, definition: Dictionary, actor: Dictionary, ctx: Dictionary,
		modeOverride: String, rng: RandomNumberGenerator) -> String:
	# 优先用调用方覆盖的目标模式, 没有再用技能定义的 targetMode
	var _modeRaw := modeOverride.strip_edges()
	if _modeRaw.is_empty():
		_modeRaw = str(definition.get("targetMode", "")).strip_edges()
	# 原样优先匹配驼峰写法, 全小写写法兜底
	var _mode := _modeRaw if _modeRaw in ["randomAlly", "randomEnemy", "lowestHpAlly", "lowestHpEnemy", "allEnemies"] else _modeRaw.to_lower()
	# 取技能定义里的 target 字段, 统一小写去空白
	var _targetField := str(definition.get("target", "")).to_lower().strip_edges()
	if _mode == "self" or _targetField == "self":
		return Uid(actor)
	if SkillTargetsAlly(definition) or _mode.contains("ally"):
		# 友方目标分支, 先取全部存活友方
		var _allies := LivingAllies(actor, ctx)
		if _allies.is_empty():
			return ""
		# 优先从受伤友方里挑, 没有受伤的就用全部友方
		var _injured: Array = []
		# 筛出血量未满的友方
		for _unit in _allies:
			if Hp(_unit) < MaxHp(_unit) - 0.001:
				_injured.append(_unit)
		# 确定候选池, 随机或最低血都从池里选
		var _pool: Array = _injured if not _injured.is_empty() else _allies
		if _mode == "randomAlly":
			return Uid(_pool[rng.randi_range(0, _pool.size() - 1)])
		return Uid(LowestHp(_pool))
	# 敌方目标分支, 先取存活敌人
	var _enemies := LivingEnemies(ctx)
	if _enemies.is_empty():
		return ""
	if _mode == "randomEnemy":
		return Uid(_enemies[rng.randi_range(0, _enemies.size() - 1)])
	return Uid(LowestHp(_enemies))


# ------------------------------------------------------------------ 安全取值

# 补齐 allies / enemies / round；浅拷贝，不动调用方的字典。
static func NormalizeContext(context: Dictionary) -> Dictionary:
	# 浅拷贝上下文, 补齐 allies / enemies / round 默认值
	var _ctx: Dictionary = context.duplicate(false)
	if not (_ctx.get("allies") is Array):
		_ctx["allies"] = []
	if not (_ctx.get("enemies") is Array):
		_ctx["enemies"] = []
	_ctx["round"] = int(Num(_ctx.get("round", 1), 1.0))
	return _ctx


# 安全转字典 .
static func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 安全转数组 .
static func AsArray(value: Variant) -> Array:
	return value if value is Array else []


# 安全转数字 .
static func Num(value: Variant, fallback: float = 0.0) -> float:
	if value is int or value is float:
		return float(value)
	if value is String:
		return str(value).to_float()
	return fallback


# 把情绪值（情绪名→数值）与性格分（维度 id→数值）合成打分用的系统键表：
# emotion.<情绪名> / personality.<维度 id>；缺项跳过，非数字按 0 .
static func ScoreValuesOf(emotionValues: Dictionary, personalityValues: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	for _rawName in emotionValues.keys():
		_out["emotion." + str(_rawName)] = Num(emotionValues[_rawName], 0.0)
	for _rawAxis in personalityValues.keys():
		_out["personality." + str(_rawAxis)] = Num(personalityValues[_rawAxis], 0.0)
	return _out


# 线性打分：基础分 + Σ（当前分值 × 权重系数）；weights 键是 emotion.* / personality.*，values 同键 .
static func LinearScore(base: float, weights: Variant, values: Dictionary) -> float:
	var _score := base
	if not (weights is Dictionary):
		return _score
	for _rawKey in (weights as Dictionary).keys():
		var _key := str(_rawKey)
		var _coeff := Num((weights as Dictionary)[_rawKey], 0.0)
		if is_zero_approx(_coeff):
			continue
		var _value := Num(values.get(_key, 0.0), 0.0)
		_score += _value * _coeff
	return _score


# 取分最高的下标，同分取靠前 . 空数组返回 -1 .
static func BestScoreIndex(scores: Array) -> int:
	var _best := -1
	var _bestScore := -INF
	for _i in range(scores.size()):
		var _score := Num(scores[_i], 0.0)
		if _best < 0 or _score > _bestScore:
			_best = _i
			_bestScore = _score
	return _best


# 按分加权随机：权重取 max(score, 0)，roll 取 0~1；全为非正分时退回最高分下标 .
static func WeightedScoreIndex(scores: Array, roll: float) -> int:
	if scores.is_empty():
		return -1
	var _positive: Array = []
	var _total := 0.0
	for _i in range(scores.size()):
		var _weight := maxf(Num(scores[_i], 0.0), 0.0)
		_positive.append(_weight)
		_total += _weight
	if _total <= 0.0:
		return BestScoreIndex(scores)
	var _pick := clampf(roll, 0.0, 0.999999) * _total
	var _acc := 0.0
	for _i in range(_positive.size()):
		var _weight := float(_positive[_i])
		if _weight <= 0.0:
			continue
		_acc += _weight
		if _pick < _acc:
			return _i
	return BestScoreIndex(scores)


# 取单位 uid .
static func Uid(unit: Dictionary) -> String:
	return str(unit.get("uid", "")).strip_edges()


# 取单位当前生命 .
static func Hp(unit: Dictionary) -> float:
	return Num(unit.get("hp", 1.0), 1.0)


# 取单位最大生命 .
static func MaxHp(unit: Dictionary) -> float:
	return Num(unit.get("maxHp", 1.0), 1.0)


# 取单位生命比例 .
static func HpRatio(unit: Dictionary) -> float:
	# 取最大生命, 小于等于 0 时比例返回 0
	var _ceiling := MaxHp(unit)
	if _ceiling <= 0.0:
		return 0.0
	return clampf(Hp(unit) / _ceiling, 0.0, 1.0)


# 判断单位是否存活 .
static func IsAlive(unit: Dictionary) -> bool:
	return Hp(unit) > 0.0
