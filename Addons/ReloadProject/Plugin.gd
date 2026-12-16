@tool
extends EditorPlugin

## 顶部工具栏按钮 (就在播放按钮旁边), 保存并重启编辑器,
## 等同菜单 项目 里的 重新加载当前项目. 改完插件/脚本后一键重载, 不用每次翻菜单.

const BUTTON_TEXT := "重新加载项目"

# 工具栏上的重新加载按钮实例.
var button: Button = null


# 进入编辑器时创建按钮并挂到顶部工具栏.
func _enter_tree() -> void:
	button = Button.new()
	button.text = BUTTON_TEXT
	button.tooltip_text = "保存并重启编辑器，重新加载全部插件与脚本（等同 项目 → 重新加载当前项目）。"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(ReloadProject)
	add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, button)


# 退出编辑器时把按钮从工具栏移除并释放.
func _exit_tree() -> void:
	if button == null or not is_instance_valid(button):
		button = null
		return
	remove_control_from_container(EditorPlugin.CONTAINER_TOOLBAR, button)
	button.queue_free()
	button = null


# 触发编辑器重启, 先保存再重新加载整个项目.
func ReloadProject() -> void:
	# 等同菜单里的 "重新加载当前项目", 先保存再重启整个编辑器.
	EditorInterface.restart_editor()
