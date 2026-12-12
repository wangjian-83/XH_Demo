# 日志工具 , 统一 INFO、WARN、ERROR 三种输出 .
class_name GameLog
extends RefCounted

# 是否输出 INFO 日志 .
var Verbose := true


# 输出普通日志 .
func Info(message: String, context: Variant = null) -> void:
	if not Verbose:
		return
	if context == null:
		print("[INFO] ", message)
	else:
		print("[INFO] ", message, " | ", context)


# 输出警告 .
func Warn(message: String, context: Variant = null) -> void:
	if context == null:
		push_warning("[WARN] " + message)
	else:
		push_warning("[WARN] " + message + " | " + str(context))


# 输出错误 .
func Error(message: String, context: Variant = null) -> void:
	if context == null:
		push_error("[ERROR] " + message)
	else:
		push_error("[ERROR] " + message + " | " + str(context))
