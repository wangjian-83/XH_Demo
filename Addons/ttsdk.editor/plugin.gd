@tool
extends EditorPlugin
# 主工程导出平台实例
var exportPlatform: EditorExportPlatform
# 分包导出平台实例
var subpackageExportPlatform: EditorExportPlatform

# 插件进入场景树时注册两个导出平台
func _enter_tree() -> void:
	# 预加载并注册主工程与分包两个导出平台
	exportPlatform = preload("res://addons/ttsdk.editor/ExportPlatform.gd").new()
	add_export_platform(exportPlatform)
	subpackageExportPlatform = preload("res://addons/ttsdk.editor/ExportPlatformSubpackage.gd").new()
	add_export_platform(subpackageExportPlatform)

# 插件离开场景树时注销并释放导出平台
func _exit_tree() -> void:
	# 注销并置空两个导出平台实例
	if exportPlatform:
		remove_export_platform(exportPlatform)
		exportPlatform = null
	if subpackageExportPlatform:
		remove_export_platform(subpackageExportPlatform)
		subpackageExportPlatform = null
