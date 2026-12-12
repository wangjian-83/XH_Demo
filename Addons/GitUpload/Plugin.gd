@tool
extends EditorPlugin

const DIALOG_SCRIPT: Script = preload("res://Addons/GitUpload/GitUploadDialog.gd")
const BUTTON_TEXT := "上传 Git"

var button: Button = null
var dialog: Window = null
var inToolbarContainer := false


func _enter_tree() -> void:
	MountButton()
	add_tool_menu_item("打开 Git 上传", OpenDialog)


func _exit_tree() -> void:
	remove_tool_menu_item("打开 Git 上传")
	if dialog != null and is_instance_valid(dialog):
		dialog.queue_free()
		dialog = null
	UnmountButton()


func MountButton() -> void:
	button = Button.new()
	button.text = BUTTON_TEXT
	button.tooltip_text = "填写变更说明，一键提交并推送到 Gitee"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(OpenDialog)
	var _row := FindWorkspaceRow(EditorInterface.get_base_control())
	if _row == null:
		push_warning("GitUpload: 找不到工作区按钮行，改放顶部工具栏")
		add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, button)
		inToolbarContainer = true
		return
	InsertAfterAssetlib(_row, button)


func UnmountButton() -> void:
	if button == null or not is_instance_valid(button):
		button = null
		return
	if inToolbarContainer:
		remove_control_from_container(EditorPlugin.CONTAINER_TOOLBAR, button)
		inToolbarContainer = false
	button.queue_free()
	button = null


func OpenDialog() -> void:
	if dialog == null or not is_instance_valid(dialog):
		dialog = DIALOG_SCRIPT.new() as Window
		if dialog == null:
			push_error("GitUpload: 对话框脚本实例化失败")
			return
		add_child(dialog)
	dialog.call("Open", ProjectSettings.globalize_path("res://").trim_suffix("/"))


static func FindWorkspaceRow(root: Node) -> HBoxContainer:
	if root == null:
		return null
	var _pending: Array[Node] = [root]
	while not _pending.is_empty():
		var _node: Node = _pending.pop_back()
		if _node is Button and (_node as Button).text.strip_edges() == "2D":
			var _parent := _node.get_parent()
			if _parent is HBoxContainer and IsWorkspaceRow(_parent):
				return _parent
		for _child in _node.get_children():
			_pending.append(_child)
	return null


static func IsWorkspaceRow(row: HBoxContainer) -> bool:
	var _labels := {}
	for _child in row.get_children():
		if _child is Button:
			_labels[(_child as Button).text.strip_edges().to_lower()] = true
	return _labels.has("2d") and _labels.has("3d") and (_labels.has("assetlib") or _labels.has("资产库") or _labels.has("资源库"))


static func InsertAfterAssetlib(row: HBoxContainer, control: Control) -> void:
	var _anchor: Control = null
	for _child in row.get_children():
		if _child is Button:
			var _label: String = (_child as Button).text.strip_edges().to_lower()
			if _label == "assetlib" or _label == "资产库" or _label == "资源库":
				_anchor = _child
				break
	row.add_child(control)
	if _anchor != null:
		row.move_child(control, _anchor.get_index() + 1)
