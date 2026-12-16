@tool
extends EditorPlugin

## 随机冒险地图编辑器入口, 注册一个右侧停靠面板 (与检查器并列), 逻辑都在面板脚本里.

const PANEL_PATH := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"

# 当前挂载的地图编辑面板实例.
var panel: Control = null


# 进入编辑器时挂载面板并添加工具菜单重载项.
func _enter_tree() -> void:
	MountPanel()
	add_tool_menu_item("重载随机地图编辑器", ReloadPanel)


# 退出编辑器时移除菜单项并卸载面板.
func _exit_tree() -> void:
	remove_tool_menu_item("重载随机地图编辑器")
	UnmountPanel()


# 加载场景并实例化面板, 挂到右侧停靠区.
func MountPanel() -> void:
	if panel != null and is_instance_valid(panel):
		return
	# 忽略缓存重新加载面板场景资源.
	var _resource: Resource = ResourceLoader.load(PANEL_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
	# 转成 PackedScene 以便实例化.
	var _packed := _resource as PackedScene
	if _packed == null:
		push_error("随机地图面板加载失败: " + PANEL_PATH)
		return
	# 实例化面板并挂到右侧停靠区, 根节点不是 Control 时报错返回.
	panel = _packed.instantiate() as Control
	if panel == null:
		push_error("随机地图面板根节点不是 Control")
		return
	panel.name = "随机冒险地图"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, panel)


# 从停靠区移除面板并释放实例.
func UnmountPanel() -> void:
	if panel != null and is_instance_valid(panel):
		remove_control_from_docks(panel)
		panel.queue_free()
	panel = null


# 先卸载再重新挂载, 用来热重载面板脚本改动.
func ReloadPanel() -> void:
	UnmountPanel()
	MountPanel()
