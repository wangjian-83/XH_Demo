extends RefCounted

# 条件节点基类：一个条件一个文件，自己实现 evaluate。
# 解释器（AILogic.CheckCondition）只按 id 查表派发，不认识任何具体条件；
# 组合逻辑（数组 / all / any / not / invert）由解释器处理，节点本身不管。


func Evaluate(_cond: Dictionary, _actor: Dictionary, _ctx: Dictionary, _lowHpRatio: float) -> bool:
	return false
