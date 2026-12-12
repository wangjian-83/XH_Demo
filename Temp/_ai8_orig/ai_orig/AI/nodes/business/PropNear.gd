extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：附近有可破坏物（prop_near）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	return AILogic.CtxDistance(ctx, "propDist") <= AILogic.Num(cond.get("value", 0), 0.0)
