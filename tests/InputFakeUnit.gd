extends "res://Assets/Scripts/Input/InputBase.gd"

## 路由单测用的假单元：记录收到的动作，按表决定收不收。

var tag := ""
var stage := 1
var priority := 0
var active := true
var calls: Array = []
var actions: Dictionary = {}


func InputStage() -> int:
	return stage


func InputPriority() -> int:
	return priority


func InputActive() -> bool:
	return active


func OnAction(action: StringName, event: InputEvent) -> bool:
	calls.append(String(action))
	return bool(actions.get(action, false))
