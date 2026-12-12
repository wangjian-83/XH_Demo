extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 过渡适配器,把现有 interaction_service 里的 Callable 业务包成 provider .

# matchcall .
var matchCall: Callable
# runcall .
var runCall: Callable


# 装配 .
func Setup(providerId: String, matchCallable: Callable, runCallable: Callable) -> void:
	Id = providerId
	matchCall = matchCallable
	runCall = runCallable


# matches .
func Matches(obj: Dictionary) -> bool:
	return matchCall.is_valid() and bool(matchCall.call(obj))


# interact .
func Interact(_service, obj: Dictionary, heroCell: Vector2i) -> bool:
	return runCall.is_valid() and bool(runCall.call(obj, heroCell))
