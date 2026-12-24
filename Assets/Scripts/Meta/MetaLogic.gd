class_name MetaLogic
extends RefCounted

# 养成层纯规则：等级成长，属性词条结算，槽位/天赋校验，单位与摘要组装。
# 全部 static，只吃传入的表数据与存档片段；不读存档，不发信号，不碰节点。


# 英雄等级缩放：每级 +6%。
static func HeroLevelScale(level: int) -> float:
	return 1.0 + 0.06 * float(level - 1)


# 敌人等级缩放：每级 +8%。
static func EnemyLevelScale(level: int) -> float:
	return 1.0 + 0.08 * float(level - 1)


# 英雄升级门槛：40 × 当前等级；返回升级后的 {"level","exp"}。
# max_level > 0 时封顶：到顶后不再升级，经验也不累积（返回 0 经验）。
static func ApplyExp(level: int, expValue: int, amount: int, maxLevel: int = 0) -> Dictionary:
	# 等级上限 , 未指定时默认按 65535 封顶 .
	var _cap := maxLevel if maxLevel > 0 else 65535
	if level >= _cap:
		return {"level": _cap, "exp": 0}
	# 升级过程中的当前等级 .
	var _nextLevel := level
	# 累加后的总经验值 .
	var _nextExp := expValue + amount
	# 当前等级升级所需经验门槛 .
	var _threshold := 40 * _nextLevel
	while _nextExp >= _threshold and _nextLevel < _cap:
		_nextExp -= _threshold
		_nextLevel += 1
		_threshold = 40 * _nextLevel
	if _nextLevel >= _cap:
		return {"level": _cap, "exp": 0}
	return {"level": _nextLevel, "exp": _nextExp}


# 心法槽：每 5 级 +1，夹在 1~3。
static func HeartSlotCount(level: int) -> int:
	@warning_ignore("integer_division")
	return clampi(1 + int(level / 5), 1, 3)


# 词条结算：xxxPct 乘算，其余加算；直接改传入的 stats。
static func ApplyMods(stats: Dictionary, mods: Dictionary) -> void:
	# 逐条应用属性修正 .
	for _key in mods.keys():
		# 取这条修正的数值 .
		var _value: float = float(mods[_key])
		# 把修正键名转成字符串 .
		var _keyString := str(_key)
		if _keyString.ends_with("Pct"):
			# 去掉 Pct 后缀得到被乘算的基础属性名 .
			var _baseKey := _keyString.trim_suffix("Pct")
			stats[_baseKey] = float(stats.get(_baseKey, 0.0)) * (1.0 + _value)
		else:
			stats[_keyString] = float(stats.get(_keyString, 0.0)) + _value


# 心法节点结算：技能增伤进 skill_mods，其余改 stats。
static func ApplyHeartNode(stats: Dictionary, node: Dictionary, skillMods: Array) -> void:
	# 取节点效果名 .
	var _effect := str(node.get("effect", ""))
	# 取节点效果数值 .
	var _value := float(node.get("value", 0.0))
	match _effect:
		"skillDamage":
			# 技能增伤追加到技能修正列表 .
			skillMods.append({"type": "skillDamage", "tag": str(node.get("tag", "")), "value": _value})
		"crit":
			# 暴击率直接加算 .
			stats["crit"] = float(stats.get("crit", 0.0)) + _value
		"atkPct":
			stats["atk"] = float(stats.get("atk", 0.0)) * (1.0 + _value)
		"maxHpPct":
			stats["maxHp"] = float(stats.get("maxHp", 0.0)) * (1.0 + _value)
		"defPct":
			stats["def"] = float(stats.get("def", 0.0)) * (1.0 + _value)
		"thorns":
			stats["thorns"] = float(stats.get("thorns", 0.0)) + _value


# 心法节点面板效果：mods 按层线性叠加进 stats（xxxPct 乘算，其余加算）。
static func ApplyHeartTreeMods(stats: Dictionary, node: Dictionary, layers: int) -> void:
	# 取节点面板属性修正表 .
	var _mods: Variant = node.get("mods", {})
	if not (_mods is Dictionary) or layers <= 0:
		return
	# 逐条应用面板修正 .
	for _key in (_mods as Dictionary).keys():
		# 修正键名转成字符串 .
		var _keyString := str(_key)
		# 单层数值乘以层数得到总修正 .
		var _value := float((_mods as Dictionary)[_key]) * float(layers)
		if _keyString.ends_with("Pct"):
			# 去掉 Pct 后缀得到被乘算的基础属性名 .
			var _baseKey := _keyString.trim_suffix("Pct")
			stats[_baseKey] = float(stats.get(_baseKey, 0.0)) * (1.0 + _value)
		else:
			stats[_keyString] = float(stats.get(_keyString, 0.0)) + _value


# 队伍清理：只留已拥有的英雄，去重后截到上限。
static func CleanTeam(heroes: Dictionary, team: Array, maxTeam: int) -> Array:
	# 存清理后的合法队伍 .
	var _clean: Array = []
	# 逐个检查队伍成员 .
	for _heroId in team:
		# 成员 id 转成字符串 .
		var _id := str(_heroId)
		if heroes.has(_id) and not _clean.has(_id):
			_clean.append(_id)
	return _clean.slice(0, maxTeam)


# 两队一起清理：同一个人不能同时站在当前队伍和分离队伍；当前队伍优先。
static func CleanTeams(heroes: Dictionary, team: Array, splitTeam: Array, maxTeam: int, maxSplit: int) -> Dictionary:
	# 先清理主队 .
	var _cleanMain := CleanTeam(heroes, team, maxTeam)
	# 存清理后的分队成员 .
	var _cleanSplit: Array = []
	# 逐个检查分队员 .
	for _heroId in splitTeam:
		# 成员 id 转成字符串 .
		var _id := str(_heroId)
		if heroes.has(_id) and not _cleanMain.has(_id) and not _cleanSplit.has(_id):
			_cleanSplit.append(_id)
	return {
		"team": _cleanMain,
		"splitTeam": _cleanSplit.slice(0, maxSplit),
	}


# 主动天赋清理：只留已拥有的，截到上限。
static func FilterTalents(talents: Array, active: Array, maxActive: int) -> Array:
	return active.filter(func(id: Variant) -> bool: return talents.has(id)).slice(0, maxActive)


# 勾选/取消天赋：直接改传入的 active。
static func ToggleTalent(active: Array, talentId: String, maxActive: int) -> void:
	if active.has(talentId):
		active.erase(talentId)
	elif active.size() < maxActive:
		active.append(talentId)


# 同槽位只能穿一件：把其他英雄身上这件摘掉。
static func ClearSlot(equippedMap: Dictionary, slot: String, uid: String) -> void:
	# 遍历所有角色的穿戴表 .
	for _otherId in equippedMap.keys():
		# 取该角色的穿戴记录 .
		var _other: Dictionary = equippedMap[_otherId]
		if str(_other.get(slot, "")) == uid:
			_other[slot] = ""


# 一件心法只能挂一个人：把其他英雄身上的同一件摘掉。
static func ClearHearts(equippedMap: Dictionary, uid: String) -> void:
	# 遍历所有角色的穿戴表 .
	for _otherId in equippedMap.keys():
		# 取该角色的穿戴记录 .
		var _other: Dictionary = equippedMap[_otherId]
		# 取该角色的心法槽列表 .
		var _otherHearts: Array = _other.get("hearts", [])
		# 检查每个心法槽 .
		for _i in range(_otherHearts.size()):
			if str(_otherHearts[_i]) == uid:
				_otherHearts[_i] = ""
		_other["hearts"] = _otherHearts


# 指定槽位越界时取第一个空槽；都满了退回 0。
static func ResolveHeartSlot(slotIndex: int, slots: int, hearts: Array) -> int:
	# 默认用传入的槽位下标 .
	var _target := slotIndex
	if _target < 0 or _target >= slots:
		_target = hearts.find("")
		if _target < 0:
			_target = 0
	return _target


# 穿在某件装备上的人；没人穿给空串。
static func EquipmentOwner(equippedMap: Dictionary, slots: Array, uid: String) -> String:
	# 遍历所有角色的穿戴表 .
	for _heroId in equippedMap.keys():
		# 取该角色的穿戴记录 .
		var _entry: Dictionary = equippedMap[_heroId]
		# 检查每个装备槽 .
		for _slot in slots:
			if str(_entry.get(_slot, "")) == uid:
				return str(_heroId)
	return ""


# 挂着某件心法的人；没人挂给空串。
static func HeartOwner(equippedMap: Dictionary, uid: String) -> String:
	# 遍历所有角色的穿戴表 .
	for _heroId in equippedMap.keys():
		# 取该角色的穿戴记录 .
		var _entry: Dictionary = equippedMap[_heroId]
		# 检查每个心法槽 .
		for _heartUid in _entry.get("hearts", []):
			if str(_heartUid) == uid:
				return str(_heroId)
	return ""


# 洗牌：与服务的 _rng 同一套调用顺序，随机序列不变。
static func Shuffle(array: Array, rng: RandomNumberGenerator) -> void:
	# 从尾到头遍历需要交换的位置 .
	for _i in range(array.size() - 1, 0, -1):
		# 随机挑一个不超过当前位置的下标 .
		var _j := rng.randi_range(0, _i)
		# 暂存当前位置的值用于交换 .
		var _tmp: Variant = array[_i]
		array[_i] = array[_j]
		array[_j] = _tmp


# 新穿戴记录：每个装备位填空字符串，心法列表另存。
static func NewEquippedEntry(slots: Array) -> Dictionary:
	# 新穿戴记录先带空的心法列表 .
	var _entry := {"hearts": []}
	# 每个装备槽默认填成空串 .
	for _slot in slots:
		_entry[str(_slot)] = ""
	return _entry


# 新装备实例：词条条数按成品品质（白 0，绿/蓝 2，紫/橙 3，红 4，金 5），
# 从 affix_pool 里一次抽定（rng 由服务传入），之后穿脱不再重抽。
static func AffixCountForQuality(quality: int) -> int:
	match clampi(quality, 1, 7):
		1:
			# 白装不带词条 .
			return 0
		2, 3:
			# 绿装与蓝装带 2 条词条 .
			return 2
		4, 5:
			return 3
		6:
			return 4
		7:
			return 5
	return 0


# 实例在“获得”这一刻定型：词条按品质条数从池子里一次抽定，之后穿脱不再重抽。
# affix_pool_override 供配方自带的词条池覆盖物品定义；空数组表示沿用 grant.affix_pool。
static func MakeEquipment(def: Dictionary, grant: Dictionary, uid: String, rng: RandomNumberGenerator,
		affixPoolOverride: Array = []) -> Dictionary:
	# 取发放配置里的装备槽 .
	var _slot := str(grant.get("slot", "weapon"))
	# 词条池默认用外部覆盖 , 为空时再用定义自带池 .
	var _affixPool: Array = affixPoolOverride
	if _affixPool.is_empty():
		_affixPool = grant.get("affixPool", [])
	# 装备品质夹在 1 到 7 之间 .
	var _quality := clampi(int(def.get("quality", 1)), 1, 7)
	# 存抽出的词条名 .
	var _affixes: Array = []
	# 按品质算应带词条条数 .
	var _want := AffixCountForQuality(_quality)
	if _want > 0 and not _affixPool.is_empty():
		# 词条池下标列表 , 用于随机抽取不重复词条 .
		var _indices: Array = []
		# 填满下标列表 .
		for _i in range(_affixPool.size()):
			_indices.append(_i)
		# 实际抽取条数不超过池子大小 .
		var _take := mini(_want, _indices.size())
		# 逐条抽取词条 .
		for _i in range(_take):
			# 在当前未抽位置中随机挑下标 .
			var _j := rng.randi_range(_i, _indices.size() - 1)
			# 暂存下标用于交换 .
			var _tmp: Variant = _indices[_i]
			_indices[_i] = _indices[_j]
			_indices[_j] = _tmp
			_affixes.append(str(_affixPool[int(_indices[_i])]))
	# 品质越高基础属性倍率越高 .
	var _factor := 1.0 + float(_quality - 1) * 0.5
	# 深拷贝定义里的基础属性表 .
	var _stats: Dictionary = (def.get("stats", {}) as Dictionary).duplicate(true)
	# 逐条放大数值型属性 .
	for _key in _stats.keys():
		# 取该属性的原始值 .
		var _value: Variant = _stats[_key]
		if _value is float or _value is int:
			_stats[_key] = float(_value) * _factor
	return {
		"uid": uid,
		"defId": str(def.get("tag", "")) if not str(def.get("tag", "")).strip_edges().is_empty() else str(def.get("name", def.get("id", ""))),
		"name": str(def.get("name", "装备")),
		"icon": str(def.get("icon", "crossed-swords")),
		# 成品品质与穿戴部位 .
		"quality": _quality,
		"slot": _slot,
		"slotName": MetaModelDefine.SLOT_NAMES.get(_slot, _slot),
		"skillIds": (grant.get("skillIds", []) as Array).duplicate(),
		"affixes": _affixes,
		"enchantId": "",
		"stats": _stats,
	}


# 新心法实例：从 node_pool 抽 max_nodes 个节点，float 数值上下浮动 20%。
static func MakeHeartMethod(def: Dictionary, heartDef: Dictionary, heartId: String, uid: String, rng: RandomNumberGenerator) -> Dictionary:
	# 取心法定义的节点池 .
	var _nodePool: Array = heartDef.get("nodePool", [])
	# 取最多抽取的节点数 .
	var _maxNodes := int(heartDef.get("maxNodes", 2))
	# 存抽中的节点副本 .
	var _chosen: Array = []
	# 节点池下标列表 .
	var _indices: Array = []
	# 填满下标列表 .
	for _i in range(_nodePool.size()):
		_indices.append(_i)
	Shuffle(_indices, rng)
	# 逐个抽节点 .
	for _i in range(mini(_maxNodes, _indices.size())):
		# 深拷贝抽中的节点定义 .
		var _node: Dictionary = (_nodePool[int(_indices[_i])] as Dictionary).duplicate(true)
		if _node.has("value") and _node["value"] is float:
			_node["value"] = snappedf(float(_node["value"]) * rng.randf_range(0.8, 1.2), 0.001)
		_chosen.append(_node)
	return {
		"uid": uid,
		"heartId": heartId,
		# 心法名称与图标 .
		"name": str(heartDef.get("name", def.get("name", "心法"))),
		"icon": str(heartDef.get("icon", "lotus-flower")),
		"desc": str(heartDef.get("desc", "")),
		"skillTag": str(heartDef.get("skillTag", "")),
		"nodes": _chosen,
		"maxNodes": _maxNodes,
	}


# 英雄战斗单位：数值算完后按固定字段表组装。
static func HeroUnit(heroId: String, base: Dictionary, level: int, stats: Dictionary, skills: Array, skillMods: Array, triggers: Array) -> Dictionary:
	# 按固定字段组装英雄单位 .
	var _unit := {
		"uid": "hero:" + heroId,
		"heroId": heroId,
		# 名称 , 称号与外观显示字段 .
		"name": str(base.get("name", heroId)),
		"title": str(base.get("title", "")),
		"side": "blue",
		"sprite": str(base.get("sprite", "")),
		"icon": str(base.get("icon", "knight-banner")),
		"sizeW": maxi(1, int(base.get("sizeW", 1))),
		"sizeH": maxi(1, int(base.get("sizeH", 1))),
		# 战斗 AI 与移动模型配置 .
		"ai": str(base.get("ai", "")),
		"locomotion": LocomotionOf(base),
		"level": level,
		# 等级 , 首领标记与基础战斗属性 .
		"isBoss": false,
		"atk": float(stats.get("atk", 10)),
		"maxHp": float(stats.get("maxHp", 100)),
		"hp": float(stats.get("maxHp", 100)),
		"def": float(stats.get("def", 0)),
		# 速度 , 暴击与生存属性 .
		"speed": float(stats.get("speed", 10)),
		"crit": float(stats.get("crit", 0.05)),
		"critDamage": float(stats.get("critDamage", 1.5)),
		"dodge": float(stats.get("dodge", 0.0)),
		"thorns": float(stats.get("thorns", 0.0)),
		# 技能 , 触发与状态字段 .
		"skills": skills,
		"skillMods": skillMods,
		"triggers": triggers,
		"counterSkillId": str(base.get("counterSkillId", "")),
		"statuses": {},
		"cooldowns": {},
	}
	# 属性表里的额外键补进单位 .
	for _key in stats.keys():
		if not _unit.has(_key):
			_unit[_key] = stats[_key]
	return _unit


# 数据表里的移动模型原样带进战斗单位；没写就返回空，Locomotion 会回落到地面步行。
static func LocomotionOf(base: Dictionary) -> Dictionary:
	# 取数据表里的移动模型配置 .
	var _raw: Variant = base.get("locomotion", {})
	if _raw is Dictionary:
		return (_raw as Dictionary).duplicate(true)
	return {}


# 敌人自己的掉落列表原样带进单位；旧字符串池名不再使用。
static func LootListOf(base: Dictionary) -> Array:
	# 取敌人自己的掉落列表 .
	var _raw: Variant = base.get("loot", [])
	if _raw is Array:
		return (_raw as Array).duplicate(true)
	return []


# 敌人战斗单位：按等级缩放攻/血/防，再叠加敌方式神内存里的装备（mods/skill_ids）。
static func EnemyUnit(enemyId: String, base: Dictionary, level: int, uid: String,
		equipment: Array = []) -> Dictionary:
	# 深拷贝敌人基础属性 .
	var _stats: Dictionary = (base.get("stats", {}) as Dictionary).duplicate(true)
	# 按等级算缩放倍率 .
	var _scale := EnemyLevelScale(level)
	_stats["atk"] = float(_stats.get("atk", 10)) * _scale
	_stats["maxHp"] = float(_stats.get("maxHp", 100)) * _scale
	_stats["def"] = float(_stats.get("def", 0)) * _scale
	_stats["speed"] = float(_stats.get("speed", 10))
	_stats["crit"] = float(_stats.get("crit", 0.05))
	_stats["critDamage"] = float(_stats.get("critDamage", 1.5))
	_stats["dodge"] = float(_stats.get("dodge", 0.0))
	_stats["thorns"] = float(_stats.get("thorns", 0.0))
	# 收集去重后的技能 id .
	var _skillIds: Array = []
	# 技能到显式等级映射 .
	var _skillLevels: Dictionary = {}
	# 敌人自带技能配置原始值：字典=技能到等级，数组=技能 id 或带等级条目 .
	var _rawSkills: Variant = base.get("skills", {})
	if _rawSkills is Dictionary:
		for _rawId in (_rawSkills as Dictionary).keys():
			# 统一技能 id 文本 .
			var _key := ConstDefine.IdText(_rawId)
			if _key.is_empty():
				continue
			if not _skillIds.has(_key):
				_skillIds.append(_key)
			_skillLevels[_key] = maxi(int(_skillLevels.get(_key, 0)),
				maxi(1, int((_rawSkills as Dictionary)[_rawId])))
	elif _rawSkills is Array:
		for _rawEntry in (_rawSkills as Array):
			# 当前条目的技能 id 与显式等级 .
			var _key := ""
			var _entryLevel := 0
			if _rawEntry is Dictionary:
				var _entry: Dictionary = _rawEntry
				_key = ConstDefine.IdText(_entry.get("skillId", _entry.get("id", "")))
				if _entry.has("level"):
					_entryLevel = maxi(1, int(_entry["level"]))
			else:
				_key = ConstDefine.IdText(_rawEntry)
			if _key.is_empty():
				continue
			if not _skillIds.has(_key):
				_skillIds.append(_key)
			if _entryLevel > 0:
				_skillLevels[_key] = maxi(int(_skillLevels.get(_key, 0)), _entryLevel)
	# 叠加敌方式神装备修正 .
	for _raw in equipment:
		if not (_raw is Dictionary):
			continue
		ApplyMods(_stats, (_raw as Dictionary).get("mods", {}) as Dictionary)
		# 装备附带的技能也并入 .
		for _skillId in (_raw as Dictionary).get("skillIds", []):
			# 统一技能 id 文本 .
			var _key := ConstDefine.IdText(_skillId)
			if not _skillIds.has(_key):
				_skillIds.append(_key)
	# 组装技能条目列表 .
	var _skills: Array = []
	# 每个技能转成带等级的条目 .
	for _skillId in _skillIds:
		_skills.append({"id": _skillId, "level": maxi(1, int(_skillLevels.get(_skillId, 1)))})
	# 按固定字段组装敌人单位 .
	var _unit := {
		"uid": uid,
		"enemyId": enemyId,
		# 名称与外观显示字段 .
		"name": str(base.get("name", enemyId)),
		"side": "red",
		"sprite": str(base.get("sprite", "")),
		"icon": str(base.get("icon", "skull-mask")),
		"sizeW": maxi(1, int(base.get("sizeW", 1))),
		"sizeH": maxi(1, int(base.get("sizeH", 1))),
		"level": level,
		"isBoss": bool(base.get("isBoss", false)),
		# 基础战斗数值 .
		"atk": float(_stats.get("atk", 10)),
		"maxHp": float(_stats.get("maxHp", 100)),
		# 当前生命与其余战斗属性 .
		"hp": float(_stats.get("maxHp", 100)),
		"def": float(_stats.get("def", 0)),
		"speed": float(_stats.get("speed", 10)),
		"crit": float(_stats.get("crit", 0.05)),
		"critDamage": float(_stats.get("critDamage", 1.5)),
		"dodge": float(_stats.get("dodge", 0.0)),
		"thorns": float(_stats.get("thorns", 0.0)),
		"skills": _skills,
		# 修正 , 触发 , 状态与移动掉落配置 .
		"skillMods": [],
		"triggers": [],
		"counterSkillId": str(base.get("counterSkillId", "")),
		"statuses": {},
		"cooldowns": {},
		"ai": str(base.get("ai", "")),
		"locomotion": LocomotionOf(base),
		"lootList": LootListOf(base),
	}
	# 额外属性键补进单位 .
	for _key in _stats.keys():
		if not _unit.has(_key):
			_unit[_key] = _stats[_key]
	return _unit


# 没招募任何人时的兜底单位。
static func FallbackUnit() -> Dictionary:
	return {
		# 兜底单位标识与外观 .
		"uid": "hero:wanderer",
		"heroId": "wanderer",
		# 展示名称与外观字段 .
		"name": "旅人",
		"title": "未招募",
		"side": "blue",
		"sprite": "units/00050.PNG",
		"icon": "knight-banner",
		"sizeW": 1,
		"sizeH": 1,
		"level": 1,
		# 默认战斗属性 , 攻击生命防御均为固定值 .
		"isBoss": false,
		"atk": 16.0,
		"maxHp": 260.0,
		"hp": 260.0,
		"def": 8.0,
		# 暴击与生存属性 .
		"speed": 16.0,
		"crit": 0.05,
		"critDamage": 1.5,
		"dodge": 0.02,
		"thorns": 0.0,
		# 默认技能与空的状态表 .
		"skills": [{"id": 1, "level": 1}],
		"skillMods": [],
		"triggers": [],
		"counterSkillId": "",
		"statuses": {},
		"cooldowns": {},
	}


# 英雄名片：只拼表数据与已算好的单位，不读存档。
static func HeroSummary(heroId: String, base: Dictionary, level: int, expValue: int, unit: Dictionary, equippedEntry: Dictionary) -> Dictionary:
	return {
		"id": heroId,
		# 名称 , 称号与外观 .
		"name": str(base.get("name", heroId)),
		"title": str(base.get("title", "")),
		"icon": str(base.get("icon", "knight-banner")),
		"sprite": str(base.get("sprite", "")),
		"level": level,
		"exp": expValue,
		# 直接取战斗单位算好的属性 .
		"atk": unit["atk"],
		"maxHp": unit["maxHp"],
		"def": unit["def"],
		"speed": unit["speed"],
		# 战斗属性与穿戴记录 .
		"crit": unit["crit"],
		"dodge": unit["dodge"],
		"critDamage": unit["critDamage"],
		"equipped": equippedEntry,
	}
