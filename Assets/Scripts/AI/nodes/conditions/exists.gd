extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 左值解析 .
const LEFT_VALUE := preload("res://Assets/Scripts/AI/nodes/LeftValue.gd")

# 条件节点：存在（算子）
# 左值 + 比较值；左值解析在 left_value.gd，这里只管这一种比较。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, _lowHpRatio: float) -> bool:
	# 解析左值, ok 为真即表示该值存在
	var _left := LEFT_VALUE.Read(str(cond.get("left", "")), str(cond.get("key", "")), actor, ctx)
	return bool(_left.get("ok", false))
