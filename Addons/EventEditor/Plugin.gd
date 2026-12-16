@tool
extends EditorPlugin

## 事件编辑器入口 -- 注册一个右侧停靠面板, 编辑逻辑全部放在 EventEditorPanel.gd.
## 插件只在编辑器进程内工作, 不参与游戏运行时.

const PANEL_PATH := "res://Addons/EventEditor/EventEditorPanel.gd"
# 停靠面板与工具菜单显示的名称
const PANEL_NAME := "事件编辑器"

# 当前挂载的事件编辑器面板实例
var panel: Control = null
# 承载面板的滚动容器, 避免面板过高压垮停靠区
var dock: ScrollContainer = null


# 插件启用时挂载面板并注册工具菜单项
func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item("重载事件编辑器", ReloadPanel)


# 插件停用时移除工具菜单项并卸载面板
func _exit_tree() -> void:
	remove_tool_menu_item("重载事件编辑器")
	UnmountPanel()


# 加载面板脚本并创建右侧停靠面板
func MountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		return
	# 忽略缓存重新加载面板脚本, 支持热重载
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	# 校验资源确实能转成脚本对象
	var _script := _resource as Script
	if _script == null:
		push_error("事件编辑器面板脚本加载失败：" + PANEL_PATH)
		return
	panel = _script.new() as Control
	if panel == null:
		push_error("事件编辑器面板不是控件：" + PANEL_PATH)
		return
	# 面板内容自身最小高度远超编辑器窗口, 直接停靠会把整个停靠区撑爆.
	dock = ScrollContainer.new()
	dock.name = PANEL_NAME
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(panel)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)


# 从停靠区移除并释放面板, 清空引用
func UnmountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		remove_control_from_docks(dock)
		dock.queue_free()
	dock = null
	panel = null


# 先卸载再重新挂载, 供工具菜单热重载使用
func ReloadPanel() -> void:
	UnmountPanel()
	MountPanel()
