@tool
extends EditorPlugin

## AI 行为图编辑器入口, 只注册 "AI 行为图" 一个可停靠面板 (用户定案 2026.11.15,
## 不再有独立的 "情绪调参" "AI 运行参数" dock, 两页并入行为图面板的页签).
## 面板内三个页签, 行为图 / 情绪调参 / AI 运行参数, 逻辑仍在各自脚本文件里
## (EmotionTuningPanel.gd / AiSettingsPanel.gd 保持独立可 new, 供探针测试).
## 插件只在编辑器进程内工作, 不参与游戏运行时.

const PANEL_PATH := "res://Addons/AiGraph/AiGraphPanel.gd"
## 停靠面板标题, 同时作为滚动容器的节点名.
const PANEL_NAME := "AI 行为图"

## 编辑器工具菜单里的重载入口文字, 点它卸载后重新挂载面板.
const RELOAD_GRAPH_MENU := "重载 AI 行为图编辑器"

## 当前挂载的 AI 行为图面板实例, 供卸载和重载时清理.
var panel: Control = null
## 包住面板的滚动容器, 停靠区高度不够时由它负责滚动.
var dock: ScrollContainer = null


## 插件进入编辑器场景树时挂载面板并注册工具菜单重载项.
func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item(RELOAD_GRAPH_MENU, ReloadPanel)


## 插件离开编辑器场景树时移除工具菜单项并卸载面板.
func _exit_tree() -> void:
	remove_tool_menu_item(RELOAD_GRAPH_MENU)
	UnmountPanel()


## 重新加载面板脚本并挂到编辑器右侧停靠槽, 已挂载时直接返回.
func MountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		return
	# 忽略缓存重新读取面板脚本, 改完脚本后重载即可生效.
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	# 转成脚本对象, 后续会 new 出实际面板控件.
	var _script := _resource as Script
	if _script == null:
		push_error("AI 行为图面板脚本加载失败：" + PANEL_PATH)
		return
	panel = _script.new() as Control
	if panel == null:
		push_error("AI 行为图面板不是 Control：" + PANEL_PATH)
		return
	# 面板内容自身最小高度远超编辑器窗口, 直接停靠会把整个停靠区撑爆.
	dock = ScrollContainer.new()
	dock.name = PANEL_NAME
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(panel)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)


## 从停靠区移除面板容器并释放节点, 清空面板和容器引用.
func UnmountPanel() -> void:
	if dock != null and is_instance_valid(dock):
		remove_control_from_docks(dock)
		dock.queue_free()
	dock = null
	panel = null


## 工具菜单重载回调, 先卸载旧面板再重新挂载新面板.
func ReloadPanel() -> void:
	UnmountPanel()
	MountPanel()
