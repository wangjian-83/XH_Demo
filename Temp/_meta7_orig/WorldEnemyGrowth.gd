extends RefCounted

# 敌方队伍成长（只存当前场景内存，不落盘）,, 队伍级等级/经验/金币 + 成员级穿戴（槽位 → 装备实例） .

# 常量: meta逻辑 .
const META_LOGIC := preload("res://Assets/Scripts/Meta/MetaLogic.gd")
# 常量: 数据逻辑 .
const DATA_LOGIC := preload("res://Assets/Scripts/Data/DataLogic.gd")

# 开关 .
var enabled := false
# 经验开关 .
var expEnabled := true
# 被动成长,动态等级开启时敌方跟随玩家等级，不涨经验,等级不随成长改 .
var passive := false
# teams .
var teams: Dictionary = {}
# rng .
var rng := RandomNumberGenerator.new()
# uidcounter .
var uidCounter := 0


# 装配 .
func Setup(enabled: bool, expEnabled: bool = true, passive: bool = false) -> void:
	self.enabled = enabled
	self.expEnabled = expEnabled
	self.passive = passive
	teams.clear()
	rng.randomize()


# 是否开关 .
func IsEnabled() -> bool:
	return enabled


# 是否经验开关 .
func IsExpEnabled() -> bool:
	return expEnabled and not passive


# 是否passive .
func IsPassive() -> bool:
	return passive


# 队伍成长 .
func TeamGrowth(teamId: String) -> Dictionary:
	var _row: Variant = teams.get(teamId, null)
	return (_row as Dictionary).duplicate(true) if _row is Dictionary else {}


# 结算,经验/金币按队伍记 .
func ApplyReward(teamId: String, rewards: Dictionary, memberSpecs: Array = []) -> Dictionary:
	if not enabled or teamId.is_empty():
		return {"ok": false, "error": "growthDisabled"}
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		var _baseLevel := 1
		for _raw in memberSpecs:
			if _raw is Dictionary:
				_baseLevel = maxi(_baseLevel, int((_raw as Dictionary).get("level", 1)))
		_row = {"level": maxi(1, _baseLevel), "exp": 0, "gold": 0, "members": {}}
	var _growthRow: Dictionary = _row
	var _members: Dictionary = _growthRow.get("members", {})
	for _raw in memberSpecs:
		if not (_raw is Dictionary):
			continue
		var _memberId := str((_raw as Dictionary).get("worldMemberId", "")).strip_edges()
		if _memberId.is_empty():
			continue
		EnsureMember(_members, _memberId)
	if _members.is_empty():
		EnsureMember(_members, "leader")
	_growthRow["members"] = _members
	if expEnabled and not passive:
		var _expAmount := maxi(0, int(rewards.get("exp", 0)))
		var _expRows: Variant = rewards.get("expRewards", [])
		if _expRows is Array and not (_expRows as Array).is_empty():
			_expAmount = 0
			for _raw in (_expRows as Array):
				if _raw is Dictionary:
					_expAmount += maxi(0, int((_raw as Dictionary).get("exp", 0)))
		var _grown: Dictionary = META_LOGIC.ApplyExp(int(_growthRow.get("level", 1)),
			int(_growthRow.get("exp", 0)), _expAmount)
		_growthRow["level"] = int(_grown.get("level", _growthRow.get("level", 1)))
		_growthRow["exp"] = int(_grown.get("exp", 0))
	_growthRow["gold"] = int(_growthRow.get("gold", 0)) + maxi(0, int(rewards.get("gold", 0)))
	var _lootLists: Array = rewards.get("lootLists", [])
	if _lootLists.is_empty():
		var _legacyKey := str(rewards.get("loot", "")).strip_edges()
		var _legacyCount := maxi(0, int(rewards.get("lootCount", 0)))
		if not _legacyKey.is_empty() and _legacyCount > 0:
			var _data = DataMgr.Instance
			if _data != null:
				var _pool: Array = _data.GetLootTable(_legacyKey)
				if not _pool.is_empty():
					for _i in range(_legacyCount):
						_lootLists.append(_pool)
	for _rawList in _lootLists:
		if not (_rawList is Array):
			continue
		var _picked: Dictionary = DATA_LOGIC.PickWeighted(_rawList, rng)
		if _picked.is_empty():
			continue
		GrantPick(_members, _picked)
	teams[teamId] = _growthRow
	return {"ok": true, "growth": TeamGrowth(teamId)}


# 部件进战斗前贴成员等级与已穿戴装备（mods/skill_ids 预解析好，战斗核心不查数据表） .
func DecorateUnits(teamId: String, units: Array) -> Array:
	var _row: Dictionary = TeamGrowth(teamId)
	if _row.is_empty():
		return units
	var _members: Dictionary = _row.get("members", {})
	for _raw in units:
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _memberId := str(_unit.get("worldMemberId", "")).strip_edges()
		if _memberId.is_empty():
			_memberId = str(_unit.get("id", ""))
		# 被动成长（动态等级开启）：等级由动态等级决定，不被成长行覆盖；装备照常贴。
		if not passive:
			_unit["level"] = int(_row.get("level", _unit.get("level", 1)))
		var _member: Dictionary = _members.get(_memberId, {})
		var _equipped: Dictionary = _member.get("equipped", {})
		var _equippedList: Array = []
		for _slot in _equipped.keys():
			var _instance: Variant = _equipped[_slot]
			if not (_instance is Dictionary) or (_instance as Dictionary).is_empty():
				continue
			_equippedList.append({
				"uid": str(_instance.get("uid", "")),
				"slot": str(_instance.get("slot", _slot)),
				"name": str(_instance.get("name", "")),
				"mods": (_instance.get("mods", {}) as Dictionary).duplicate(true),
				"skillIds": (_instance.get("skillIds", []) as Array).duplicate(true),
				# 玩家击败精英后按实例原样掉落，完整字段随战斗请求带到结算。
				"defId": str(_instance.get("defId", "")),
				"icon": str(_instance.get("icon", "")),
				"quality": int(_instance.get("quality", 1)),
				"slotName": str(_instance.get("slotName", "")),
				"stats": (_instance.get("stats", {}) as Dictionary).duplicate(true),
				"affixes": (_instance.get("affixes", []) as Array).duplicate(true),
				"enchantId": str(_instance.get("enchantId", "")),
			})
		_unit["equipped"] = _equippedList
	return units


# 清空 .
func Clear() -> void:
	teams.clear()


# 玩家捡走的穿戴从敌方容器移除,精英补刷时不会带着已掉落的同一件装备回来 .
func RemoveEquipped(teamId: String, uids: Array) -> void:
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return
	var _drop := {}
	for _raw in uids:
		var _uid := str(_raw)
		if not _uid.is_empty():
			_drop[_uid] = true
	if _drop.is_empty():
		return
	var _members: Dictionary = (_row as Dictionary).get("members", {})
	for _rawId in _members.keys():
		var _member: Dictionary = _members[_rawId]
		var _worn: Dictionary = _member.get("equipped", {})
		for _slot in _worn.keys():
			var _instance: Variant = _worn[_slot]
			if _instance is Dictionary and _drop.has(str((_instance as Dictionary).get("uid", ""))):
				_worn.erase(_slot)
		_member["equipped"] = _worn


# ensuremember .
func EnsureMember(members: Dictionary, memberId: String) -> Dictionary:
	var _member: Variant = members.get(memberId, null)
	if not (_member is Dictionary):
		_member = {"equipped": {}}
		members[memberId] = _member
	return _member as Dictionary


# grantpick .
func GrantPick(members: Dictionary, picked: Dictionary) -> void:
	var _defId := str(picked.get("id", ""))
	var _qty := maxi(1, int(picked.get("qty", 1)))
	var _data = DataMgr.Instance
	if _data == null or _defId.is_empty():
		return
	var _def: Dictionary = _data.Item(_defId)
	if _def.is_empty():
		return
	var _grant: Dictionary = _def.get("grant", {})
	if str(_def.get("category", "")) == "equipment" and bool(_def.get("final", false)) \
			and str(_grant.get("type", "")) == "equipment":
		for _i in range(_qty):
			GrantEquipment(members, _def, _grant)


# 敌人没有背包,只比当前槽位，好就换（旧件丢弃），不好就丢新件 .
func GrantEquipment(members: Dictionary, def: Dictionary, grant: Dictionary) -> void:
	uidCounter += 1
	var _uid := "enemy_eq_%d_%d" % [Time.get_ticks_usec(), uidCounter]
	var _instance: Dictionary = META_LOGIC.MakeEquipment(def, grant, _uid, rng)
	_instance["mods"] = InstanceMods(_instance)
	var _slot := str(_instance.get("slot", ""))
	var _bestId := ""
	var _bestGain := -INF
	var _bestCount := 2147483647
	for _rawId in members.keys():
		var _memberId := str(_rawId)
		var _member: Dictionary = members[_memberId]
		var _equipped: Dictionary = _member.get("equipped", {})
		var _current: Dictionary = _equipped.get(_slot, {}) if _equipped.get(_slot) is Dictionary else {}
		var _gain := Score(_instance) - Score(_current)
		if _current.is_empty():
			_gain += 1000.0
		var _count := _equipped.size()
		if _gain > _bestGain or (is_equal_approx(_gain, _bestGain) and _count < _bestCount):
			_bestGain = _gain
			_bestId = _memberId
			_bestCount = _count
	if _bestId.is_empty():
		_bestId = str(members.keys()[0])
	# 只有严格更好才换；同分或更差直接丢新件。
	if _bestGain <= 0.0:
		return
	var _target: Dictionary = EnsureMember(members, _bestId)
	var _worn: Dictionary = _target.get("equipped", {})
	_worn[_slot] = _instance
	_target["equipped"] = _worn
	members[_bestId] = _target


# instancemods .
func InstanceMods(instance: Dictionary) -> Dictionary:
	var _mods: Dictionary = (instance.get("stats", {}) as Dictionary).duplicate(true)
	var _data = DataMgr.Instance
	if _data == null:
		return _mods
	for _affixId in instance.get("affixes", []):
		var _affix: Dictionary = _data.Affix(str(_affixId))
		var _affixMods: Variant = _affix.get("mods", {})
		if not (_affixMods is Dictionary):
			continue
		for _key in (_affixMods as Dictionary).keys():
			var _keyString := str(_key)
			var _value := float((_affixMods as Dictionary)[_key])
			_mods[_keyString] = float(_mods.get(_keyString, 0.0)) + _value
	return _mods


# score .
func Score(instance: Dictionary) -> float:
	if instance.is_empty():
		return 0.0
	var _source: Variant = instance.get("mods", instance.get("stats", {}))
	if not (_source is Dictionary):
		return 0.0
	var _score := 0.0
	for _key in (_source as Dictionary).keys():
		var _keyString := str(_key)
		var _value := float((_source as Dictionary)[_key])
		if _keyString.ends_with("Pct") or _keyString in ["crit", "dodge", "critDamage"]:
			_score += _value * 100.0
		else:
			_score += _value
	return _score
