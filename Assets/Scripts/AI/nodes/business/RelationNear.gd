extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：附近有满足关系阈值的人（relationNear）
# 按 valueAxes 的轴比较「我对对方」或「对方对我」的关系值；关系库拔掉或 ctx 缺表时判否。
# 可选 writeTarget=true：命中时把最近命中对象的身份键写进黑板 target.npc，供后续动作沿用目标。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# 关系轴名，空轴判否
	var _axis := str(cond.get("axis", "")).strip_edges()
	if _axis.is_empty():
		return false
	# 比较方式与阈值
	var _op := str(cond.get("compare", "gte")).strip_edges().to_lower()
	var _threshold := AILogic.Num(cond.get("value", 0.0), 0.0)
	# 搜索半径（格）
	var _radius := maxf(AILogic.Num(cond.get("radius", 8.0), 8.0), 0.0)
	# 指定对象（身份键，留空 = 附近任意有记录的对象）
	var _key := str(cond.get("key", "")).strip_edges()
	# 关系方向：self = 我对对方，other = 对方对我
	var _reverse := str(cond.get("direction", "self")).strip_edges().to_lower() == "other"
	# 命中时是否写入黑板当前目标
	var _writeTarget := bool(cond.get("writeTarget", false))
	# 取对应方向的关系表，缺失判否
	var _field := "npcRelationsReverse" if _reverse else "npcRelations"
	var _table: Variant = ctx.get(_field, null)
	if not (_table is Dictionary):
		return false
	# 候选名单：指定对象或附近全部有记录的对象
	var _candidates: Array = []
	if not _key.is_empty():
		_candidates.append(_key)
	else:
		_candidates = (_table as Dictionary).keys()
	# 命中的最近对象（同名多实例距离取最近）
	var _bestKey := ""
	var _bestDist := INF
	for _rawId in _candidates:
		var _targetKey := str(_rawId)
		# 不在搜索半径内跳过；缺距离表时按无穷远判否
		var _dist := AILogic.CtxMapDistance(ctx, "npcDists", _targetKey)
		if _dist > _radius:
			continue
		var _board: Variant = (_table as Dictionary).get(_targetKey, null)
		if not (_board is Dictionary) or not (_board as Dictionary).has(_axis):
			continue
		if _Meets(float((_board as Dictionary)[_axis]), _threshold, _op) and _dist < _bestDist:
			_bestDist = _dist
			_bestKey = _targetKey
	if _bestKey.is_empty():
		return false
	# 命中写入黑板当前目标（动作 target 留空时沿用）
	if _writeTarget:
		var _bb: Variant = ctx.get("bb", null)
		if _bb is Dictionary:
			(_bb as Dictionary)["target.npc"] = _bestKey
	return true


# 数值与阈值比较，未知比较方式判否
func _Meets(value: float, threshold: float, op: String) -> bool:
	match op:
		"gt":
			return value > threshold
		"gte":
			return value >= threshold
		"lt":
			return value < threshold
		"lte":
			return value <= threshold
		"eq":
			return is_equal_approx(value, threshold)
		"neq":
			return not is_equal_approx(value, threshold)
	return false
