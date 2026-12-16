class_name SkillService
extends RefCounted

# 技能管理器: 技能表, 冷却, 心法词条加成与可用性判断 .
# 战斗核消费这里的数据, 避免界面与战斗各读一份 JSON .

# 数据服务 .
var data = null
# 技能表, tag 为键 .
var skills: Dictionary = {}


# 装配并读技能表 .
func Setup(module: Node) -> bool:
	data = DataMgr.Instance
	if not DataMgr.IsLive():
		return false
	skills.clear()
	# 逐行索引技能表 .
	for _row in data.Table("skills"):
		if _row is Dictionary:
			# 优先用 tag 作键 .
			var _key := str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = ConstDefine.IdText(_row.get("id", ""))
			skills[_key] = _row
	return not skills.is_empty()


# 全部技能表 .
func All() -> Dictionary:
	return skills


# 按 id 取技能 .
func GetSkill(skillId: String) -> Dictionary:
	return skills.get(ConstDefine.IdText(skillId), {}) as Dictionary


# 技能冷却回合数 .
func CooldownFor(skillId: String) -> int:
	return int(GetSkill(skillId).get("cooldown", 0))


# 单位剩余冷却 .
func CooldownLeft(unit: Dictionary, skillId: String) -> int:
	# 单位冷却表 .
	var _cooldowns: Dictionary = unit.get("cooldowns", {})
	return int(_cooldowns.get(ConstDefine.IdText(skillId), 0))


# 技能当前是否可用 .
func CanUse(unit: Dictionary, skillId: String) -> bool:
	return not GetSkill(skillId).is_empty() and CooldownLeft(unit, skillId) <= 0


# 技能伤害词条加成倍率 .
func SkillDamageModifier(unit: Dictionary, skill: Dictionary) -> float:
	# 初始倍率 .
	var _modifier := 1.0
	# 技能标签列表 .
	var _tags: Array = skill.get("tags", [])
	# 累加匹配的心法词条 .
	for _entry in unit.get("skillMods", []):
		if not (_entry is Dictionary):
			continue
		if str(_entry.get("type", "")) != "skillDamage":
			continue
		# 词条限定标签 .
		var _tag := str(_entry.get("tag", ""))
		if _tag.is_empty() or _tags.has(_tag):
			_modifier += float(_entry.get("value", 0.0))
	return _modifier


# 技能描述文本 .
func Describe(skillId: String) -> String:
	# 技能定义 .
	var _skill := GetSkill(skillId)
	return str(_skill.get("desc", ""))
