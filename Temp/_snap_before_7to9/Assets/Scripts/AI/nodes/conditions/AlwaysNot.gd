extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 条件节点：从不（false 别名）

func Evaluate(_cond: Dictionary, _actor: Dictionary, _ctx: Dictionary, _lowHpRatio: float) -> bool:
	return false
