extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 条件节点：总是（always）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	return true
