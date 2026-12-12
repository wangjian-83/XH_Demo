extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：在空中（airborne）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	return str(ctx.get("mode", "")).to_lower().strip_edges() != "perched"
