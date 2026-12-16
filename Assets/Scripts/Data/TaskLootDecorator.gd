extends RefCounted

# 任务物品概率装饰器：正常掉落先结算；只对任务目标物品额外做一次概率判定。
# 加权池不改原权重，避免挤占其他物品；直接概率产出走 BoostChance。

var multipliers: Dictionary = {}


# 装配任务倍率表 .
func Setup(multipliersIn: Dictionary = {}) -> void:
	SetTaskMultipliers(multipliersIn)


# 替换任务倍率表 .
func SetTaskMultipliers(multipliersIn: Dictionary) -> void:
	multipliers.clear()
	# 遍历传入倍率项 .
	for _rawId in multipliersIn.keys():
		# 去空白后的物品键 .
		var _key := str(_rawId).strip_edges()
		# 倍率值 .
		var _multiplier := maxf(float(multipliersIn[_rawId]), 1.0)
		if _key.is_empty() or is_equal_approx(_multiplier, 1.0):
			continue
		multipliers[_key] = _multiplier


# 清空任务倍率表 .
func Clear() -> void:
	multipliers.clear()


# 取任务倍率表副本 .
func Multipliers() -> Dictionary:
	return multipliers.duplicate(true)


# 取某物品的任务倍率 .
func MultiplierFor(itemId: String) -> float:
	return float(multipliers.get(itemId.strip_edges(), 1.0))


# 按任务倍率放大基础概率 .
func BoostChance(itemId: String, baseChance: float) -> float:
	return clampf(baseChance * MultiplierFor(itemId), 0.0, 1.0)


# already 是正常掉落已经拿到的物品条目；已拿到的任务物品不再追加。
func BonusEntries(entries: Array, already: Array, rng: RandomNumberGenerator) -> Array:
	# 额外奖励列表 .
	var _result: Array = []
	if multipliers.is_empty() or entries.is_empty():
		return _result
	# 已获得物品 id 表 .
	var _alreadyIds := {}
	# 收集已获得物品 id .
	for _raw in already:
		if _raw is Dictionary:
			_alreadyIds[str((_raw as Dictionary).get("id", ""))] = true
	# 归一后的掉落条目 .
	var _normalized: Array = []
	# 归一后权重合计 .
	var _totalWeight := 0.0
	# 逐条归一条目 .
	for _raw in entries:
		# 归一条目字典 .
		var _entry: Dictionary = {}
		if _raw is String:
			_entry = {"id": str(_raw), "weight": 1, "qty": 1}
		elif _raw is Dictionary:
			_entry = (_raw as Dictionary).duplicate(true)
		else:
			continue
		# 去空白后的物品 id .
		var _itemId := str(_entry.get("id", "")).strip_edges()
		if _itemId.is_empty():
			continue
		_entry["id"] = _itemId
		_entry["weight"] = maxf(float(_entry.get("weight", 1)), 0.000001)
		_entry["qty"] = maxi(1, int(_entry.get("qty", 1)))
		_normalized.append(_entry)
		_totalWeight += float(_entry["weight"])
	# 逐条做额外判定 .
	for _entry in _normalized:
		# 条目物品 id .
		var _itemId := str(_entry.get("id", ""))
		# 任务倍率 .
		var _multiplier := MultiplierFor(_itemId)
		if _multiplier <= 1.0 or _alreadyIds.has(_itemId):
			continue
		# 原概率 .
		var _baseChance := clampf(float(_entry.get("weight", 1)) / maxf(_totalWeight, 0.000001), 0.0, 1.0)
		# 放大后概率 .
		var _targetChance := clampf(_baseChance * _multiplier, 0.0, 1.0)
		# 额外追加概率 .
		var _extraChance := 0.0
		if _baseChance < 1.0:
			_extraChance = clampf((_targetChance - _baseChance) / (1.0 - _baseChance), 0.0, 1.0)
		if _extraChance > 0.0 and rng.randf() < _extraChance:
			_result.append(_entry.duplicate(true))
	return _result