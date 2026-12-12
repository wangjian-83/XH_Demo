extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：附近有发怒的 NPC（npc_angry_near）
# 自己实现判断；解释器只按 id 派发，不认识这里的逻辑。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	var _angryKey := str(cond.get("key", "")).strip_edges()
	if _angryKey.is_empty():
		return AILogic.CtxDistance(ctx, "npcAngryDist") <= AILogic.Num(cond.get("value", 0), 0.0)
	return AILogic.CtxMapDistance(ctx, "npcAngryDists", _angryKey) <= AILogic.Num(cond.get("value", 0), 0.0)
