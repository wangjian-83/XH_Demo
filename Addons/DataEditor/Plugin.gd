@tool
extends EditorPlugin

## 数据编辑器入口：注册一个右侧停靠面板（与地图数据编辑器并列）。
## 页面本体在 data_editor_page.gd；本脚本只负责挂载与重载。
## 与本工程其它插件一致：不自动改数据，所有写盘都在页面按钮里。

const PAGE_PATH := "res://Addons/DataEditor/DataEditorPage.gd"
const PANEL_NAME := "数据编辑器"

var page: Control = null


func _enter_tree() -> void:
	MountPage()
	add_tool_menu_item("重载数据编辑器", ReloadPage)


func _exit_tree() -> void:
	remove_tool_menu_item("重载数据编辑器")
	UnmountPage()


func MountPage() -> void:
	if page != null and is_instance_valid(page):
		return
	var _script := LoadPageScript()
	if _script == null:
		push_error("数据编辑器页面脚本加载失败：" + PAGE_PATH)
		return
	page = _script.new() as Control
	if page == null:
		push_error("数据编辑器页面不是 Control：" + PAGE_PATH)
		return
	page.name = PANEL_NAME
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, page)


func UnmountPage() -> void:
	if page != null and is_instance_valid(page):
		remove_control_from_docks(page)
		page.queue_free()
	page = null


func ReloadPage() -> void:
	# 重载是从盘上重读：有没保存的改动时先问一句，别把刚调好的值悄悄丢掉。
	if page != null and is_instance_valid(page) and page.has_method("HasUnsavedChanges") 			and bool(page.call("HasUnsavedChanges")):
		ConfirmReload()
		return
	UnmountPage()
	MountPage()


func ConfirmReload() -> void:
	var _dialog := ConfirmationDialog.new()
	_dialog.title = "数据编辑器：还有没保存的改动"
	_dialog.dialog_text = "重载会从盘上重读，没保存的改动会丢。
先点面板上方的「保存」再重载？"
	_dialog.ok_button_text = "仍然重载"
	_dialog.cancel_button_text = "先保存"
	_dialog.confirmed.connect(func() -> void:
		UnmountPage()
		MountPage())
	_dialog.confirmed.connect(_dialog.queue_free)
	_dialog.canceled.connect(_dialog.queue_free)
	var _host: Node = EditorInterface.get_base_control()
	if _host == null and page != null and is_instance_valid(page):
		_host = page.get_tree().root
	if _host == null:
		return
	_host.add_child(_dialog)
	_dialog.popup_centered()


func LoadPageScript() -> Script:
	var _resource: Resource = ResourceLoader.load(PAGE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	return _resource as Script
