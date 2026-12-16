class_name DataLogic
extends RefCounted

# 数据层纯规则：ID 归一，内容表索引，格子/背包结构，移动交换合并判定，掉落抽取，方块配方。
# 全部 static，只读入参并返回结果；不读存档，不发信号，不碰节点。


# 统一 ID 文本：归一实现收在 ConstDefine，模块内沿用这个别名。
static func IdText(value: Variant) -> String:
	return ConstDefine.IdText(value)


# 表内取行：ID 先归一，找不到给空字典。
static func FindRow(items: Dictionary, defId: String) -> Dictionary:
	return items.get(IdText(defId), {}) as Dictionary


# 内容表索引：表名 -> (归一 ID -> 行)。缺表按空数组处理。
static func BuildIndexes(tables: Dictionary) -> Dictionary:
	# 各表索引容器 .
	var _indexes := {
		"items": {},
		"heroes": {},
		"skills": {},
		"statuses": {},
		"enemies": {},
		"artifacts": {},
		# 天赋与心法相关表索引 .
		"talents": {},
		"talentTrees": {},
		"talentNodes": {},
		"heartMethods": {},
		"affixes": {},
		# 词条，附魔与制作配方表索引 .
		"enchantRecipes": {},
		"alchemyRecipes": {},
		"forgeRecipes": {},
		"tailorRecipes": {},
		"talismanRecipes": {},
		"synthRecipes": {},
		# 商店，传授，挖掘与地图相关表索引 .
		"npcShops": {},
		"npcTeach": {},
		"dig": {},
		"digLevels": {},
		"maps": {},
		"graphMaps": {},
		"nodeTypes": {},
	}
	# 内容表按 tag 建索引（旧字符串 id 原值已搬进 tag）；地图图两张表仍按 id。
	var _tagTables := ["items", "heroes", "skills", "statuses", "enemies", "artifacts",
		"talents", "talentTrees", "heartMethods", "affixes", "enchantRecipes",
		"alchemyRecipes", "forgeRecipes", "tailorRecipes", "talismanRecipes", "synthRecipes",
		"npcShops", "npcTeach", "dig", "digLevels", "maps"]
	# 遍历需要建索引的表 .
	for _tableName in ["items", "heroes", "skills", "statuses", "enemies", "artifacts", "talents", "talentTrees", "talentNodes", "heartMethods", "affixes", "enchantRecipes", "alchemyRecipes", "forgeRecipes", "tailorRecipes", "talismanRecipes", "synthRecipes", "npcShops", "npcTeach", "dig", "digLevels", "maps", "graphMaps", "nodeTypes"]:
		# 表的原始行数据 .
		var _rawRows: Variant = tables.get(_tableName, [])
		# 字典表（掉落池等）不建行索引；只索引数组表。
		if not (_rawRows is Array):
			continue
		# 原始行数组 .
		var _rows: Array = _rawRows
		# 当前表索引字典 .
		var _index: Dictionary = _indexes[_tableName]
		# 是否按 tag 建索引 .
		var _useTag := _tagTables.has(_tableName)
		# 遍历表内每一行 .
		for _entry in _rows:
			if not (_entry is Dictionary):
				continue
			# 行索引键 .
			var _key: Variant = ""
			if _useTag:
				_key = str(_entry.get("tag", "")).strip_edges()
				# tag 留空就取名称（保存时 tag 会被补成名称）；id 只是行号，不参与身份。
				if str(_key).is_empty():
					_key = str(_entry.get("name", "")).strip_edges()
			if str(_key).is_empty():
				# 仅非 tag 表（graphMaps / nodeTypes 这类纯 id 表）才退回 id。
				_key = _entry.get("id", "")
			if not str(_key).is_empty():
				_index[IdText(_key)] = _entry
	return _indexes


# 把散落的堆叠铺进定长格子表：空格子填空字典，越界/重复的落不进格子。
static func SlotMap(stacks: Array, size: int) -> Array:
	# 定长格子表 .
	var _slots: Array = []
	_slots.resize(size)
	# 初始化空格子 .
	for _i in range(size):
		_slots[_i] = {}
	# 遍历堆叠填入格子 .
	for _stack in stacks:
		if not (_stack is Dictionary):
			continue
		# 堆叠槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot >= 0 and _slot < size:
			_slots[_slot] = _stack
	return _slots


# 按格子号取堆叠；找不到给空字典。
static func StackAt(stacks: Array, slot: int) -> Dictionary:
	# 遍历棋盘堆叠 .
	for _stack in stacks:
		if int(_stack.get("slot", -1)) == slot:
			return _stack as Dictionary
	return {}


# 先查棋盘，再查溢出背包。
static func StackByUid(stacks: Array, overflow: Array, uid: String) -> Dictionary:
	# 查棋盘堆叠 .
	for _stack in stacks:
		if str(_stack.get("uid", "")) == uid:
			return _stack as Dictionary
	# 查溢出背包堆叠 .
	for _stack in overflow:
		if _stack is Dictionary and str(_stack.get("uid", "")) == uid:
			return _stack as Dictionary
	return {}


# 棋盘 + 溢出背包摊平。
static func AllStacks(stacks: Array, overflow: Array) -> Array:
	# 摊平后的堆叠列表 .
	var _result: Array = []
	# 收集棋盘堆叠 .
	for _stack in stacks:
		_result.append(_stack)
	# 收集溢出背包堆叠 .
	for _stack in overflow:
		if _stack is Dictionary:
			_result.append(_stack)
	return _result


# 数量合计；skipInvalid 跳过非字典条目（方块/溢出里可能有脏数据）。
static func TotalQty(stacks: Array, skipInvalid: bool = false) -> int:
	# 数量合计 .
	var _total := 0
	# 遍历堆叠累加数量 .
	for _stack in stacks:
		if skipInvalid and not (_stack is Dictionary):
			continue
		_total += int(_stack.get("qty", 0))
	return _total


# 最小的空格子号；满格给 -1。
static func FindFreeSlot(stacks: Array, size: int) -> int:
	# 已占用槽位表 .
	var _used: Dictionary = {}
	# 记录已占用槽位 .
	for _stack in stacks:
		_used[int(_stack.get("slot", -1))] = true
	# 找第一个空槽 .
	for _i in range(size):
		if not _used.has(_i):
			return _i
	return -1


# 把散落的堆叠铺进一段连续格子里：base 是这段的首格号，返回定长表，空格子填空字典。
static func SlotMapRange(stacks: Array, base: int, size: int) -> Array:
	# 连续段格子表 .
	var _slots: Array = []
	_slots.resize(size)
	# 初始化空格子 .
	for _i in range(size):
		_slots[_i] = {}
	# 遍历堆叠填入连续段 .
	for _stack in stacks:
		if not (_stack is Dictionary):
			continue
		# 堆叠槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot >= base and _slot < base + size:
			_slots[_slot - base] = _stack
	return _slots


# 一段连续格子里最小的空格子号（返回全局格子号）；满段给 -1。
static func FindFreeSlotInRange(stacks: Array, base: int, size: int) -> int:
	# 已占用槽位表 .
	var _used: Dictionary = {}
	# 记录段内已占槽位 .
	for _stack in stacks:
		# 堆叠槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot >= base and _slot < base + size:
			_used[_slot] = true
	# 找段内第一个空槽 .
	for _i in range(size):
		if not _used.has(base + _i):
			return base + _i
	return -1


# 分类陈列：先按阶，同阶按合成名。
static func ItemsInCategory(items: Dictionary, category: String) -> Array:
	# 分类物品列表 .
	var _result: Array = []
	# 遍历全部物品定义 .
	for _def in items.values():
		if str(_def.get("category", "")) == category:
			_result.append(_def)
	_result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("tier", 0)) == int(b.get("tier", 0)):
			return str(a.get("mergeName", "")) < str(b.get("mergeName", ""))
		return int(a.get("tier", 0)) < int(b.get("tier", 0))
	)
	return _result


# 加权抽取：weight 最小按 1 计，返回 {"id","qty"}；空池给 {}。
static func PickWeighted(pool: Array, rng: RandomNumberGenerator) -> Dictionary:
	# 权重合计 .
	var _total := 0
	# 累加各掉落项权重 .
	for _entry in pool:
		if _entry is String:
			_total += 1
		elif _entry is Dictionary:
			_total += maxi(1, int(_entry.get("weight", 1)))
	if _total <= 0:
		return {}
	# 随机落点 .
	var _roll := rng.randi_range(1, _total)
	# 权重游标 .
	var _cursor := 0
	# 遍历掉落项 .
	for _entry in pool:
		# 当前项权重 .
		var _weight := 1
		# 当前项物品 id .
		var _defId := ""
		# 当前项数量 .
		var _qty := 1
		# 支持字符串写法和带权重字典写法 .
		if _entry is String:
			_defId = str(_entry)
		elif _entry is Dictionary:
			_defId = str(_entry.get("id", ""))
			_weight = maxi(1, int(_entry.get("weight", 1)))
			_qty = int(_entry.get("qty", 1))
		# 累加当前项权重并判断随机落点是否命中 .
		_cursor += _weight
		if _roll <= _cursor and not _defId.is_empty():
			return {"id": _defId, "qty": _qty}
	return {}


# 两件同名同阶，且还能再合成上一阶 => 可合成。
static func CanMerge(sourceDef: Dictionary, targetDef: Dictionary) -> bool:
	return not sourceDef.is_empty() and not targetDef.is_empty() \
		and str(sourceDef.get("mergeKey", "")) == str(targetDef.get("mergeKey", "")) \
		and int(sourceDef.get("tier", 0)) == int(targetDef.get("tier", 0)) \
		and not str(sourceDef.get("next", "")).is_empty()


# 背包内拖动：目标空=移动；同物且不可再合成，目标没满=叠加；否则交换。
static func PlanRearrange(source: Dictionary, target: Dictionary, sourceDef: Dictionary, maxStack: int) -> Dictionary:
	if target.is_empty():
		return {"action": "move"}
	if str(source.get("defId", "")) == str(target.get("defId", "")) \
		and str(sourceDef.get("next", "")).is_empty() \
		and not source.has("equip") and not target.has("equip"):
		# 可叠加数量 .
		var _canAdd := mini(int(source.get("qty", 0)), maxStack - int(target.get("qty", 0)))
		if _canAdd > 0:
			return {"action": "stack", "add": _canAdd}
	return {"action": "swap"}


# 两格合成：同物叠加 -> 同阶同类升阶 -> 交换；不能动时给 error。
static func PlanCombine(source: Dictionary, target: Dictionary, sourceDef: Dictionary, targetDef: Dictionary, maxStack: int) -> Dictionary:
	if source.is_empty():
		return {"action": "none", "error": "emptySource"}
	if target.is_empty():
		return {"action": "move"}
	if str(source.get("defId", "")) == str(target.get("defId", "")) \
		and str(sourceDef.get("next", "")).is_empty() \
		and not source.has("equip") and not target.has("equip"):
		# 可叠加数量 .
		var _canAdd := mini(int(source.get("qty", 0)), maxStack - int(target.get("qty", 0)))
		if _canAdd <= 0:
			return {"action": "none", "error": "stackFull"}
		return {"action": "stack", "add": _canAdd}
	if CanMerge(sourceDef, targetDef):
		return {"action": "merge"}
	return {"action": "swap"}


# 方块配方：3 件同名同阶 -> 升阶；3 件同类同阶 -> 取首个带 next 的产物。
static func MatchCubeRecipe(stacksIn: Array, items: Dictionary) -> Dictionary:
	# 有效堆叠列表 .
	var _stacks: Array = []
	# 有效总件数 .
	var _total := 0
	# 汇总有效堆叠 .
	for _stack in stacksIn:
		if not (_stack is Dictionary):
			continue
		# 物品定义 .
		var _def := FindRow(items, str(_stack.get("defId", "")))
		if _def.is_empty():
			continue
		_stacks.append(_stack)
		_total += int(_stack.get("qty", 0))
	if _total != 3:
		return {"ok": false, "error": "cubeNeedThree", "total": _total}
	# 参与配方的物品定义列表 .
	var _defs: Array = []
	# 收集每个堆叠的定义 .
	for _stack in _stacks:
		_defs.append(FindRow(items, str(_stack.get("defId", ""))))
	# 第一个物品定义 .
	var _first: Dictionary = _defs[0]
	# 是否三件完全相同 .
	var _allSame := true
	# 是否同类同阶 .
	var _sameGroup := true
	# 逐件比对 .
	for _def in _defs:
		if str(_def.get("id", "")) != str(_first.get("id", "")):
			_allSame = false
		if str(_def.get("category", "")) != str(_first.get("category", "")) \
			or int(_def.get("tier", 0)) != int(_first.get("tier", 0)):
			_sameGroup = false
	# 配方产物 id .
	var _outputId := ""
	# 配方类型 .
	var _recipe := ""
	if _allSame:
		_outputId = str(_first.get("next", ""))
		_recipe = "same"
	elif _sameGroup:
		# 找带升阶产物的定义 .
		for _def in _defs:
			if not str(_def.get("next", "")).is_empty():
				_outputId = str(_def.get("next", ""))
				_recipe = "mixedGroup"
				break
	# 不是全部相同也不是同类同阶时直接失败 .
	else:
		return {"ok": false, "error": "noRecipe"}
	if _outputId.is_empty() or FindRow(items, _outputId).is_empty():
		return {"ok": false, "error": "missingNext"}
	# 返回配方产物与配方类型 .
	return {
		"ok": true,
		"outputId": _outputId,
		"output": FindRow(items, _outputId),
		"recipe": _recipe,
	}
