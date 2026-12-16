class_name BattleItemRules
extends RefCounted





# 取物品类型, 优先 battleItemType 字段 .
static func TypeOf(item: Dictionary) -> String:
	# 直接配置的类型 .
	var _direct := str(item.get("battleItemType", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	
	if IsWeapon(item):
		return "weapon"
	# 战斗使用配置 .
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return ""
	# 动作类型 .
	var _action := str(_use.get("action", "consumable")).to_lower().strip_edges()
	if _action == "throwweapon":
		return "weapon"
	if _action == "rune":
		return "rune"
	if str(_use.get("target", "")).to_lower() == "enemy" \
			and not str(_use.get("status", "")).strip_edges().is_empty():
		return "rune"
	return "medicine"



# 取目标阵营, 优先 battleTarget 字段 .
static func TargetOf(item: Dictionary) -> String:
	# 直接配置的目标 .
	var _direct := str(item.get("battleTarget", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	# 战斗使用配置 .
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	# 使用配置里的目标 .
	var _target := str(_use.get("target", "")).strip_edges()
	if not _target.is_empty():
		return _target
	
	return "enemy" if TypeOf(item) == "weapon" else "ally"



# 取释放距离 .
static func RangeOf(item: Dictionary) -> int:
	if item.has("battleRange"):
		return int(item["battleRange"])
	# 战斗使用配置 .
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.has("range"):
		return int(_use["range"])
	
	return 4 if TypeOf(item) == "weapon" else 1



# 取作用形状 .
static func ShapeOf(item: Dictionary) -> String:
	# 直接配置的形状 .
	var _direct := str(item.get("battleShape", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	return "point"



# 取作用半径 .
static func RadiusOf(item: Dictionary) -> int:
	if item.has("battleRadius"):
		return int(item["battleRadius"])
	return 0



# 取伤害倍率 .
static func DamageRatioOf(item: Dictionary) -> float:
	if item.has("battleDamageRatio"):
		return float(item["battleDamageRatio"])
	return float((item.get("battleUse", {}) as Dictionary).get("damageRatio", 1.0))



# 取固定伤害值 .
static func DamageFlatOf(item: Dictionary) -> int:
	if item.has("battleDamageFlat"):
		return int(item["battleDamageFlat"])
	return int((item.get("battleUse", {}) as Dictionary).get("damageFlat", 0))



# 取治疗量 .
static func HealOf(item: Dictionary) -> int:
	if item.has("battleHeal"):
		return int(item["battleHeal"])
	return int((item.get("battleUse", {}) as Dictionary).get("heal", 0))



# 取回蓝量 .
static func MpOf(item: Dictionary) -> int:
	if item.has("battleMp"):
		return int(item["battleMp"])
	return int((item.get("battleUse", {}) as Dictionary).get("mp", 0))



# 取附带状态 id .
static func StatusOf(item: Dictionary) -> String:
	# 直接配置的状态 .
	var _direct := str(item.get("battleStatus", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	return str((item.get("battleUse", {}) as Dictionary).get("status", "")).strip_edges()



# 取状态持续回合 .
static func StatusRoundsOf(item: Dictionary) -> int:
	if item.has("battleStatusRounds"):
		return int(item["battleStatusRounds"])
	# 战斗使用配置 .
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.has("statusRounds"):
		return int(_use["statusRounds"])
	return int(_use.get("duration", 1))



# 取状态层数 .
static func StatusStacksOf(item: Dictionary) -> int:
	if item.has("battleStatusStacks"):
		return int(item["battleStatusStacks"])
	return int((item.get("battleUse", {}) as Dictionary).get("statusStacks", 1))



# 物品对应的战斗动作 .
static func ActionOf(item: Dictionary) -> String:
	match TypeOf(item):
		"weapon":
			return "throwWeapon"
		"rune":
			return "rune"
		_:
			return "consumable"



# 是否可作为战斗物品 .
static func IsBattleItem(item: Dictionary) -> bool:
	return not TypeOf(item).is_empty()



# 取武器槽位 .
static func WeaponSlotOf(item: Dictionary) -> String:
	# 授予配置 .
	var _grant: Dictionary = item.get("grant", {}) as Dictionary
	# grant 里配置的槽位 .
	var _slot := str(_grant.get("slot", "")).strip_edges()
	if not _slot.is_empty():
		return _slot
	# 合并键 .
	var _merge := str(item.get("mergeKey", "")).strip_edges()
	if not _merge.begins_with("equip"):
		return ""
	# 去掉 equip 前缀的部分 .
	var _family := _merge.trim_prefix("equip")
	return "weapon" if _family == "Sword" else _family



# 是否武器类物品 .
static func IsWeapon(item: Dictionary) -> bool:
	# 物品所在槽位 .
	var _slot := WeaponSlotOf(item)
	return _slot == "weapon" or _slot == "weaponOff"



# 汇总成战斗可用配置 .
static func ConfigOf(item: Dictionary) -> Dictionary:
	return {
		"action": ActionOf(item),
		"target": TargetOf(item),
		"range": RangeOf(item),
		"shape": ShapeOf(item),
		"aoeRadius": RadiusOf(item),
		"damageRatio": DamageRatioOf(item),
		# 伤害, 治疗, 回蓝与状态字段 .
		"damageFlat": DamageFlatOf(item),
		"heal": HealOf(item),
		"mp": MpOf(item),
		"status": StatusOf(item),
		"statusRounds": StatusRoundsOf(item),
		"statusStacks": StatusStacksOf(item),
	}
