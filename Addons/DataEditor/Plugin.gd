@tool
extends EditorPlugin

## 数据编辑器入口 -- 注册一个右侧停靠面板 (与地图数据编辑器并列).
## 页面本体在 DataEditorPage.gd, 本脚本只负责挂载与重载.
## 与本工程其它插件一致 -- 不自动改数据, 所有写盘都在页面按钮里.

const PAGE_PATH := "res://Addons/DataEditor/DataEditorPage.gd"
# 停靠面板显示名称.
const PANEL_NAME := "数据编辑器"

# 当前挂载的页面实例, 为空表示未挂载.
var page: Control = null


# 插件进入编辑器树时挂载页面并注册重载菜单.
func _enter_tree() -> void:
	MountPage()
	add_tool_menu_item("重载数据编辑器", ReloadPage)


# 插件离开编辑器树时移除菜单并卸载页面.
func _exit_tree() -> void:
	remove_tool_menu_item("重载数据编辑器")
	UnmountPage()


# 创建页面脚本实例并加入右侧停靠槽.
func MountPage() -> void:
	if page != null and is_instance_valid(page):
		return
	# 加载页面脚本资源, 失败时为空.
	var _script := LoadPageScript()
	if _script == null:
		# 脚本加载失败时输出错误并停止挂载.
		push_error("数据编辑器页面脚本加载失败：" + PAGE_PATH)
		return
	page = _script.new() as Control
	if page == null:
		push_error("数据编辑器页面不是 Control：" + PAGE_PATH)
		return
	page.name = PANEL_NAME
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, page)


# 从停靠槽移除页面并释放实例.
func UnmountPage() -> void:
	if page != null and is_instance_valid(page):
		remove_control_from_docks(page)
		page.queue_free()
	page = null


# 重新挂载页面, 有未保存改动时先确认.
func ReloadPage() -> void:
	# 重载是从盘上重读 -- 有没保存的改动时先问一句, 别把刚调好的值悄悄丢掉.
	if page != null and is_instance_valid(page) and page.has_method("HasUnsavedChanges") 			and bool(page.call("HasUnsavedChanges")):
		ConfirmReload()
		return
	UnmountPage()
	MountPage()


# 弹出确认框询问是否放弃未保存改动后重载.
func ConfirmReload() -> void:
	# 重载确认对话框.
	var _dialog := ConfirmationDialog.new()
	# 设置重载确认框的标题, 提示文字和按钮文案.
	_dialog.title = "数据编辑器：还有没保存的改动"
	_dialog.dialog_text = "重载会从盘上重读，没保存的改动会丢。
先点面板上方的「保存」再重载？"
	_dialog.ok_button_text = "仍然重载"
	_dialog.cancel_button_text = "先保存"
	# 确认后卸载并重新挂载页面.
	_dialog.confirmed.connect(func() -> void:
		UnmountPage()
		MountPage())
	_dialog.confirmed.connect(_dialog.queue_free)
	_dialog.canceled.connect(_dialog.queue_free)
	# 优先用编辑器主控件作为对话框父节点.
	var _host: Node = EditorInterface.get_base_control()
	if _host == null and page != null and is_instance_valid(page):
		_host = page.get_tree().root
	if _host == null:
		return
	_host.add_child(_dialog)
	_dialog.popup_centered()


# 忽略缓存重新加载页面脚本资源.
func LoadPageScript() -> Script:
	# 从盘上读到的页面脚本资源.
	var _resource: Resource = ResourceLoader.load(PAGE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	return _resource as Script
