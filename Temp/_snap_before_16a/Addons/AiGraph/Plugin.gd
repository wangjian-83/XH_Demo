@tool
extends EditorPlugin

## AI 行为图编辑器入口：只注册「AI 行为图」一个可停靠面板（用户定案 2026-11-15：
## 不再有独立的「情绪调参」「AI 运行参数」dock，两页并入行为图面板的页签）。
## 面板内三个页签：行为图 / 情绪调参 / AI 运行参数，逻辑仍在各自脚本文件里
##（EmotionTuningPanel.gd / AiSettingsPanel.gd 保持独立可 new，供探针测试）。
## 插件只在编辑器进程内工作，不参与游戏运行时。

const PANEL_PATH := "res://Addons/AiGraph/AiGraphPanel.gd"
const PANEL_NAME := "AI 行为图"

const RELOAD_GRAPH_MENU := "重载 AI 行为图编辑器"

var panel: Control = null
var dock: ScrollContainer = null


func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item(RELOAD_GRAPH_MENU, ReloadPanel)


func _exit_tree() -> void:
	remove_tool_menu_item(RELOAD_GRAPH_MENU)
	UnmountPanel()


func MountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		return
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	var _script := _resource as Script
	if _script == null:
		push_error("AI 行为图面板脚本加载失败：" + PANEL_PATH)
		return
	panel = _script.new() as Control
	if panel == null:
		push_error("AI 行为图面板不是 Control：" + PANEL_PATH)
		return
	# 面板内容自身最小高度远超编辑器窗口，直接停靠会把整个停靠区撑爆。
	dock = ScrollContainer.new()
	dock.name = PANEL_NAME
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
