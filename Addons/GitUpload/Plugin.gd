@tool
extends EditorPlugin

# 预加载上传对话框脚本
const DIALOG_SCRIPT: Script = preload("res://Addons/GitUpload/GitUploadDialog.gd")
# 工具栏按钮显示的文字
const BUTTON_TEXT := "上传 Git"

# 工具栏上的上传按钮
var button: Button = null
# 打开后复用的上传对话框
var dialog: Window = null
# 按钮是否放在顶部工具栏容器中
var inToolbarContainer := false


# 进入编辑器时挂载按钮并注册工具菜单项
func _enter_tree() -> void:
	MountButton()
	add_tool_menu_item("打开 Git 上传", OpenDialog)


# 退出编辑器时移除菜单项, 释放对话框并卸载按钮
func _exit_tree() -> void:
	remove_tool_menu_item("打开 Git 上传")
	if dialog != null and is_instance_valid(dialog):
		dialog.queue_free()
		dialog = null
	UnmountButton()


# 创建上传按钮, 优先插入到工作区按钮行
func MountButton() -> void:
	button = Button.new()
	button.text = BUTTON_TEXT
	button.tooltip_text = "填写变更说明，一键提交并推送到 Gitee"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(OpenDialog)
	# 查找编辑器顶部的工作区按钮行
	var _row := FindWorkspaceRow(EditorInterface.get_base_control())
	if _row == null:
		push_warning("GitUpload: 找不到工作区按钮行，改放顶部工具栏")
		add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, button)
		inToolbarContainer = true
		return
	InsertAfterAssetlib(_row, button)


# 从界面移除并释放上传按钮
func UnmountButton() -> void:
	if button == null or not is_instance_valid(button):
		button = null
		return
	if inToolbarContainer:
		remove_control_from_container(EditorPlugin.CONTAINER_TOOLBAR, button)
		inToolbarContainer = false
	button.queue_free()
	button = null


# 创建或复用上传对话框并打开
func OpenDialog() -> void:
	if dialog == null or not is_instance_valid(dialog):
		dialog = DIALOG_SCRIPT.new() as Window
		if dialog == null:
			push_error("GitUpload: 对话框脚本实例化失败")
			return
		add_child(dialog)
	dialog.call("Open", ProjectSettings.globalize_path("res://").trim_suffix("/"))


# 在节点树中查找包含 2D 按钮的工作区行
static func FindWorkspaceRow(root: Node) -> HBoxContainer:
	if root == null:
		return null
	# 用数组保存待遍历的节点, 从根节点开始
	var _pending: Array[Node] = [root]
	while not _pending.is_empty():
		# 取出一个节点并判断它是否为 2D 按钮
		var _node: Node = _pending.pop_back()
		if _node is Button and (_node as Button).text.strip_edges() == "2D":
			# 检查该按钮的父节点是否为工作区按钮行
			var _parent := _node.get_parent()
			if _parent is HBoxContainer and IsWorkspaceRow(_parent):
				return _parent
		# 继续把子节点加入待遍历列表
		for _child in _node.get_children():
			_pending.append(_child)
	return null


# 通过按钮文字判断一行是否为工作区按钮行
static func IsWorkspaceRow(row: HBoxContainer) -> bool:
	# 收集该行所有按钮的小写文字
	var _labels := {}
	# 逐个记录按钮文字, 便于后续判断
	for _child in row.get_children():
		if _child is Button:
			_labels[(_child as Button).text.strip_edges().to_lower()] = true
	return _labels.has("2d") and _labels.has("3d") and (_labels.has("assetlib") or _labels.has("资产库") or _labels.has("资源库"))


# 把控件插入到资产库按钮的后面
static func InsertAfterAssetlib(row: HBoxContainer, control: Control) -> void:
	# 记录资产库按钮作为插入位置参照
	var _anchor: Control = null
	# 在该行中查找资产库按钮
	for _child in row.get_children():
		if _child is Button:
			# 读取按钮的小写文字
			var _label: String = (_child as Button).text.strip_edges().to_lower()
			if _label == "assetlib" or _label == "资产库" or _label == "资源库":
				_anchor = _child
				break
	row.add_child(control)
	if _anchor != null:
		row.move_child(control, _anchor.get_index() + 1)
