extends RefCounted

# 养成模型常量 .
const META_MODEL := preload("res://Assets/Scripts/Meta/MetaModelDefine.gd")

# 制作规则 , 负责读取制作分类与配方配置 , 并判断材料，工作台和产物是否满足条件 .
# 这里只读取数据服务 , 不操作界面节点 , 扣除材料和发放产物由 RecipeExecutor 及其子类完成 .

const DOORS := [
	{"id": "alchemy", "name": "密炼", "table": "alchemyRecipes"},
	{"id": "forge", "name": "锻造", "table": "forgeRecipes"},
	{"id": "tailor", "name": "裁缝", "table": "tailorRecipes"},
	{"id": "talisman", "name": "符箓", "table": "talismanRecipes"},
	{"id": "synth", "name": "合成", "table": "synthRecipes"},
	{"id": "enchant", "name": "附魔", "table": "enchantRecipes"},
]

# 工作台显示名 .
const WORKBENCH_NAMES := {
	"none": "无",
	"furnace": "炉",
	"anvil": "铁砧",
	"loom": "织机",
	"altar": "符案",
	"synthTable": "合成台",
}


# 从配置表 craftDoors.json 读取制作分类列表 . 表为空时使用内置的六个制作分类 , 保证旧存档和旧测试脚本仍能运行 .
static func Doors(data = null) -> Array:
	if data != null:
		# 配置表中读取到的制作分类原始数据 .
		var _rows: Variant = RowsForTable(data, "craftDoors")
		if _rows is Array and not (_rows as Array).is_empty():
			# 整理后的制作分类列表 .
			var _result: Array = []
			# 逐条检查配置表中的制作分类 .
			for _raw in (_rows as Array):
				if not (_raw is Dictionary):
					continue
				# 当前这条制作分类配置 .
				var _row: Dictionary = _raw
				if str(_row.get("id", "")).strip_edges().is_empty():
					continue
				if str(_row.get("name", "")).strip_edges().is_empty():
					_row["name"] = str(_row.get("id", ""))
				if str(_row.get("table", "")).strip_edges().is_empty():
					_row["table"] = "craftRecipes"
				_result.append(_row)
			_result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				# 当前分类的排序值 .
				var _left := int(a.get("order", 0))
				# 参与比较的分类排序值 .
				var _right := int(b.get("order", 0))
				if _left == _right:
					return str(a.get("id", "")) < str(b.get("id", ""))
				return _left < _right)
			if not _result.is_empty():
				return _result
	return DOORS


# 按编号查找一个制作分类的配置 , 找不到时返回空字典 .
static func Door(doorId: String, data = null) -> Dictionary:
	# 遍历全部制作分类 .
	for _entry in Doors(data):
		if str(_entry.get("id", "")) == doorId:
			return _entry
	return {}


# 获取制作分类的显示名称 .
static func DoorName(doorId: String, data = null) -> String:
	# 该编号对应的制作分类配置 .
	var _entry := Door(doorId, data)
	return str(_entry.get("name", doorId))


# 读取某个制作分类下的全部配方 . 配方没有单独指定分类时 , 归入它所在配置表对应的分类 .
static func Recipes(data, doorId: String) -> Array:
	# 该编号对应的制作分类配置 .
	var _entry := Door(doorId, data)
	if _entry.is_empty() or data == null:
		return []
	# 该分类对应的配方表原始数据 .
	var _rows: Variant = RowsForTable(data, str(_entry.get("table", "")))
	if not (_rows is Array):
		return []
	# 属于这个制作分类的配方列表 .
	var _result: Array = []
	# 逐条检查配方表中的配方 .
	for _raw in (_rows as Array):
		if not (_raw is Dictionary):
			continue
		# 当前这条配方配置 .
		var _row: Dictionary = _raw
		# 这条配方所属的制作分类编号 .
		var _rowDoor := str(_row.get("door", doorId))
		if _rowDoor.is_empty():
			_rowDoor = doorId
		if _rowDoor == doorId:
			_result.append(_row)
	return _result


# 遍历所有制作分类的配方表 , 按 tag 或名称查找一条配方 . 找不到时返回空字典 .
static func FindRecipe(data, recipeTag: String) -> Dictionary:
	# 去掉首尾空格后的配方标识 .
	var _key := recipeTag.strip_edges()
	if _key.is_empty() or data == null:
		return {}
	# 遍历全部制作分类 .
	for _entry in Doors(data):
		# 该分类对应的配方表原始数据 .
		var _rows: Variant = RowsForTable(data, str(_entry.get("table", "")))
		if not (_rows is Array):
			continue
		# 逐条检查配方表中的配方 .
		for _raw in (_rows as Array):
			if not (_raw is Dictionary):
				continue
			# 配方的 tag 或名称标签 .
			var _tag := str((_raw as Dictionary).get("tag", "")).strip_edges()
			if _tag.is_empty():
				_tag = str((_raw as Dictionary).get("name", "")).strip_edges()
			if not _tag.is_empty() and _tag == _key:
				return _raw
	return {}


# 配方表由制作分类配置指定 . 已有的表通过 data.Table 读取 , 未知表通过 data.CraftTable 延迟加载 .
static func RowsForTable(data, tableName: String) -> Variant:
	if tableName.is_empty():
		return []
	if data.has_method("CraftTable"):
		return data.CraftTable(tableName)
	return data.Table(tableName)


# 取配方产物条目 .
static func OutputEntries(recipe: Dictionary) -> Array:
	return Entries(recipe.get("output", {}))


# 取配方材料条目 .
static func MaterialEntries(recipe: Dictionary) -> Array:
	return Entries(recipe.get("materials", {}))


# 合成配方里的物品类型要求 , 图纸给出若干类型 , 玩家向合成盒里放入对应物品 , 每个类型算作一项要求 .
# 每条要求包含 match 匹配条件与 threshold 阈值 , match 支持下面这些字段 .
# mergeKey , category , slot , equipType , materialType , runeType , final , name , tag .
# 没有单独写 threshold 时使用配方上的 qualityThreshold .
static func ComponentEntries(recipe: Dictionary) -> Array:
	# 配方要求的物品类型原始数据 .
	var _raw: Variant = recipe.get("components", [])
	# 整理后的物品类型要求列表 .
	var _result: Array = []
	if not (_raw is Array):
		return _result
	# 逐条读取物品类型要求 .
	for _entry in (_raw as Array):
		if not (_entry is Dictionary):
			continue
		# 这一项物品类型的匹配条件 .
		var _matchRaw: Variant = (_entry as Dictionary).get("match", {})
		if not (_matchRaw is Dictionary) or (_matchRaw as Dictionary).is_empty():
			continue
		_result.append({
			"match": (_matchRaw as Dictionary).duplicate(true),
			"threshold": int((_entry as Dictionary).get("threshold", 0)),
			"qualityMin": clampi(int((_entry as Dictionary).get("qualityMin", 0)), 0, 7),
		})
	return _result


# 判断是否为合成盒类型配方 .
static func IsComponentRecipe(recipe: Dictionary) -> bool:
	return not ComponentEntries(recipe).is_empty()


# 判断物品是否命中一个类型条件 .
static func ItemMatches(def: Dictionary, match: Dictionary) -> bool:
	# 逐项检查匹配条件是否满足 .
	for _key in match.keys():
		# 条件要求的值 .
		var _expect: Variant = match[_key]
		match str(_key):
			"mergeKey":
				if MergeKeyOf(def) != str(_expect):
					return false
			"category":
				if str(def.get("category", "")) != str(_expect):
					return false
			"slot":
				# 物品的发放配置 .
				var _grant: Dictionary = def.get("grant", {}) if def.get("grant") is Dictionary else {}
				if str(_grant.get("slot", "")) != str(_expect):
					return false
			"equipType":
				# 规则说明 , 有槽位的装备按槽位对应的装备类型判断 , 没有槽位的粗胚等物品才读取装备类型字段 .
				var _grantDef: Dictionary = def.get("grant", {}) if def.get("grant") is Dictionary else {}
				# 配置中指定的装备槽位 .
				var _slotOf := str(_grantDef.get("slot", "")).strip_edges()
				# 该装备实际对应的装备类型 .
				var _equipTypeOf := META_MODEL.EquipTypeForSlot(_slotOf) if not _slotOf.is_empty() 					else str(def.get("equipType", ""))
				if _equipTypeOf != str(_expect):
					return false
			# 比对材料类型和符文类型 .
			"materialType":
				if str(def.get("materialType", "")) != str(_expect):
					return false
			"runeType":
				if str(def.get("runeType", "")) != str(_expect):
					return false
			# 比对完整形态，名称和标签 .
			"final":
				if bool(def.get("final", false)) != bool(_expect):
					return false
			"name":
				if str(def.get("name", "")) != str(_expect):
					return false
			"tag":
				if str(def.get("tag", "")) != str(_expect):
					return false
			# 不认识的匹配字段直接判定失败 .
			_:
				return false
	return true


# 取物品的合成键 .
static func MergeKeyOf(def: Dictionary) -> String:
	# 物品的合成键 .
	var _key := str(def.get("mergeKey", "")).strip_edges()
	if _key.is_empty():
		_key = str(def.get("name", ""))
	return _key


# 读取背包格子里物品的品质 . 独特装备读取实例上的品质 , 普通物品读取定义中的品质 , 默认按 1 级处理 .
static func StackQuality(data, stack: Dictionary) -> int:
	# 格子里附带的装备实例数据 .
	var _payload: Variant = stack.get("equip", null)
	if _payload is Dictionary and not (_payload as Dictionary).is_empty():
		# 装备实例的品质原始值 .
		var _rawPayload: Variant = (_payload as Dictionary).get("quality", 1)
		if _rawPayload != null:
			return clampi(int(_rawPayload), 1, 7)
	# 物品的定义数据 .
	var _def: Dictionary = data.Item(str(stack.get("defId", "")))
	# 物品定义中的品质原始值 .
	var _raw: Variant = _def.get("quality", 1)
	if _raw == null:
		return 1
	return clampi(int(_raw), 1, 7)


# 计算单项成功率 . 积分越接近阈值成功率越高 , 超过阈值后按衰减系数快速下降 .
static func SlotSuccessRate(points: int, threshold: int, recipe: Dictionary) -> float:
	if threshold <= 0:
		return 1.0
	# 超过阈值后的衰减系数 .
	var _bust := maxf(float(recipe.get("qualityBustPenalty", 0.35)), 0.0)
	# 最低成功率下限 .
	var _minChance := clampf(float(recipe.get("qualityMinChance", 0.05)), 0.0, 1.0)
	if points >= threshold:
		return clampf(1.0 - float(points - threshold) * _bust, 0.0, 1.0)
	# 当前积分与阈值的比例 .
	var _ratio := float(points) / float(threshold)
	return clampf(_minChance + (1.0 - _minChance) * _ratio, 0.0, 1.0)


# 分析合成盒里的物品 . 按图纸要求的类型分组并分别计算成功率 .
# 总成功率是各项成功率之和 , 最高为百分之百 .
# 如果放入的物品不符合任何类型要求 , 或某种要求一件也没有 , 就返回失败 .
static func AnalyzeCube(data, recipe: Dictionary, picks: Array) -> Dictionary:
	# 这张配方要求的物品类型列表 .
	var _slots := ComponentEntries(recipe)
	if _slots.is_empty():
		return {"ok": false, "error": "componentsEmpty", "message": "这张配方没有配类型"}
	if picks.is_empty():
		return {"ok": false, "error": "cubeEmpty", "message": "熔炉里还没放东西"}
	# 配方级别的默认阈值 .
	var _fallbackThreshold := int(recipe.get("qualityThreshold", 0))
	# 每种类型的品质积分 .
	var _points: Array = []
	# 每种类型的物品件数 .
	var _counts: Array = []
	# 每种类型的达标阈值 .
	var _thresholds: Array = []
	# 为每种类型初始化积分，件数和阈值 .
	for _i in range(_slots.size()):
		_points.append(0)
		_counts.append(0)
		# 这种类型的阈值 .
		var _slotThreshold := int((_slots[_i] as Dictionary).get("threshold", 0))
		_thresholds.append(_slotThreshold if _slotThreshold > 0 else _fallbackThreshold)
	# 逐个处理投进去的物品 .
	for _rawPick in picks:
		# 当前处理到的物品数据 .
		var _pick: Dictionary = _rawPick if _rawPick is Dictionary else {}
		if _pick.is_empty():
			return {"ok": false, "error": "badPick", "message": "熔炉里有一件物品数据不完整"}
		# 物品的定义数据 .
		var _def: Dictionary = data.Item(str(_pick.get("defId", "")))
		# 当前物品的品质 .
		var _pickQuality := clampi(int(_pick.get("quality", 1)), 1, 7)
		# 匹配到的物品类型下标 .
		var _slotIndex := -1
		# 查找该物品符合的类型要求 .
		for _i in range(_slots.size()):
			# 品质下限 qualityMin 在分组时生效 , 低于要求的物品不算进这一项 .
			if _pickQuality < int((_slots[_i] as Dictionary).get("qualityMin", 0)):
				continue
			if ItemMatches(_def, (_slots[_i] as Dictionary).get("match", {})):
				_slotIndex = _i
				break
		# 没有任何类型能接受这件物品时返回失败 .
		if _slotIndex < 0:
			return {"ok": false, "error": "itemTypeUnexpected",
				"message": "%s 不属于这张图纸的任何类型" % str(_def.get("name", _pick.get("defId", "")))}
		_points[_slotIndex] = int(_points[_slotIndex]) + clampi(int(_pick.get("quality", 1)), 1, 7)
		_counts[_slotIndex] = int(_counts[_slotIndex]) + 1
	# 检查每种类型是否都有物品 .
	for _i in range(_slots.size()):
		if int(_counts[_i]) <= 0:
			return {"ok": false, "error": "slotEmpty",
				"message": "还差类型：%s" % ComponentLabel(data, (_slots[_i] as Dictionary).get("match", {}))}
	# 每种类型对应的成功率 .
	var _slotRates: Array = []
	# 总成功率 .
	var _total := 0.0
	# 逐项计算每种类型的成功率 .
	for _i in range(_slots.size()):
		# 这种类型的成功率 .
		var _rate := SlotSuccessRate(int(_points[_i]), int(_thresholds[_i]), recipe)
		_slotRates.append(_rate)
		_total += _rate
	return {"ok": true, "points": _points, "counts": _counts, "thresholds": _thresholds,
		"slotRates": _slotRates, "chance": clampf(_total, 0.0, 1.0)}


# 类型条件字段显示名 .
const COMPONENT_FIELD_NAMES := {
	"mergeKey": "类型",
	"category": "类别",
	"slot": "槽位",
	"equipType": "装备类型",
	# 装备类型，材料类型和符文类型字段显示名 .
	"materialType": "材料类型",
	"runeType": "符文类型",
	"final": "完整形态",
	"name": "名称",
	"tag": "标签",
}


# 生成物品类型说明 . 只匹配一种物品时直接显示物品名 , 匹配多种物品时显示条件说明 .
static func ComponentLabel(data, match: Dictionary) -> String:
	# 物品表的原始数据 .
	var _rawDefs: Variant = data.Table("items") if data.has_method("Table") else []
	# 符合条件的物品种数 .
	var _matches := 0
	# 第一条符合条件的物品定义 .
	var _sample: Dictionary = {}
	if _rawDefs is Array:
		# 逐条检查物品定义 .
		for _raw in (_rawDefs as Array):
			if _raw is Dictionary and ItemMatches(_raw, match):
				_matches += 1
				if _sample.is_empty():
					_sample = _raw
	if _matches == 1 and not _sample.is_empty():
		return str(_sample.get("name", ""))
	# 条件说明文本片段 .
	var _parts: Array = []
	# 逐项拼接匹配条件说明 .
	for _key in match.keys():
		_parts.append("%s=%s" % [str(COMPONENT_FIELD_NAMES.get(str(_key), str(_key))), str(match[_key])])
	return "零件（%s）" % " / ".join(_parts)


# 根据合成盒里的物品查找能成立的配方 , 要求类型集合完全匹配 , 按表顺序尝试 .
# 调用方负责提前筛选出已学会且当前可用的配方 .
static func MatchRecipe(data, recipesIn: Array, picks: Array) -> Dictionary:
	# 逐个尝试候选配方 .
	for _raw in recipesIn:
		if not (_raw is Dictionary):
			continue
		# 当前这条配方配置 .
		var _row: Dictionary = _raw
		if not IsComponentRecipe(_row):
			continue
		# 当前配方的合成盒分析结果 .
		var _analysis := AnalyzeCube(data, _row, picks)
		if bool(_analysis.get("ok", false)):
			return _row
	return {}


# 计算固定材料配方的品质积分 , 按物品品质乘以数量累加 , 供旧合成配方使用 .
static func QualityPoints(data, recipe: Dictionary) -> int:
	# 累计品质积分 .
	var _points := 0
	# 逐项计算配方材料 .
	for _entry in MaterialEntries(recipe):
		# 物品的定义数据 .
		var _def: Dictionary = data.Item(str(_entry.get("id", "")))
		# 物品定义中的品质原始值 .
		var _raw: Variant = _def.get("quality", 1)
		# 修正后的有效品质 .
		var _quality := 1
		if _raw != null:
			_quality = clampi(int(_raw), 1, 7)
		_points += _quality * int(_entry.get("qty", 1))
	return _points


# 计算合成盒产出的装备品质 . 先取投入物品品质的平均值并四舍五入 , 最高为 7 级 .
# 平均值作为品质上限 , 下限由平均值减去 qualitySpread 得到 , 且不低于投入物品的最低品质和 1 级 . 成功后在这个范围内随机 .
static func OutputQuality(recipe: Dictionary, picks: Array) -> int:
	# 参与计算的物品件数 .
	var _count := 0
	# 投入物品品质总和 .
	var _total := 0
	# 投入物品中的最低品质 .
	var _lowest := 7
	# 逐个处理投进去的物品 .
	for _raw in picks:
		if not (_raw is Dictionary):
			continue
		# 当前物品的品质 .
		var _quality := clampi(int((_raw as Dictionary).get("quality", 1)), 1, 7)
		_total += _quality
		_lowest = mini(_lowest, _quality)
		_count += 1
	if _count <= 0:
		return 1
	# 产出品质的上限 .
	var _upper := clampi(roundi(float(_total) / float(_count)), 1, 7)
	# 品质允许波动的范围 .
	var _spread := maxi(0, int(recipe.get("qualitySpread", 2)))
	# 产出品质的下限 .
	var _lower := clampi(maxi(_upper - _spread, _lowest), 1, _upper)
	return randi_range(_lower, _upper)


# 计算合成配方的成功率 . 带物品类型要求的配方使用合成盒分析结果 , 各项相加最高为百分之百 .
# 旧的固定材料配方按积分与 qualityThreshold 比较 , 其他制作分类只使用 successChance .
static func SynthSuccessChance(data, recipe: Dictionary, picks: Array = []) -> float:
	if IsComponentRecipe(recipe):
		# 当前配方的合成盒分析结果 .
		var _analysis := AnalyzeCube(data, recipe, picks)
		return float(_analysis.get("chance", 0.0)) if bool(_analysis.get("ok", false)) else 0.0
	# 配方要求的品质阈值 .
	var _threshold := int(recipe.get("qualityThreshold", 0))
	if _threshold <= 0:
		return clampf(float(recipe.get("successChance", 1.0)), 0.0, 1.0)
	return SlotSuccessRate(QualityPoints(data, recipe), _threshold, recipe)


# 把编号到数量的映射转换成条目列表 .
static func Entries(raw: Variant) -> Array:
	# 整理后的条目列表 .
	var _result: Array = []
	if not (raw is Dictionary):
		return _result
	# 逐项读取键值对 .
	for _rawKey in (raw as Dictionary).keys():
		# 这一项的数量 .
		var _qty := int((raw as Dictionary)[_rawKey])
		if _qty <= 0:
			continue
		_result.append({"id": str(_rawKey), "qty": _qty})
	return _result


# 进行结果判定 , 只计算成功或失败 , 不扣除材料也不发放产物 .
# 合成配方按物品类型要求计算成功率 , 其他制作分类使用 successChance , 默认 1.0 表示必定成功 .
static func Judge(data, recipe: Dictionary, picks: Array = []) -> Dictionary:
	if data == null or recipe.is_empty():
		return {"ok": false, "error": "recipeMissing", "success": false, "chance": 0.0}
	# 本次成功率 .
	var _chance := 1.0
	if str(recipe.get("door", "")) == "synth":
		_chance = SynthSuccessChance(data, recipe, picks)
	else:
		_chance = clampf(float(recipe.get("successChance", 1.0)), 0.0, 1.0)
	# 本次是否成功 .
	var _success := true
	if _chance <= 0.0:
		_success = false
	elif _chance < 1.0:
		_success = randf() <= _chance
	return {"ok": true, "chance": _chance, "success": _success}


# 校验制作条件 , 依次检查图纸，工作台，材料和产物 .
# 合成配方例外 , 不要求先学会图纸 , 只检查合成盒里的物品类型是否齐全 .
static func Check(data, recipe: Dictionary, capabilities: Array = [], picks: Array = []) -> Dictionary:
	if data == null or recipe.is_empty():
		return {"ok": false, "error": "recipeMissing", "message": "没有选中配方"}
	# 是否是附魔配方 .
	var _isEnchant := IsEnchantRecipe(recipe)
	if str(recipe.get("door", "")) != "synth":
		# 所需图纸的标签 .
		var _blueprint := str(recipe.get("blueprint", "")).strip_edges()
		if _blueprint.is_empty():
			return {"ok": false, "error": "blueprintMissing", "message": "这张配方没有配图纸"}
		if not data.IsRecipeLearned(_blueprint):
			return {"ok": false, "error": "blueprintLocked", "message": "还没学会这张图纸"}
	# 配方需要的工作台编号 .
	var _workbench := str(recipe.get("workbench", "none"))
	if _workbench != "none" and not capabilities.has(_workbench):
		return {"ok": false, "error": "workbenchMissing",
			"message": "需要工作台：%s" % str(WORKBENCH_NAMES.get(_workbench, _workbench))}
	if _isEnchant:
		if str(recipe.get("output", "")).strip_edges().is_empty():
			return {"ok": false, "error": "outputEmpty", "message": "这张附魔配方没有配附魔"}
		# 附魔所需的货币成本 .
		var _cost: Dictionary = recipe.get("cost", {})
		# 逐项核对每种货币是否足够 .
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				return {"ok": false, "error": "materialShort", "message": "附魔材料不足"}
		return {"ok": true}
	if IsComponentRecipe(recipe):
		# 合成盒检查 , 放入的物品必须都属于要求的类型 , 且每种类型至少有一件 .
		var _analysis := AnalyzeCube(data, recipe, picks)
		if not bool(_analysis.get("ok", false)):
			return _analysis
	else:
		# 配方需要的材料列表 .
		var _materials := MaterialEntries(recipe)
		if _materials.is_empty():
			return {"ok": false, "error": "materialsEmpty", "message": "这张配方没有配材料"}
		# 记录缺少的材料 .
		var _missing: Array = []
		# 逐项核对材料库存 .
		for _entry in _materials:
			# 当前拥有的数量 .
			var _have := int(data.CountItem(str(_entry.get("id", ""))))
			if _have < int(_entry.get("qty", 0)):
				_missing.append({
					"id": str(_entry.get("id", "")),
					"need": int(_entry.get("qty", 0)),
					"have": _have,
				})
		# 记录缺少的材料并拦截制作 .
		if not _missing.is_empty():
			return {"ok": false, "error": "materialShort", "message": "材料不足", "missing": _missing}
	# 本场能力配方只检查能力编号是否配置 .
	if str(recipe.get("landing", "bag")) == "capability":
		if str(recipe.get("capability", "")).strip_edges().is_empty():
			return {"ok": false, "error": "capabilityMissing", "message": "这张配方没有配本场能力"}
		return {"ok": true}
	# 自动生成装备 , 不依赖固定的产物物品定义 , 但必须配置名称和装备槽位 .
	if str(recipe.get("outputMode", "")) == "generated":
		if str(recipe.get("genName", "")).strip_edges().is_empty():
			return {"ok": false, "error": "outputEmpty", "message": "自动生成产物没有配名称"}
		# 自动生成产物的分类 .
		var _genCategory := str(recipe.get("genCategory", "equipment")).strip_edges()
		if not _genCategory.is_empty() and _genCategory != "equipment" 				and str(recipe.get("genTag", "")).strip_edges().is_empty():
			return {"ok": false, "error": "tagMissing",
				"message": "特殊物品需要配特殊标识（机制按它识别）"}
		if _genCategory.is_empty() or _genCategory == "equipment":
			# 自动生成装备的槽位 .
			var _genSlot := str(recipe.get("genSlot", "")).strip_edges()
			if _genSlot.is_empty():
				return {"ok": false, "error": "slotMissing", "message": "自动生成产物没有配装备槽位"}
			if META_MODEL.EquipTypeForSlot(_genSlot).is_empty():
				return {"ok": false, "error": "slotInvalid",
					"message": "自动生成产物的装备槽位不存在：%s" % _genSlot}
		# 自动生成装备还需要检查背包是否有空位 .
		if str(recipe.get("landing", "bag")) == "bag" and data.has_method("FreeBagSlotCount") 				and int(data.FreeBagSlotCount()) < 1:
			return {"ok": false, "error": "bagFull", "message": "背包放不下产物"}
		return {"ok": true}
	# 固定产物配方检查产物配置和背包容量 .
	if OutputEntries(recipe).is_empty():
		return {"ok": false, "error": "outputEmpty", "message": "这张配方没有配产物"}
	if str(recipe.get("landing", "bag")) == "bag" and not BagCanHold(data, OutputEntries(recipe)):
		return {"ok": false, "error": "bagFull", "message": "背包放不下产物"}
	return {"ok": true}


# 判断背包能否放下全部产物 .
static func BagCanHold(data, outputs: Array) -> bool:
	# 需要占用的背包格数 .
	var _required := 0
	# 逐项统计产物 .
	for _entry in outputs:
		# 产物物品编号 .
		var _itemId := str(_entry.get("id", ""))
		# 产物数量 .
		var _qty := int(_entry.get("qty", 0))
		if _qty <= 0:
			continue
		# 产物的定义数据 .
		var _def: Dictionary = data.Item(_itemId)
		# 该物品的堆叠上限 .
		var _maxStack := maxi(1, int(_def.get("stackLimit", 99)))
		# 当前已持有的总数 .
		var _current := int(data.CountItem(_itemId))
		# 当前这一堆还能放多少个 .
		var _room := _maxStack - (_current % _maxStack)
		_required += maxi(1, ceili(float(_qty - mini(_qty, _room)) / _maxStack))
	if not data.has_method("FreeBagSlotCount"):
		return true
	return int(data.FreeBagSlotCount()) >= _required


# 判断是否为完整形态装备 . 这类装备每件占一个背包格 , 不堆叠 , 词条随物品保存 .
static func IsFinalEquipment(def: Dictionary) -> bool:
	if str(def.get("category", "")) != "equipment":
		return false
	if not bool(def.get("final", false)):
		return false
	return str((def.get("grant", {}) as Dictionary).get("type", "")) == "equipment"


# 判断是否为附魔配方 . 产物是附魔编号 , 消耗的货币记录在 cost 里 .
static func IsEnchantRecipe(recipe: Dictionary) -> bool:
	return str(recipe.get("door", "")) == "enchant" \
		or (recipe.get("output") is String and recipe.has("cost"))