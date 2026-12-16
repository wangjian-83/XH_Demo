extends "res://Assets/Scripts/AI/nodes/AIConditionNode.gd"

# 业务条件节点：目标离本次追逐起点超过给定格数（chaseFar）
# 追逐范围看的是"追逐起点 → 目标"，不是"怪 → 目标"，也不是出生格。
# 距离缺失时判否：宁可继续追，也不把怪瞎放回家。

func Evaluate(cond: Dictionary, actor: Dictionary, ctx: Dictionary, lowHpRatio: float) -> bool:
	# 取追逐起点到目标的距离, 只有数字才继续比较
	var _raw: Variant = ctx.get("chaseDist", null)
	return (_raw is int or _raw is float) \
		and float(_raw) > AILogic.Num(cond.get("value", 0), 0.0)