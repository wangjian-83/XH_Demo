extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：当前动作已完成（actionDone）
# 读执行器每拍算好的 ctx.actionDone：到位 / 停留计时结束 / 说话停顿结束即 true，供普通流程分支判断。

func Evaluate(_cond: Dictionary, _actor: Dictionary, ctx: Dictionary, _lowHpRatio: float) -> bool:
	return AILogic.CtxFlag(ctx, "actionDone")
