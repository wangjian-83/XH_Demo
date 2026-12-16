# 视图基类 , 统一屏幕与弹窗的生命周期 .
class_name UIView
extends Control

# 视图关闭信号。
signal Closed(view: UIView, result: Dictionary)

# 打开参数 .
var Args: Dictionary = {}
# 打开方注入的 UI 服务 .
var Ui = null
# 是否正在关闭 .
var closing := false


# 打开视图 , 播淡入 .
func Open(viewArgs: Dictionary, uiRef: Variant) -> void:
	Args = viewArgs
	Ui = uiRef
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	OnOpen()
	show()
	modulate = Color(1, 1, 1, 0)
	# 淡入动画 .
	var _tween := create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.14)


# 关闭视图 , 先通知打开方 .
func Close(result: Dictionary = {}) -> void:
	if closing:
		return
	closing = true
	if Ui != null and is_instance_valid(Ui):
		Ui.NotifyViewClosing(self, result)
	Closed.emit(self, result)
	queue_free()


# 返回键默认行为是关闭 .
func OnBack() -> bool:
	Close()
	return true


# 子类覆盖的打开钩子 .
func OnOpen() -> void:
	pass
