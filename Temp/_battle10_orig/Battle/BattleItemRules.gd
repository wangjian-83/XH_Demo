class_name BattleItemRules
extends RefCounted





static func TypeOf(item: Dictionary) -> String:
	var _direct := str(item.get("battleItemType", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	
	if IsWeapon(item):
		return "weapon"
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return ""
	var _action := str(_use.get("action", "consumable")).to_lower().strip_edges()
	if _action == "throwWeapon":
		return "weapon"
	if _action == "rune":
		return "rune"
	if str(_use.get("target", "")).to_lower() == "enemy" \
			and not str(_use.get("status", "")).strip_edges().is_empty():
		return "rune"
	return "medicine"



static func TargetOf(item: Dictionary) -> String:
	var _direct := str(item.get("battleTarget", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	var _target := str(_use.get("target", "")).strip_edges()
	if not _target.is_empty():
		return _target
	
	return "enemy" if TypeOf(item) == "weapon" else "ally"



static func RangeOf(item: Dictionary) -> int:
	if item.has("battleRange"):
		return int(item["battleRange"])
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.has("range"):
		return int(_use["range"])
	
	return 4 if TypeOf(item) == "weapon" else 1



static func ShapeOf(item: Dictionary) -> String:
	var _direct := str(item.get("battleShape", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	return "point"



static func RadiusOf(item: Dictionary) -> int:
	if item.has("battleRadius"):
		return int(item["battleRadius"])
	return 0



static func DamageRatioOf(item: Dictionary) -> float:
	if item.has("battleDamageRatio"):
		return float(item["battleDamageRatio"])
	return float((item.get("battleUse", {}) as Dictionary).get("damageRatio", 1.0))



static func DamageFlatOf(item: Dictionary) -> int:
	if item.has("battleDamageFlat"):
		return int(item["battleDamageFlat"])
	return int((item.get("battleUse", {}) as Dictionary).get("damageFlat", 0))



static func HealOf(item: Dictionary) -> int:
	if item.has("battleHeal"):
		return int(item["battleHeal"])
	return int((item.get("battleUse", {}) as Dictionary).get("heal", 0))



static func MpOf(item: Dictionary) -> int:
	if item.has("battleMp"):
		return int(item["battleMp"])
	return int((item.get("battleUse", {}) as Dictionary).get("mp", 0))



static func StatusOf(item: Dictionary) -> String:
	var _direct := str(item.get("battleStatus", "")).strip_edges()
	if not _direct.is_empty():
		return _direct
	return str((item.get("battleUse", {}) as Dictionary).get("status", "")).strip_edges()



static func StatusRoundsOf(item: Dictionary) -> int:
	if item.has("battleStatusRounds"):
		return int(item["battleStatusRounds"])
	var _use: Dictionary = item.get("battleUse", {}) as Dictionary
	if _use.has("statusRounds"):
		return int(_use["statusRounds"])
	return int(_use.get("duration", 1))



static func StatusStacksOf(item: Dictionary) -> int:
	if item.has("battleStatusStacks"):
		return int(item["battleStatusStacks"])
	return int((item.get("battleUse", {}) as Dictionary).get("statusStacks", 1))



static func ActionOf(item: Dictionary) -> String:
	match TypeOf(item):
		"weapon":
			return "throwWeapon"
		"rune":
			return "rune"
		_:
			return "consumable"



static func IsBattleItem(item: Dictionary) -> bool:
	return not TypeOf(item).is_empty()



static func WeaponSlotOf(item: Dictionary) -> String:
	var _grant: Dictionary = item.get("grant", {}) as Dictionary
	var _slot := str(_grant.get("slot", "")).strip_edges()
	if not _slot.is_empty():
		return _slot
	var _merge := str(item.get("mergeKey", "")).strip_edges()
	if not _merge.begins_with("equip_"):
		return ""
	var _family := _merge.trim_prefix("equip_")
	return "weapon" if _family == "sword" else _family



static func IsWeapon(item: Dictionary) -> bool:
	var _slot := WeaponSlotOf(item)
	return _slot == "weapon" or _slot == "weaponOff"



static func ConfigOf(item: Dictionary) -> Dictionary:
	return {
		"action": ActionOf(item),
		"target": TargetOf(item),
		"range": RangeOf(item),
		"shape": ShapeOf(item),
		"aoeRadius": RadiusOf(item),
		"damageRatio": DamageRatioOf(item),
		"damageFlat": DamageFlatOf(item),
		"heal": HealOf(item),
		"mp": MpOf(item),
		"status": StatusOf(item),
		"statusRounds": StatusRoundsOf(item),
		"statusStacks": StatusStacksOf(item),
	}
