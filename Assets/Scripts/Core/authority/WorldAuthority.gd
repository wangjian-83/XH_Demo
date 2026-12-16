# 世界权威接口。界面只认命令，状态，推进和两个信号。
class_name WorldAuthority
extends RefCounted

# 公共常量。
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 发给界面的事件。
signal EventsOut(events: Array)
# 状态变化时发给界面。
signal StateChanged(state: Dictionary)


# 执行一条世界命令 , 基类不做实现 .
func ApplyCommand(_cmd: Dictionary) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 取当前世界状态 .
func GetState() -> Dictionary:
	return {}


# 推进一拍 , 返回这一拍的事件 .
func Tick(_dt: float) -> Array:
	return []


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
