extends RefCounted

# 养成模型常量 .
const META_MODEL := preload("res://Assets/Scripts/Meta/MetaModelDefine.gd")

# 生产规则（纯数据侧）：门类表、配方读取、校验口径。
# 只读数据服务，不碰节点；扣材料与产出落点在 recipe_executor 子类里。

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


# 门类清单以数据表 craft_doors.json 为准；表缺失时退回内置六门，保证旧档/旧探针可跑。
static func Doors(data = null) -> Array:
	if data != null:
		var _rows: Variant = RowsForTable(data, "craftDoors")
		if _rows is Array and not (_rows as Array).is_empty():
			var _result: Array = []
			for _raw in (_rows as Array):
				if not (_raw is Dictionary):
					continue
				var _row: Dictionary = _raw
				if str(_row.get("id", "")).strip_edges().is_empty():
					continue
				if str(_row.get("name", "")).strip_edges().is_empty():
					_row["name"] = str(_row.get("id", ""))
				if str(_row.get("table", "")).strip_edges().is_empty():
					_row["table"] = "craftRecipes"
				_result.append(_row)
			_result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var _left := int(a.get("order", 0))
				var _right := int(b.get("order", 0))
				if _left == _right:
					return str(a.get("id", "")) < str(b.get("id", ""))
				return _left < _right)
			if not _result.is_empty():
				return _result
	return DOORS


# 按 id 取门类定义 .
static func Door(doorId: String, data = null) -> Dictionary:
	for _entry in Doors(data):
		if str(_entry.get("id", "")) == doorId:
			return _entry
	return {}


# 取门类显示名 .
static func DoorName(doorId: String, data = null) -> String:
	var _entry := Door(doorId, data)
	return str(_entry.get("name", doorId))


# 某门类的配方（按表顺序）；行的 door 缺省时按所在表认门。
static func Recipes(data, doorId: String) -> Array:
	var _entry := Door(doorId, data)
	if _entry.is_empty() or data == null:
		return []
	var _rows: Variant = RowsForTable(data, str(_entry.get("table", "")))
	if not (_rows is Array):
		return []
	var _result: Array = []
	for _raw in (_rows as Array):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _rowDoor := str(_row.get("door", doorId))
		if _rowDoor.is_empty():
			_rowDoor = doorId
		if _rowDoor == doorId:
			_result.append(_row)
	return _result


# 在所有门类的配方表里按 tag 找一条配方；tag 留空按名称识别，找不到给空字典。
static func FindRecipe(data, recipeTag: String) -> Dictionary:
	var _key := recipeTag.strip_edges()
	if _key.is_empty() or data == null:
		return {}
	for _entry in Doors(data):
		var _rows: Variant = RowsForTable(data, str(_entry.get("table", "")))
		if not (_rows is Array):
			continue
		for _raw in (_rows as Array):
			if not (_raw is Dictionary):
				continue
			var _tag := str((_raw as Dictionary).get("tag", "")).strip_edges()
			if _tag.is_empty():
				_tag = str((_raw as Dictionary).get("name", "")).strip_edges()
			if not _tag.is_empty() and _tag == _key:
				return _raw
	return {}


# 配方表现在也由门类数据指定：已知表走 data.Table，未知表走 data.CraftTable 懒加载。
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


# 类型空格（合成门）：图纸给一组类型，玩家往合成盒里随便放；每个类型算一格。
# 每条 {"match": {键:值}, "threshold": n} 就是一个类型格；match 支持
# merge_key/category/slot/equip_type/material_type/rune_type/final/name/tag，
# threshold 缺省用配方级 quality_threshold。
static func ComponentEntries(recipe: Dictionary) -> Array:
	var _raw: Variant = recipe.get("components", [])
	var _result: Array = []
	if not (_raw is Array):
		return _result
	for _entry in (_raw as Array):
		if not (_entry is Dictionary):
			continue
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
	for _key in match.keys():
		var _expect: Variant = match[_key]
		match str(_key):
			"mergeKey":
				if MergeKeyOf(def) != str(_expect):
					return false
			"category":
				if str(def.get("category", "")) != str(_expect):
					return false
			"slot":
				var _grant: Dictionary = def.get("grant", {}) if def.get("grant") is Dictionary else {}
				if str(_grant.get("slot", "")) != str(_expect):
					return false
			"equipType":
				# 硬规则：有槽位的装备按「槽位→装备类型」判；粗胚等无槽位件才读字段。
				var _grantDef: Dictionary = def.get("grant", {}) if def.get("grant") is Dictionary else {}
				var _slotOf := str(_grantDef.get("slot", "")).strip_edges()
				var _equipTypeOf := META_MODEL.EquipTypeForSlot(_slotOf) if not _slotOf.is_empty() 					else str(def.get("equipType", ""))
				if _equipTypeOf != str(_expect):
					return false
			"materialType":
				if str(def.get("materialType", "")) != str(_expect):
					return false
			"runeType":
				if str(def.get("runeType", "")) != str(_expect):
					return false
			"final":
				if bool(def.get("final", false)) != bool(_expect):
					return false
			"name":
				if str(def.get("name", "")) != str(_expect):
					return false
			"tag":
				if str(def.get("tag", "")) != str(_expect):
					return false
			_:
				return false
	return true


# 取物品的合成键 .
static func MergeKeyOf(def: Dictionary) -> String:
	var _key := str(def.get("mergeKey", "")).strip_edges()
	if _key.is_empty():
		_key = str(def.get("name", ""))
	return _key


# 背包格子的品质：独特物品读格子里那份实例，普通物品读定义（缺省按白 1）。
static func StackQuality(data, stack: Dictionary) -> int:
	var _payload: Variant = stack.get("equip", null)
	if _payload is Dictionary and not (_payload as Dictionary).is_empty():
		var _rawPayload: Variant = (_payload as Dictionary).get("quality", 1)
		if _rawPayload != null:
			return clampi(int(_rawPayload), 1, 7)
	var _def: Dictionary = data.Item(str(stack.get("defId", "")))
	var _raw: Variant = _def.get("quality", 1)
	if _raw == null:
		return 1
	return clampi(int(_raw), 1, 7)


# 单格成功率：积分越接近阈值越高，超过阈值按爆点快速衰减。
static func SlotSuccessRate(points: int, threshold: int, recipe: Dictionary) -> float:
	if threshold <= 0:
		return 1.0
	var _bust := maxf(float(recipe.get("qualityBustPenalty", 0.35)), 0.0)
	var _minChance := clampf(float(recipe.get("qualityMinChance", 0.05)), 0.0, 1.0)
	if points >= threshold:
		return clampf(1.0 - float(points - threshold) * _bust, 0.0, 1.0)
	var _ratio := float(points) / float(threshold)
	return clampf(_minChance + (1.0 - _minChance) * _ratio, 0.0, 1.0)


# 合成盒分析：把放进去的每件物品按图纸类型归组，逐格算成功率；
# 总成功率 = 各格成功率相加，封顶 100%（超过按 100 算）。
# 任一物品类型不在图纸里、或某个要求的类型一件都没有 → ok=false（点了静默无反应）。
static func AnalyzeCube(data, recipe: Dictionary, picks: Array) -> Dictionary:
	var _slots := ComponentEntries(recipe)
	if _slots.is_empty():
		return {"ok": false, "error": "componentsEmpty", "message": "这张配方没有配类型"}
	if picks.is_empty():
		return {"ok": false, "error": "cubeEmpty", "message": "熔炉里还没放东西"}
	var _fallbackThreshold := int(recipe.get("qualityThreshold", 0))
	var _points: Array = []
	var _counts: Array = []
	var _thresholds: Array = []
	for _i in range(_slots.size()):
		_points.append(0)
		_counts.append(0)
		var _slotThreshold := int((_slots[_i] as Dictionary).get("threshold", 0))
		_thresholds.append(_slotThreshold if _slotThreshold > 0 else _fallbackThreshold)
	for _rawPick in picks:
		var _pick: Dictionary = _rawPick if _rawPick is Dictionary else {}
		if _pick.is_empty():
			return {"ok": false, "error": "badPick", "message": "熔炉里有一件物品数据不完整"}
		var _def: Dictionary = data.Item(str(_pick.get("defId", "")))
		var _pickQuality := clampi(int(_pick.get("quality", 1)), 1, 7)
		var _slotIndex := -1
		for _i in range(_slots.size()):
			# 品质要求（qualityMin）在归组时生效：低于要求的不算这一格。
			if _pickQuality < int((_slots[_i] as Dictionary).get("qualityMin", 0)):
				continue
			if ItemMatches(_def, (_slots[_i] as Dictionary).get("match", {})):
				_slotIndex = _i
				break
		if _slotIndex < 0:
			return {"ok": false, "error": "itemTypeUnexpected",
				"message": "%s 不属于这张图纸的任何类型" % str(_def.get("name", _pick.get("defId", "")))}
		_points[_slotIndex] = int(_points[_slotIndex]) + clampi(int(_pick.get("quality", 1)), 1, 7)
		_counts[_slotIndex] = int(_counts[_slotIndex]) + 1
	for _i in range(_slots.size()):
		if int(_counts[_i]) <= 0:
			return {"ok": false, "error": "slotEmpty",
				"message": "还差类型：%s" % ComponentLabel(data, (_slots[_i] as Dictionary).get("match", {}))}
	var _slotRates: Array = []
	var _total := 0.0
	for _i in range(_slots.size()):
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
	"materialType": "材料类型",
	"runeType": "符文类型",
	"final": "完整形态",
	"name": "名称",
	"tag": "标签",
}


# 零件文案：只命中一种物品时用物品名；命中多种时用条件说明（“任意武器”类）。
static func ComponentLabel(data, match: Dictionary) -> String:
	var _rawDefs: Variant = data.Table("items") if data.has_method("Table") else []
	var _matches := 0
	var _sample: Dictionary = {}
	if _rawDefs is Array:
		for _raw in (_rawDefs as Array):
			if _raw is Dictionary and ItemMatches(_raw, match):
				_matches += 1
				if _sample.is_empty():
					_sample = _raw
	if _matches == 1 and not _sample.is_empty():
		return str(_sample.get("name", ""))
	var _parts: Array = []
	for _key in match.keys():
		_parts.append("%s=%s" % [str(COMPONENT_FIELD_NAMES.get(str(_key), str(_key))), str(match[_key])])
	return "零件（%s）" % "、".join(_parts)


# 隐匿配方：按合成盒内容反查能成立的配方（类型集合完全匹配，先按表序）。
# 调用方负责先筛掉没学会/不适用的配方。
static func MatchRecipe(data, recipesIn: Array, picks: Array) -> Dictionary:
	for _raw in recipesIn:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if not IsComponentRecipe(_row):
			continue
		var _analysis := AnalyzeCube(data, _row, picks)
		if bool(_analysis.get("ok", false)):
			return _row
	return {}


# 固定材料配方的点数：按 定义品质×数量 算（旧合成配方用）。
static func QualityPoints(data, recipe: Dictionary) -> int:
	var _points := 0
	for _entry in MaterialEntries(recipe):
		var _def: Dictionary = data.Item(str(_entry.get("id", "")))
		var _raw: Variant = _def.get("quality", 1)
		var _quality := 1
		if _raw != null:
			_quality = clampi(int(_raw), 1, 7)
		_points += _quality * int(_entry.get("qty", 1))
	return _points


# 成品品质（合成盒生成物，只对装备有意义）：全部投入物品品质的平均值（四舍五入、封顶金 7）
# 为上限，下限 = 平均值 − quality_spread（不低于投入物品最低品质、不低于 1），成功后均匀随机。
static func OutputQuality(recipe: Dictionary, picks: Array) -> int:
	var _count := 0
	var _total := 0
	var _lowest := 7
	for _raw in picks:
		if not (_raw is Dictionary):
			continue
		var _quality := clampi(int((_raw as Dictionary).get("quality", 1)), 1, 7)
		_total += _quality
		_lowest = mini(_lowest, _quality)
		_count += 1
	if _count <= 0:
		return 1
	var _upper := clampi(roundi(float(_total) / float(_count)), 1, 7)
	var _spread := maxi(0, int(recipe.get("qualitySpread", 2)))
	var _lower := clampi(maxi(_upper - _spread, _lowest), 1, _upper)
	return randi_range(_lower, _upper)


# 合成门成功率（只此一门）：类型空格配方走合成盒分析（各格相加封顶 100%）；
# 旧固定材料配方仍按 积分 vs quality_threshold；其余门只用 success_chance。
static func SynthSuccessChance(data, recipe: Dictionary, picks: Array = []) -> float:
	if IsComponentRecipe(recipe):
		var _analysis := AnalyzeCube(data, recipe, picks)
		return float(_analysis.get("chance", 0.0)) if bool(_analysis.get("ok", false)) else 0.0
	var _threshold := int(recipe.get("qualityThreshold", 0))
	if _threshold <= 0:
		return clampf(float(recipe.get("successChance", 1.0)), 0.0, 1.0)
	return SlotSuccessRate(QualityPoints(data, recipe), _threshold, recipe)


# 把 {id:qty} 转成条目数组 .
static func Entries(raw: Variant) -> Array:
	var _result: Array = []
	if not (raw is Dictionary):
		return _result
	for _rawKey in (raw as Dictionary).keys():
		var _qty := int((raw as Dictionary)[_rawKey])
		if _qty <= 0:
			continue
		_result.append({"id": str(_rawKey), "qty": _qty})
	return _result


# 判定（纯计算）：读条结束时只掷成功/失败，不做任何扣料与产出。
# 合成门用类型格成功率；其余门用 success_chance（缺省 1.0 必成）。
static func Judge(data, recipe: Dictionary, picks: Array = []) -> Dictionary:
	if data == null or recipe.is_empty():
		return {"ok": false, "error": "recipeMissing", "success": false, "chance": 0.0}
	var _chance := 1.0
	if str(recipe.get("door", "")) == "synth":
		_chance = SynthSuccessChance(data, recipe, picks)
	else:
		_chance = clampf(float(recipe.get("successChance", 1.0)), 0.0, 1.0)
	var _success := true
	if _chance <= 0.0:
		_success = false
	elif _chance < 1.0:
		_success = randf() <= _chance
	return {"ok": true, "chance": _chance, "success": _success}


# 校验：图纸（已学会的图纸 tag）→ 工作台 → 材料 → 产物。
# 合成门例外：图纸不需要学习，面板全列，只看合成盒里的材料类型是否齐。
static func Check(data, recipe: Dictionary, capabilities: Array = [], picks: Array = []) -> Dictionary:
	if data == null or recipe.is_empty():
		return {"ok": false, "error": "recipeMissing", "message": "没有选中配方"}
	var _isEnchant := IsEnchantRecipe(recipe)
	if str(recipe.get("door", "")) != "synth":
		var _blueprint := str(recipe.get("blueprint", "")).strip_edges()
		if _blueprint.is_empty():
			return {"ok": false, "error": "blueprintMissing", "message": "这张配方没有配图纸"}
		if not data.IsRecipeLearned(_blueprint):
			return {"ok": false, "error": "blueprintLocked", "message": "还没学会这张图纸"}
	var _workbench := str(recipe.get("workbench", "none"))
	if _workbench != "none" and not capabilities.has(_workbench):
		return {"ok": false, "error": "workbenchMissing",
			"message": "需要工作台：%s" % str(WORKBENCH_NAMES.get(_workbench, _workbench))}
	if _isEnchant:
		if str(recipe.get("output", "")).strip_edges().is_empty():
			return {"ok": false, "error": "outputEmpty", "message": "这张附魔配方没有配附魔"}
		var _cost: Dictionary = recipe.get("cost", {})
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				return {"ok": false, "error": "materialShort", "message": "附魔材料不足"}
		return {"ok": true}
	if IsComponentRecipe(recipe):
		# 合成盒：所有投进去的物品都要在图纸类型里，且每个要求的类型至少一件。
		var _analysis := AnalyzeCube(data, recipe, picks)
		if not bool(_analysis.get("ok", false)):
			return _analysis
	else:
		var _materials := MaterialEntries(recipe)
		if _materials.is_empty():
			return {"ok": false, "error": "materialsEmpty", "message": "这张配方没有配材料"}
		var _missing: Array = []
		for _entry in _materials:
			var _have := int(data.CountItem(str(_entry.get("id", ""))))
			if _have < int(_entry.get("qty", 0)):
				_missing.append({
					"id": str(_entry.get("id", "")),
					"need": int(_entry.get("qty", 0)),
					"have": _have,
				})
		if not _missing.is_empty():
			return {"ok": false, "error": "materialShort", "message": "材料不足", "missing": _missing}
	if str(recipe.get("landing", "bag")) == "capability":
		if str(recipe.get("capability", "")).strip_edges().is_empty():
			return {"ok": false, "error": "capabilityMissing", "message": "这张配方没有配本场能力"}
		return {"ok": true}
	# 自动生成装备：不需要产物物品数据，但名称基与槽位必须有。
	if str(recipe.get("outputMode", "")) == "generated":
		if str(recipe.get("genName", "")).strip_edges().is_empty():
			return {"ok": false, "error": "outputEmpty", "message": "自动生成产物没有配名称"}
		var _genCategory := str(recipe.get("genCategory", "equipment")).strip_edges()
		if not _genCategory.is_empty() and _genCategory != "equipment" 				and str(recipe.get("genTag", "")).strip_edges().is_empty():
			return {"ok": false, "error": "tagMissing",
				"message": "特殊物品需要配特殊标识（机制按它识别）"}
		if _genCategory.is_empty() or _genCategory == "equipment":
			var _genSlot := str(recipe.get("genSlot", "")).strip_edges()
			if _genSlot.is_empty():
				return {"ok": false, "error": "slotMissing", "message": "自动生成产物没有配装备槽位"}
			if META_MODEL.EquipTypeForSlot(_genSlot).is_empty():
				return {"ok": false, "error": "slotInvalid",
					"message": "自动生成产物的装备槽位不存在：%s" % _genSlot}
		if str(recipe.get("landing", "bag")) == "bag" and data.has_method("FreeBagSlotCount") 				and int(data.FreeBagSlotCount()) < 1:
			return {"ok": false, "error": "bagFull", "message": "背包放不下产物"}
		return {"ok": true}
	if OutputEntries(recipe).is_empty():
		return {"ok": false, "error": "outputEmpty", "message": "这张配方没有配产物"}
	if str(recipe.get("landing", "bag")) == "bag" and not BagCanHold(data, OutputEntries(recipe)):
		return {"ok": false, "error": "bagFull", "message": "背包放不下产物"}
	return {"ok": true}


# 判断背包能否放下全部产物 .
static func BagCanHold(data, outputs: Array) -> bool:
	var _required := 0
	for _entry in outputs:
		var _itemId := str(_entry.get("id", ""))
		var _qty := int(_entry.get("qty", 0))
		if _qty <= 0:
			continue
		var _def: Dictionary = data.Item(_itemId)
		var _maxStack := maxi(1, int(_def.get("stackLimit", 99)))
		var _current := int(data.CountItem(_itemId))
		var _room := _maxStack - (_current % _maxStack)
		_required += maxi(1, ceili(float(_qty - mini(_qty, _room)) / _maxStack))
	if not data.has_method("FreeBagSlotCount"):
		return true
	return int(data.FreeBagSlotCount()) >= _required


# 完整形态装备：产出一件独特物品（占一个背包格、不堆叠，词条随物品走）。
static func IsFinalEquipment(def: Dictionary) -> bool:
	if str(def.get("category", "")) != "equipment":
		return false
	if not bool(def.get("final", false)):
		return false
	return str((def.get("grant", {}) as Dictionary).get("type", "")) == "equipment"


# 附魔配方：产出是附魔 id（字符串），材料在 cost 里按货币记。
static func IsEnchantRecipe(recipe: Dictionary) -> bool:
	return str(recipe.get("door", "")) == "enchant" \
		or (recipe.get("output") is String and recipe.has("cost"))