extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

## 过渡适配器：把现有 interaction_service 里的 Callable 业务包成 provider。
## 目的是先立注册表/热换缝，行为零变化；下一阶段再把 Callable 里的逻辑搬成独立 provider。

var match: Callable
var run: Callable


func Setup(providerId: String, matchCallable: Callable, runCallable: Callable) -> void:
	id = providerId
	match = matchCallable
	run = runCallable


func Matches(obj: Dictionary) -> bool:
	return match.is_valid() and bool(match.call(obj))


func Interact(service, obj: Dictionary, heroCell: Vector2i) -> bool:
	return run.is_valid() and bool(run.call(obj, heroCell))
