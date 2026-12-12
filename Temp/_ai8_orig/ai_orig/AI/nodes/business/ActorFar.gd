extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：远离主角（actor_far）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# 距离缺席（世界侧没给）不当“远”：宁可继续追，也别把怪瞎放回家。
	var _actorRaw: Variant = ctx.get("actorDist", null)
	return (_actorRaw is int or _actorRaw is float) \
		and float(_actorRaw) > AILogic.Num(cond.get("value", 0), 0.0)
