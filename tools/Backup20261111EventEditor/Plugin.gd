@tool
extends EditorPlugin

## 事件编辑器入口：注册一个右侧停靠面板，编辑逻辑全部放在 event_editor_panel.gd。
## 插件只在编辑器进程内工作，不参与游戏运行时。

const PANEL_PATH := "res://Addons/EventEditor/EventEditorPanel.gd"
const PANEL_NAME := "事件编辑器"

var panel: Control = null
var dock: ScrollContainer = null


func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item("重载事件编辑器", ReloadPanel)


func _exit_tree() -> void:
	remove_tool_menu_item("重载事件编辑器")
	UnmountPanel()


func MountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		return
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	var _script := _resource as Script
	if _script == null:
		push_error("event editor panel script failed to load: " + PANEL_PATH)
		return
	panel = _script.new() as Control
	if panel == null:
		push_error("event editor panel is not a Control: " + PANEL_PATH)
		return
	# 面板内容自身最小高度远超编辑器窗口，直接停靠会把整个停靠区撑爆。
	dock = ScrollContainer.new()
	dock.name = PANEL_NAME
	dock.horizontalScrollMode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.sizeFlagsHorizontal = Control.SIZE_EXPAND_FILL
	panel.sizeFlagsVertical = Control.SIZE_EXPAND_FILL
	dock.add_child(panel)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)


func UnmountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		remove_control_from_docks(dock)
		dock.queue_free()
	dock = null
	panel = null


func ReloadPanel() -> void:
	UnmountPanel()
	MountPanel()
