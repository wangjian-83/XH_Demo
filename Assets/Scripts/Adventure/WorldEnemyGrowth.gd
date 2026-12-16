extends RefCounted

# 敌方队伍成长，只放在当前场景内存里，不存盘。包括队伍等级，经验，金币，以及成员穿戴（键是槽位，值是装备实例）。

# MetaLogic 脚本,提供经验结算和装备生成函数 .
const META_LOGIC := preload("res://Assets/Scripts/Meta/MetaLogic.gd")
# DataLogic 脚本,提供按权重抽取奖励的函数 .
const DATA_LOGIC := preload("res://Assets/Scripts/Data/DataLogic.gd")

# 成长总开关,关闭时结算直接返回失败 .
var enabled := false
# 经验开关,关闭后只记金币和掉落,不涨经验 .
var expEnabled := true
# 被动成长,动态等级开启时敌方跟随玩家等级,不涨经验,等级也不随成长改变 .
var passive := false
# 队伍成长表,键是队伍 id,值是等级和经验以及金币和成员穿戴 .
var teams: Dictionary = {}
# 随机数生成器,抽掉落和生成装备词条时用 .
var rng := RandomNumberGenerator.new()
# 装备实例 uid 的自增序号 .
var uidCounter := 0


# 装配成长系统,记录三个开关并清空队伍表,同时重置随机数种子 .
func Setup(enabled: bool, expEnabled: bool = true, passive: bool = false) -> void:
	self.enabled = enabled
	self.expEnabled = expEnabled
	self.passive = passive
	teams.clear()
	rng.randomize()


# 返回成长总开关是否打开 .
func IsEnabled() -> bool:
	return enabled


# 返回经验是否生效,被动成长开启时不算生效 .
func IsExpEnabled() -> bool:
	return expEnabled and not passive


# 返回是否处于被动成长模式 .
func IsPassive() -> bool:
	return passive


# 取指定队伍的成长快照,返回深拷贝,没有该队伍时返回空字典 .
func TeamGrowth(teamId: String) -> Dictionary:
	# 从队伍表里取该队伍的成长行
	var _row: Variant = teams.get(teamId, null)
	return (_row as Dictionary).duplicate(true) if _row is Dictionary else {}


# 结算一次战斗奖励,经验和金币记在队伍上,再按掉落表给成员发装备 .
func ApplyReward(teamId: String, rewards: Dictionary, memberSpecs: Array = []) -> Dictionary:
	if not enabled or teamId.is_empty():
		return {"ok": false, "error": "growthDisabled"}
	# 取出该队伍已有的成长行
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		# 队伍还没有成长行时,用成员里的最高等级做初始等级
		var _baseLevel := 1
		# 遍历成员规格,找出最高等级
		for _raw in memberSpecs:
			if _raw is Dictionary:
				_baseLevel = maxi(_baseLevel, int((_raw as Dictionary).get("level", 1)))
		_row = {"level": maxi(1, _baseLevel), "exp": 0, "gold": 0, "members": {}}
	# 把成长行转成字典继续修改
	var _growthRow: Dictionary = _row
	# 取出成员穿戴表
	var _members: Dictionary = _growthRow.get("members", {})
	# 把这次参战的每个成员都登记进穿戴表
	for _raw in memberSpecs:
		if not (_raw is Dictionary):
			continue
		# 取成员的世界唯一 id
		var _memberId := str((_raw as Dictionary).get("worldMemberId", "")).strip_edges()
		if _memberId.is_empty():
			continue
		EnsureMember(_members, _memberId)
	if _members.is_empty():
		EnsureMember(_members, "leader")
	_growthRow["members"] = _members
	if expEnabled and not passive:
		# 先取奖励里的整队经验
		var _expAmount := maxi(0, int(rewards.get("exp", 0)))
		# 再看有没有按成员列出的经验明细
		var _expRows: Variant = rewards.get("expRewards", [])
		if _expRows is Array and not (_expRows as Array).is_empty():
			_expAmount = 0
			# 明细存在时以明细合计为准
			for _raw in (_expRows as Array):
				if _raw is Dictionary:
					_expAmount += maxi(0, int((_raw as Dictionary).get("exp", 0)))
		# 把经验加到队伍等级上,算出新等级和剩余经验
		var _grown: Dictionary = META_LOGIC.ApplyExp(int(_growthRow.get("level", 1)),
			int(_growthRow.get("exp", 0)), _expAmount)
		_growthRow["level"] = int(_grown.get("level", _growthRow.get("level", 1)))
		_growthRow["exp"] = int(_grown.get("exp", 0))
	_growthRow["gold"] = int(_growthRow.get("gold", 0)) + maxi(0, int(rewards.get("gold", 0)))
	# 取出新的掉落表列表,每个元素是一张权重表
	var _lootLists: Array = rewards.get("lootLists", [])
	if _lootLists.is_empty():
		# 没有新掉落表时兼容旧的单掉落键
		var _legacyKey := str(rewards.get("loot", "")).strip_edges()
		# 旧格式里的掉落次数
		var _legacyCount := maxi(0, int(rewards.get("lootCount", 0)))
		if not _legacyKey.is_empty() and _legacyCount > 0:
			# 取数据管理器来查旧掉落表
			var _data = DataMgr.Instance
			if _data != null:
				# 按旧掉落键取出整张表
				var _pool: Array = _data.GetLootTable(_legacyKey)
				if not _pool.is_empty():
					# 旧格式每抽一次就把整张表追加一份
					for _i in range(_legacyCount):
						_lootLists.append(_pool)
	# 每张掉落表各抽一次并发放
	for _rawList in _lootLists:
		if not (_rawList is Array):
			continue
		# 按权重从这张表里抽一件奖励
		var _picked: Dictionary = DATA_LOGIC.PickWeighted(_rawList, rng)
		if _picked.is_empty():
			continue
		GrantPick(_members, _picked)
	teams[teamId] = _growthRow
	return {"ok": true, "growth": TeamGrowth(teamId)}


# 进战斗前给单位贴上成员等级和已穿戴装备,战斗用的 mods 和技能 id 都预先解析好,战斗核心不用再查数据表 .
func DecorateUnits(teamId: String, units: Array) -> Array:
	# 取该队伍的成长快照
	var _row: Dictionary = TeamGrowth(teamId)
	if _row.is_empty():
		return units
	# 取出成员穿戴表
	var _members: Dictionary = _row.get("members", {})
	# 给每个参战单位贴等级和装备
	for _raw in units:
		if not (_raw is Dictionary):
			continue
		# 当前要处理的单位字典
		var _unit: Dictionary = _raw
		# 优先用单位的世界唯一 id 匹配成员
		var _memberId := str(_unit.get("worldMemberId", "")).strip_edges()
		if _memberId.is_empty():
			_memberId = str(_unit.get("id", ""))
		# 被动成长时等级由动态等级决定,不被成长行覆盖,装备照常贴 .
		if not passive:
			_unit["level"] = int(_row.get("level", _unit.get("level", 1)))
		# 取该成员自己的穿戴记录
		var _member: Dictionary = _members.get(_memberId, {})
		# 取出该成员各槽位的装备
		var _equipped: Dictionary = _member.get("equipped", {})
		# 组装成战斗请求能直接用的列表
		var _equippedList: Array = []
		# 遍历每个已穿戴槽位
		for _slot in _equipped.keys():
			# 取出该槽位的装备实例
			var _instance: Variant = _equipped[_slot]
			if not (_instance is Dictionary) or (_instance as Dictionary).is_empty():
				continue
			_equippedList.append({
				"uid": str(_instance.get("uid", "")),
				"slot": str(_instance.get("slot", _slot)),
				"name": str(_instance.get("name", "")),
				"mods": (_instance.get("mods", {}) as Dictionary).duplicate(true),
				"skillIds": (_instance.get("skillIds", []) as Array).duplicate(true),
				# 玩家击败精英后按实例原样掉落,完整字段随战斗请求带到结算 .
				"defId": str(_instance.get("defId", "")),
				"icon": str(_instance.get("icon", "")),
				"quality": int(_instance.get("quality", 1)),
				"slotName": str(_instance.get("slotName", "")),
				# 属性词缀和附魔等完整字段也一起带上,供战后结算按实例掉落 .
				"stats": (_instance.get("stats", {}) as Dictionary).duplicate(true),
				"affixes": (_instance.get("affixes", []) as Array).duplicate(true),
				"enchantId": str(_instance.get("enchantId", "")),
			})
		_unit["equipped"] = _equippedList
	return units


# 清空所有队伍的成长数据 .
func Clear() -> void:
	teams.clear()


# 玩家捡走的穿戴要从敌方容器里移除,这样精英补刷时不会带着已经掉落的同一件装备回来 .
func RemoveEquipped(teamId: String, uids: Array) -> void:
	# 取出该队伍的成长行
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return
	# 收集要移除的装备 uid
	var _drop := {}
	# 把待移除的 uid 转成字符串集合
	for _raw in uids:
		# 当前这一条的 uid
		var _uid := str(_raw)
		if not _uid.is_empty():
			_drop[_uid] = true
	if _drop.is_empty():
		return
	# 取出成员穿戴表
	var _members: Dictionary = (_row as Dictionary).get("members", {})
	# 遍历每个成员的穿戴
	for _rawId in _members.keys():
		# 当前成员的穿戴记录
		var _member: Dictionary = _members[_rawId]
		# 该成员各槽位的装备
		var _worn: Dictionary = _member.get("equipped", {})
		# 遍历槽位,删掉命中 uid 的装备
		for _slot in _worn.keys():
			# 取出该槽位的装备实例
			var _instance: Variant = _worn[_slot]
			if _instance is Dictionary and _drop.has(str((_instance as Dictionary).get("uid", ""))):
				_worn.erase(_slot)
		_member["equipped"] = _worn


# 确保成员条目存在,不存在就新建一条空穿戴记录并返回 .
func EnsureMember(members: Dictionary, memberId: String) -> Dictionary:
	# 先看该成员是否已有穿戴记录
	var _member: Variant = members.get(memberId, null)
	if not (_member is Dictionary):
		_member = {"equipped": {}}
		members[memberId] = _member
	return _member as Dictionary


# 按奖励条目发装备,只有装备类且已定型并能直接生成的条目才会生成装备实例 .
func GrantPick(members: Dictionary, picked: Dictionary) -> void:
	# 取出奖励物品定义 id
	var _defId := str(picked.get("id", ""))
	# 取出数量,至少按一件算
	var _qty := maxi(1, int(picked.get("qty", 1)))
	# 取数据管理器查物品定义
	var _data = DataMgr.Instance
	if _data == null or _defId.is_empty():
		return
	# 取出物品定义
	var _def: Dictionary = _data.Item(_defId)
	if _def.is_empty():
		return
	# 取出物品的发放配置
	var _grant: Dictionary = _def.get("grant", {})
	if str(_def.get("category", "")) == "equipment" and bool(_def.get("final", false)) \
			and str(_grant.get("type", "")) == "equipment":
		# 按数量逐件生成装备并分配给成员
		for _i in range(_qty):
			GrantEquipment(members, _def, _grant)


# 敌人没有背包,只和当前槽位比评分,更好就换上并把旧件丢掉,不好或同分就丢掉新件 .
func GrantEquipment(members: Dictionary, def: Dictionary, grant: Dictionary) -> void:
	uidCounter += 1
	# 用人造前缀加时间戳和序号拼出实例 uid
	var _uid := "enemyEq_%d_%d" % [Time.get_ticks_usec(), uidCounter]
	# 生成一件随机属性装备实例
	var _instance: Dictionary = META_LOGIC.MakeEquipment(def, grant, _uid, rng)
	_instance["mods"] = InstanceMods(_instance)
	# 看这件装备占哪个槽位
	var _slot := str(_instance.get("slot", ""))
	# 记录最适合接收这件装备的成员 id
	var _bestId := ""
	# 记录最高的评分提升
	var _bestGain := -INF
	# 记录同分时该成员已穿装备数量的比较值
	var _bestCount := 2147483647
	# 遍历所有成员,挑评分提升最大的一个
	for _rawId in members.keys():
		# 当前候选成员的 id
		var _memberId := str(_rawId)
		# 当前候选成员的穿戴记录
		var _member: Dictionary = members[_memberId]
		# 当前候选成员各槽位的装备
		var _equipped: Dictionary = _member.get("equipped", {})
		# 取出该槽位当前装备,没有或类型不对就用空字典
		var _current: Dictionary = _equipped.get(_slot, {}) if _equipped.get(_slot) is Dictionary else {}
		# 新装备评分减去当前装备评分
		var _gain := Score(_instance) - Score(_current)
		if _current.is_empty():
			_gain += 1000.0
		# 记录该成员当前穿戴数量,同分时优先给穿得少的
		var _count := _equipped.size()
		if _gain > _bestGain or (is_equal_approx(_gain, _bestGain) and _count < _bestCount):
			_bestGain = _gain
			_bestId = _memberId
			_bestCount = _count
	if _bestId.is_empty():
		_bestId = str(members.keys()[0])
	# 只有严格更好才换,同分或更差直接丢弃新件 .
	if _bestGain <= 0.0:
		return
	# 取接收装备的成员记录
	var _target: Dictionary = EnsureMember(members, _bestId)
	# 取出该成员当前穿戴表
	var _worn: Dictionary = _target.get("equipped", {})
	_worn[_slot] = _instance
	_target["equipped"] = _worn
	members[_bestId] = _target


# 把装备基础属性和各条词缀属性相加,得到这件装备的最终属性表 .
func InstanceMods(instance: Dictionary) -> Dictionary:
	# 先复制装备基础属性作为最终属性
	var _mods: Dictionary = (instance.get("stats", {}) as Dictionary).duplicate(true)
	# 取数据管理器查词缀定义
	var _data = DataMgr.Instance
	if _data == null:
		return _mods
	# 遍历装备上的每条词缀
	for _affixId in instance.get("affixes", []):
		# 取出词缀定义
		var _affix: Dictionary = _data.Affix(str(_affixId))
		# 取出该词缀提供的属性加成
		var _affixMods: Variant = _affix.get("mods", {})
		if not (_affixMods is Dictionary):
			continue
		# 把词缀属性逐项累加到最终属性上
		for _key in (_affixMods as Dictionary).keys():
			# 当前属性名
			var _keyString := str(_key)
			# 当前词缀给的属性数值
			var _value := float((_affixMods as Dictionary)[_key])
			_mods[_keyString] = float(_mods.get(_keyString, 0.0)) + _value
	return _mods


# 给装备实例打分,用于比较两个槽位的好坏,百分比类属性按 100 倍计分 .
func Score(instance: Dictionary) -> float:
	if instance.is_empty():
		return 0.0
	# 优先用已汇总的 mods,没有再退回基础属性
	var _source: Variant = instance.get("mods", instance.get("stats", {}))
	if not (_source is Dictionary):
		return 0.0
	# 累加各条属性的评分
	var _score := 0.0
	# 遍历所有属性逐项计分
	for _key in (_source as Dictionary).keys():
		# 当前属性名
		var _keyString := str(_key)
		# 当前属性数值
		var _value := float((_source as Dictionary)[_key])
		if _keyString.ends_with("Pct") or _keyString in ["crit", "dodge", "critDamage"]:
			_score += _value * 100.0
		else:
			_score += _value
	return _score
