extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：靠近落点（perch_near）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# perch_near 用 0 表示“附近没有落点”，所以缺席时按 0 处理，不当成很远
	var _perchDist := AILogic.Num(ctx.get("PerchNear", 0.0), 0.0)
	return _perchDist > 0.0 and _perchDist <= AILogic.Num(cond.get("value", 0), 0.0)
