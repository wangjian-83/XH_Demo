extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：附近有 NPC（npcNear）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# 取条件里的 NPC 键名, 空键时退回使用整体距离 npcDist
	var _npcKey := str(cond.get("key", "")).strip_edges()
	if _npcKey.is_empty():
		return AILogic.CtxDistance(ctx, "npcDist") <= AILogic.Num(cond.get("value", 0), 0.0)
	return AILogic.CtxMapDistance(ctx, "npcDists", _npcKey) <= AILogic.Num(cond.get("value", 0), 0.0)
