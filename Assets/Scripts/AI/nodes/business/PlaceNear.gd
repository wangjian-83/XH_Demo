extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：靠近地点（placeNear）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# 取地点种类，空种类直接判否 .
	var _place := str(cond.get("place", "")).strip_edges()
	if _place.is_empty():
		return false
	# 地点库拔掉时 ctx.placeDists 为空，CtxMapDistance 给很远，条件自然为假 .
	return AILogic.CtxMapDistance(ctx, "placeDists", _place) <= AILogic.Num(cond.get("value", 0), 0.0)
