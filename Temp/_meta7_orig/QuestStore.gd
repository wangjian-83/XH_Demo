extends RefCounted

# 任务数据层: 读表 / 归一化 / 进度与目标文案，跨表名称按表分命名空间不串 .

const QUESTS_PATH := "res://Assets/Config/data/quests.json"
# 数据目录 .
const DATA_DIR := "res://Assets/Config/data/"

# 击杀目标 .
const OBJECTIVE_KILL := "kill"
# 收集目标 .
const OBJECTIVE_COLLECT := "collect"

# 怪表 .
const TABLE_ENEMIES := "enemies"
# 物品表 .
const TABLE_ITEMS := "items"
# 角色表 .
const TABLE_HEROES := "heroes"
# 技能表 .
const TABLE_SKILLS := "skills"
# 心法表 .
const TABLE_MANUALS := "heartMethods"
# 天赋表 .
const TABLE_TALENTS := "talents"

# 表 -> 别名 -> 名称 .
var nameTable: Dictionary = {}
# 表 -> 别名 -> 整行, 供奖励图标格取字段 .
var defTable: Dictionary = {}
# 归一化后的任务列表 .
var questList: Array = []
# 任务 id -> 各目标当前进度 .
var progressMap: Dictionary = {}
# 任务 id -> 材料爆率倍率, 已接取才在表里 .
var acceptedMap: Dictionary = {}


# 读全部名称表与任务表, 重建进度 .
func LoadAll() -> bool:
	nameTable = {}
	defTable = {}
	LoadNames("enemies.json", TABLE_ENEMIES)
	LoadNames("items.json", TABLE_ITEMS)
	LoadNames("heroes.json", TABLE_HEROES)
	LoadNames("skills.json", TABLE_SKILLS)
	LoadNames("heart_methods.json", TABLE_MANUALS)
	LoadNames("talents.json", TABLE_TALENTS)
	var _raw: Variant = ReadJson(QUESTS_PATH)
	if not (_raw is Array):
		push_error("任务表读取失败或格式不是数组：" + QUESTS_PATH)
		return false
	questList = []
	progressMap = {}
	acceptedMap = {}
	for _entry in _raw:
		if _entry is Dictionary:
			var _quest := NormalizeQuest(_entry)
			questList.append(_quest)
			var _counts: Array = []
			for _objective in _quest["objectives"]:
				_counts.append(0)
			progressMap[_quest["id"]] = _counts
	return true


# 全部任务 .
func Quests() -> Array:
	return questList


# 按 id 取一条任务, 查不到给空 .
func Quest(questId: String) -> Dictionary:
	for _entry in questList:
		if str(_entry["id"]) == questId:
			return _entry
	return {}


# 某条目标的当前进度 .
func ObjectiveCurrent(questId: String, index: int) -> int:
	var _counts: Array = progressMap.get(questId, [])
	if index < 0 or index >= _counts.size():
		return 0
	return int(_counts[index])


# 写某条目标的当前进度 .
func SetObjectiveCurrent(questId: String, index: int, value: int) -> void:
	if not progressMap.has(questId):
		return
	var _counts: Array = progressMap[questId]
	if index < 0 or index >= _counts.size():
		return
	_counts[index] = maxi(value, 0)


# 任务是否已接取 .
func IsAccepted(questId: String) -> bool:
	return acceptedMap.has(questId)


# 接取任务: 记标记与爆率倍率, 表里配的优先于触发器兜底 .
func Accept(questId: String, lootBonus: float = 1.0) -> bool:
	var _entry := Quest(questId)
	if _entry.is_empty() or IsAccepted(questId):
		return false
	var _configured := maxf(float(_entry.get("lootMultiplier", 1.0)), 1.0)
	var _effective := _configured if _configured > 1.0 else maxf(lootBonus, 1.0)
	acceptedMap[questId] = _effective
	return true


# 任务的材料爆率倍率 .
func AcceptedBonus(questId: String) -> float:
	return float(acceptedMap.get(questId, 1.0))


# 结束接取; 保留进度用于领奖后收口, 重置进度用于放弃 .
func Release(questId: String, resetProgress: bool = true) -> bool:
	if not IsAccepted(questId):
		return false
	acceptedMap.erase(questId)
	if resetProgress:
		var _counts: Array = progressMap.get(questId, [])
		for _index in range(_counts.size()):
			_counts[_index] = 0
	return true


# 已接取任务 id .
func AcceptedIds() -> Array:
	return acceptedMap.keys()


# 全部目标是否记满 .
func IsComplete(questId: String) -> bool:
	var _entry := Quest(questId)
	if _entry.is_empty():
		return false
	var _objectives: Array = _entry["objectives"]
	for _index in range(_objectives.size()):
		if ObjectiveCurrent(questId, _index) < int(_objectives[_index]["count"]):
			return false
	return true


# 交付前检查: 已接取且非收集目标都完成 .
func CanTurnIn(questId: String) -> bool:
	var _entry := Quest(questId)
	if _entry.is_empty() or not IsAccepted(questId):
		return false
	for _index in range(_entry["objectives"].size()):
		var _objective: Dictionary = _entry["objectives"][_index]
		if str(_objective["type"]) == OBJECTIVE_COLLECT:
			continue
		if ObjectiveCurrent(questId, _index) < int(_objective["count"]):
			return false
	return true


# 胜利阵容推进: 按怪 id 计入所有已接任务的击杀目标, 逐目标封顶 .
func AdvanceKillCounts(kills: Dictionary) -> int:
	var _credited := 0
	for _questId in acceptedMap.keys():
		var _entry := Quest(str(_questId))
		if _entry.is_empty():
			continue
		for _index in range(_entry["objectives"].size()):
			var _objective: Dictionary = _entry["objectives"][_index]
			if str(_objective["type"]) != OBJECTIVE_KILL:
				continue
			var _aliases := EnemyAliases(str(_objective["target"]))
			var _qty := 0
			for _rawId in kills.keys():
				if _aliases.has(IdText(_rawId)):
					_qty += maxi(0, int(kills[_rawId]))
			var _room := int(_objective["count"]) - ObjectiveCurrent(str(_questId), _index)
			var _add := mini(_room, _qty)
			if _add <= 0:
				continue
			SetObjectiveCurrent(str(_questId), _index, ObjectiveCurrent(str(_questId), _index) + _add)
			_credited += _add
	return _credited


# 交付推进: 把物品记到匹配的收集目标, 返回实际记上的数量 .
func AdvanceCollect(questId: String, itemId: String, qty: int) -> int:
	var _entry := Quest(questId)
	if _entry.is_empty() or qty <= 0:
		return 0
	var _aliases := ItemAliases(itemId)
	var _credited := 0
	var _objectives: Array = _entry["objectives"]
	for _index in range(_objectives.size()):
		var _objective: Dictionary = _objectives[_index]
		if str(_objective["type"]) != OBJECTIVE_COLLECT:
			continue
		if not _aliases.has(str(_objective["target"])):
			continue
		var _room := int(_objective["count"]) - ObjectiveCurrent(questId, _index)
		if _room <= 0:
			continue
		var _add := mini(_room, qty)
		SetObjectiveCurrent(questId, _index, ObjectiveCurrent(questId, _index) + _add)
		_credited += _add
	return _credited


# 收集目标清单 {id, name, count} .
func CollectRequirements(questId: String) -> Array:
	var _entry := Quest(questId)
	if _entry.is_empty():
		return []
	var _requires: Array = []
	var _objectives: Array = _entry["objectives"]
	for _objective in _objectives:
		if str((_objective as Dictionary).get("type", "")) != OBJECTIVE_COLLECT:
			continue
		var _target := str((_objective as Dictionary).get("target", ""))
		var _def := DefOf(_target, TABLE_ITEMS)
		_requires.append({
			"id": str(_def.get("tag", _target)),
			"name": NameOf(_target, TABLE_ITEMS),
			"count": maxi(int((_objective as Dictionary).get("count", 1)), 1),
		})
	return _requires


# 任务奖励原表 .
func RewardsOf(questId: String) -> Array:
	return (Quest(questId).get("rewards", []) as Array).duplicate()


# 进度快照, 存档用 .
func ProgressSnapshot() -> Dictionary:
	var _snapshot: Dictionary = {}
	for _questId in progressMap.keys():
		var _counts: Array = []
		for _value in progressMap[_questId]:
			_counts.append(int(_value))
		_snapshot[str(_questId)] = _counts
	_snapshot["__accepted"] = acceptedMap.duplicate(true)
	return _snapshot


# 恢复进度快照, 只认当前表里存在的任务 .
func RestoreProgress(snapshot: Dictionary) -> void:
	if not (snapshot is Dictionary):
		return
	for _questId in snapshot.keys():
		if str(_questId) == "__accepted":
			continue
		if not progressMap.has(str(_questId)):
			continue
		var _counts: Array = snapshot[_questId] if snapshot[_questId] is Array else []
		var _saved: Array = progressMap[str(_questId)]
		for _index in range(mini(_counts.size(), _saved.size())):
			_saved[_index] = maxi(int(_counts[_index]), 0)
	acceptedMap = {}
	var _acceptedRaw: Variant = snapshot.get("__accepted", {})
	if _acceptedRaw is Dictionary:
		for _questId in _acceptedRaw.keys():
			if progressMap.has(str(_questId)):
				acceptedMap[str(_questId)] = maxf(float(_acceptedRaw[_questId]), 1.0)
	elif _acceptedRaw is Array:
		for _questId in _acceptedRaw:
			if progressMap.has(str(_questId)):
				acceptedMap[str(_questId)] = 1.0


# 物品的全部比对别名: 数字 id / tag / 名称 .
func ItemAliases(itemId: String) -> Dictionary:
	var _aliases := {IdText(itemId): true}
	var _def := DefOf(itemId, TABLE_ITEMS)
	if not _def.is_empty():
		_aliases[IdText(_def.get("id", itemId))] = true
		var _tag := IdText(_def.get("tag", ""))
		if not _tag.is_empty():
			_aliases[_tag] = true
		var _nm := IdText(_def.get("name", ""))
		if not _nm.is_empty():
			_aliases[_nm] = true
	return _aliases


# 怪的全部比对别名: 数字 id / tag / 名称 .
func EnemyAliases(enemyId: String) -> Dictionary:
	var _aliases := {IdText(enemyId): true}
	var _def := DefOf(enemyId, TABLE_ENEMIES)
	if not _def.is_empty():
		_aliases[IdText(_def.get("id", enemyId))] = true
		var _tag := IdText(_def.get("tag", ""))
		if not _tag.is_empty():
			_aliases[_tag] = true
		var _nm := IdText(_def.get("name", ""))
		if not _nm.is_empty():
			_aliases[_nm] = true
	return _aliases


# 编号统一成整数字符串, JSON 数字与表里写法才对得上 .
func IdText(value: Variant) -> String:
	if value is float or value is int:
		return str(int(value))
	return str(value).strip_edges()


# 单条目标文案, 击杀查怪表、收集查物品表 .
func ObjectiveText(questId: String, index: int) -> String:
	var _entry := Quest(questId)
	var _objectives: Array = _entry.get("objectives", [])
	if index < 0 or index >= _objectives.size():
		return ""
	var _objective: Dictionary = _objectives[index]
	var _isKill := str(_objective["type"]) == OBJECTIVE_KILL
	var _verb := "击杀" if _isKill else "收集"
	var _table := TABLE_ENEMIES if _isKill else TABLE_ITEMS
	return "%s %s %d/%d" % [_verb, NameOf(str(_objective["target"]), _table),
		ObjectiveCurrent(questId, index), int(_objective["count"])]


# 前置条件文案, 未开放的项目带占位标注 .
func ConditionText(condition: Dictionary) -> String:
	var _type := str(condition.get("type", ""))
	var _target := str(condition.get("target", ""))
	var _value := int(condition.get("value", 0))
	match _type:
		"level":
			return "等级 ≥ %d" % _value
		"character":
			return "拥有角色 %s" % NameOf(_target, TABLE_HEROES)
		"skill":
			return "学会技能 %s" % NameOf(_target, TABLE_SKILLS)
		"manual":
			return "修习心法 %s" % NameOf(_target, TABLE_MANUALS)
		"item":
			return "持有物品 %s" % NameOf(_target, TABLE_ITEMS)
		"combatPower":
			return "战斗力 ≥ %d（未开放）" % _value
		"sect":
			return "加入门派 %s（未开放）" % _target
		"reputation":
			return "声望 %s ≥ %d（未开放）" % [_target, _value]
	return "未知条件 " + _type


# 单条奖励文案 .
func RewardText(reward: Dictionary) -> String:
	var _type := str(reward.get("type", ""))
	var _value := int(reward.get("value", 0))
	var _target := str(reward.get("id", ""))
	match _type:
		"gold":
			return "金币 ×%d" % _value
		"spirit":
			return "灵气 ×%d" % _value
		"talentPoint":
			return "天赋点 ×%d" % _value
		"manualPoint":
			return "心法点 ×%d" % _value
		"item":
			return "%s ×%d" % [NameOf(_target, TABLE_ITEMS), _value]
		"character":
			return "角色 %s" % NameOf(_target, TABLE_HEROES)
		"skill":
			return "技能 %s" % NameOf(_target, TABLE_SKILLS)
		"talent":
			return "天赋 %s" % NameOf(_target, TABLE_TALENTS)
		"manual":
			return "心法 %s" % NameOf(_target, TABLE_MANUALS)
	return _type


# 奖励视图: 数值型进横排, 实体型进图标格 .
func RewardView(reward: Dictionary) -> Dictionary:
	var _type := str(reward.get("type", ""))
	var _value := int(reward.get("value", 0))
	var _target := str(reward.get("id", ""))
	var _chance := clampf(float(reward.get("chance", 1.0)), 0.0, 1.0)
	var _table := ""
	match _type:
		"gold", "spirit", "talentPoint", "manualPoint":
			return {"numeric": true, "text": RewardText(reward), "chance": _chance}
		"item":
			_table = TABLE_ITEMS
		"character":
			_table = TABLE_HEROES
		"skill":
			_table = TABLE_SKILLS
		"talent":
			_table = TABLE_TALENTS
		"manual":
			_table = TABLE_MANUALS
		_:
			return {"numeric": true, "text": RewardText(reward)}
	var _def := DefOf(_target, _table)
	return {
		"numeric": false,
		"name": str(_def.get("name", _target)),
		"count": _value,
		"icon": str(_def.get("icon", "")),
		"category": str(_def.get("category", "")),
		"categoryName": str(_def.get("categoryName", "")),
		"tier": int(_def.get("tier", 0)),
		"desc": str(_def.get("desc", "")),
		"table": _table,
		"chance": _chance,
	}


# 按表取整行定义 .
func DefOf(target: String, table: String) -> Dictionary:
	var _bucket: Dictionary = defTable.get(table, {})
	var _row: Variant = _bucket.get(target, {})
	return _row if _row is Dictionary else {}


# 按表取名称, 查不到回原名 .
func NameOf(target: String, table: String) -> String:
	if target.is_empty():
		return "?"
	var _bucket: Dictionary = nameTable.get(table, {})
	return str(_bucket.get(target, target))


# 某张表解析到的名称条数, 调试用 .
func NameCount(table: String) -> int:
	return (nameTable.get(table, {}) as Dictionary).size()


# 任务行归一化 .
func NormalizeQuest(source: Dictionary) -> Dictionary:
	var _quest := {
		"id": str(source.get("id", "")).strip_edges(),
		"name": str(source.get("name", "")).strip_edges(),
		"description": str(source.get("description", "")),
		"lootMultiplier": maxf(float(source.get("lootChanceMultiplier", 1.0)), 1.0),
		"objectives": [],
		"conditions": [],
		"rewards": [],
	}
	for _rawObjective in AsArray(source.get("objectives", [])):
		var _objective := AsDict(_rawObjective)
		var _type := str(_objective.get("type", "")).strip_edges().to_lower()
		if _type != OBJECTIVE_KILL and _type != OBJECTIVE_COLLECT:
			continue
		_quest["objectives"].append({
			"type": _type,
			"target": str(_objective.get("target", "")).strip_edges(),
			"count": maxi(int(_objective.get("count", 1)), 1),
		})
	for _rawCondition in AsArray(source.get("conditions", [])):
		var _condition := AsDict(_rawCondition)
		if not str(_condition.get("type", "")).is_empty():
			_quest["conditions"].append(_condition)
	for _rawReward in AsArray(source.get("rewards", [])):
		var _reward := AsDict(_rawReward)
		if not str(_reward.get("type", "")).is_empty():
			_quest["rewards"].append(_reward)
	return _quest


# 读一张名称表, 按 id/tag/merge_key/name 建别名索引 .
func LoadNames(fileName: String, table: String) -> void:
	var _bucket: Dictionary = {}
	var _defs: Dictionary = {}
	var _raw: Variant = ReadJson(DATA_DIR + fileName)
	if _raw is Array:
		for _entry in _raw:
			if not (_entry is Dictionary):
				continue
			var _row: Dictionary = _entry
			var _display := str(_row.get("name", ""))
			if _display.is_empty():
				continue
			for _key in ["id", "tag", "mergeKey", "name"]:
				var _alias := Alias(_row.get(_key, ""))
				if not _alias.is_empty():
					_bucket[_alias] = _display
					_defs[_alias] = _row
	nameTable[table] = _bucket
	defTable[table] = _defs


# 别名归一: 编号统一成整数字符串 .
func Alias(value: Variant) -> String:
	if value is float or value is int:
		return str(int(value))
	return str(value).strip_edges()


# 读 JSON 文件 .
func ReadJson(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var _text := FileAccess.get_file_as_string(path)
	if _text.strip_edges().is_empty():
		return null
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		push_error("任务相关表解析错误 %s：%s" % [path, _parser.get_error_message()])
		return null
	return _parser.data


# 转字典, 非字典给空 .
func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 转数组, 非数组给空 .
func AsArray(value: Variant) -> Array:
	return value if value is Array else []