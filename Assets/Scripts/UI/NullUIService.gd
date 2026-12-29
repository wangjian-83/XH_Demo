class_name NullUIService
extends RefCounted

# ui 模块未装载时的空实现, 所有动作空转, 打开类返回 null .
# 不继承 UIService, 模块目录删掉也不影响编译 .


# 登记视图, 空转 .
func RegisterView(_viewId: StringName, _scenePath: String) -> void:
	pass


# 是否有视图, 空块恒 false .
func HasView(_viewId: StringName) -> bool:
	return false


# 登记 screen 宿主, 空块不保存 .
func RegisterScreenHost(_viewId: StringName, _host: Node) -> void:
	pass


# 注销 screen 宿主, 空块无宿主可删 .
func UnregisterScreenHost(_viewId: StringName) -> void:
	pass


# 打开 screen, 空块返回 null .
func OpenScreen(_viewId: StringName, _viewArgs: Dictionary = {}) -> Variant:
	return null


# 打开弹窗, 空块返回 null .
func OpenPopup(_viewId: StringName, _viewArgs: Dictionary = {}, _modal: bool = false,
		_dimAlpha: float = 0.58) -> Variant:
	return null


# 视图关闭回报, 空转 .
func NotifyViewClosing(_view: Variant, _result: Dictionary) -> void:
	pass


# 关闭最上层, 空块恒 false .
func CloseTop() -> bool:
	return false


# 清空界面栈, 空转 .
func CloseAll() -> void:
	pass


# 是否压着任意弹窗, 空块恒 false .
func IsModalOpen() -> bool:
	return false


# 是否有会挡输入的模态弹窗, 空块恒 false .
func IsModalBlocking() -> bool:
	return false


# 是否有 screen 层界面开着, 空块恒 false .
func HasScreenView() -> bool:
	return false


# 指定界面是否开着, 空块恒 false .
func IsViewOpen(_viewId: StringName) -> bool:
	return false


# 关闭指定界面, 空块恒 false .
func CloseView(_viewId: StringName) -> bool:
	return false


# 浮动提示, 空转 .
func Toast(_text: String, _duration: float = 2.0, _kind: String = "info") -> void:
	pass


# 确认框, 空块返回 null .
func Confirm(_title: String, _body: String, _onOk: Callable = Callable(),
		_on_cancel: Callable = Callable(), _ok_text: String = "确定",
		_cancel_text: String = "取消", _placement: String = "center",
		_dimAlpha: float = 0.58) -> Variant:
	return null


# 显示读条遮罩, 空转 .
func ShowLoading(_text: String = "加载中") -> void:
	pass


# 隐藏读条遮罩, 空转 .
func HideLoading() -> void:
	pass


# 改读条状态行, 空转 .
func SetLoadingText(_text: String) -> void:
	pass
