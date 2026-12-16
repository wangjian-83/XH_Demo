@tool
extends EditorPlugin

## 随机冒险地图编辑器入口：注册一个右侧停靠面板（与检查器并列），逻辑都在面板脚本里。

const PANEL_PATH := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"

var panel: Control = null


func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item("重载随机地图编辑器", ReloadPanel)


func _exit_tree() -> void:
	remove_tool_menu_item("重载随机地图编辑器")
	UnmountPanel()


func MountPanel() -> void:
	if panel != null and is_instance_valid(panel):
		return
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
	var _packed := _resource as PackedScene
	if _packed == null:
		push_error("随机地图面板加载失败: " + PANEL_PATH)
		return
	panel = _packed.instantiate() as Control
	if panel == null:
		push_error("随机地图面板根节点不是 Control")
		return
	panel.name = "随机冒险地图"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, panel)


func UnmountPanel() -> void:
	if panel != null and is_instance_valid(panel):
		remove_control_from_docks(panel)
		panel.queue_free()
	panel = null


func ReloadPanel() -> void:
	UnmountPanel()
	MountPanel()
