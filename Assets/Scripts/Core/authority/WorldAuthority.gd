# 世界权威插座 , 视图只认命令、状态、推进与两个信号 .
class_name WorldAuthority
extends RefCounted

# 权威协议常量 .
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 权威向视图广播的事件 .
signal EventsOut(events: Array)
# 权威向视图广播的状态 .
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


# 当前权威模式 .
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
