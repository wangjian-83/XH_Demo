extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：随机概率（random_chance）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	var _rawRoll: Variant = ctx.get("roll", null)
	var _percent := AILogic.Num(cond.get("value", 50), 50.0)
	return (_rawRoll is int or _rawRoll is float) \
		and float(_rawRoll) < clampf(_percent / 100.0, 0.0, 1.0)
