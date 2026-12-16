@tool
extends EditorPlugin

# tt 自动加载单例名称
const TTSDK_AUTOLOAD_NAME = "tt"

# 启用插件时注册自动加载单例
func _enable_plugin() -> void:
	# Add autoloads here.
	add_autoload_singleton(TTSDK_AUTOLOAD_NAME, "res://addons/ttsdk/api/tt.gd")


# 禁用插件时移除自动加载单例
func _disable_plugin() -> void:
	# Remove autoloads here.
	remove_autoload_singleton(TTSDK_AUTOLOAD_NAME)

# 进入编辑器场景树时初始化插件
func _enter_tree() -> void:
	# Initialization of the plugin goes here.
	pass


# 离开编辑器场景树时清理插件
func _exit_tree() -> void:
	# 插件清理逻辑写在这里.
	pass
