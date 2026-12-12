extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：靠近点位（point_near）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	return AILogic.CtxDistance(ctx, "pointDist") <= AILogic.Num(cond.get("value", 0), 0.0)
