extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 过渡适配器, 把现有 interaction service 里的 Callable 业务包成 provider .

# 认领目标的回调, 返回目标是否由这个提供器处理 .
var matchCall: Callable
# 执行交互的回调, 返回交互是否成功 .
var runCall: Callable


# 设置提供器编号并保存两个回调 .
func Setup(providerId: String, matchCallable: Callable, runCallable: Callable) -> void:
	Id = providerId
	matchCall = matchCallable
	runCall = runCallable


# 认领目标, 交给 matchCall 判定 .
func Matches(obj: Dictionary) -> bool:
	return matchCall.is_valid() and bool(matchCall.call(obj))


# 执行交互, 交给 runCall 处理 .
func Interact(_service, obj: Dictionary, heroCell: Vector2i) -> bool:
	return runCall.is_valid() and bool(runCall.call(obj, heroCell))
