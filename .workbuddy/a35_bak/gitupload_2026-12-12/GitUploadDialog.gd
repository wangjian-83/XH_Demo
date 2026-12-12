@tool
extends ConfirmationDialog

const GIT_RUNNER_SCRIPT: Script = preload("res://Addons/GitUpload/GitRunner.gd")

const COLOR_INFO := Color(0.74, 0.78, 0.84)
const COLOR_OK := Color(0.36, 0.8, 0.45)
const COLOR_ERROR := Color(0.95, 0.45, 0.4)

var descriptionEdit: TextEdit = null
var statusLabel: Label = null
var outputEdit: TextEdit = null

var runner = GIT_RUNNER_SCRIPT.new()
var projectRoot := ""
var thread: Thread = null
var threadResult: Dictionary = {}
var running := false
var envSaved := false
var envHad := false
var envValue := ""


func _ready() -> void:
	title = "上传到 Gitee"
	ok_button_text = "上传"
	get_cancel_button().text = "取消"
	dialog_hide_on_ok = false
	exclusive = true
	transient = true
	BuildContent()
	get_ok_button().disabled = true
	confirmed.connect(OnUploadPressed)
	set_process(false)


func Open(projectRoot: String) -> void:
	projectRoot = projectRoot
	if visible:
		popup_centered(Vector2i(640, 520))
		descriptionEdit.grab_focus()
		return
	if running:
		popup_centered(Vector2i(640, 520))
		return
	descriptionEdit.text = ""
	descriptionEdit.editable = true
	outputEdit.text = ""
	outputEdit.hide()
	statusLabel.text = ""
	get_cancel_button().text = "取消"
	get_cancel_button().disabled = false
	get_ok_button().disabled = true
	dialog_close_on_escape = true
	popup_centered(Vector2i(640, 520))
	descriptionEdit.grab_focus()


func BuildContent() -> void:
	var _box := VBoxContainer.new()
	_box.name = "Content"
	_box.custom_minimum_size = Vector2(560, 360)
	_box.add_theme_constant_override("separation", 8)
	add_child(_box)

	var _tip := Label.new()
	_tip.text = "变更说明（作为本次提交的说明）"
	_box.add_child(_tip)

	descriptionEdit = TextEdit.new()
	descriptionEdit.name = "DescriptionEdit"
	descriptionEdit.placeholder_text = "写清楚这次改了什么……"
	descriptionEdit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	descriptionEdit.custom_minimum_size = Vector2(0, 180)
	descriptionEdit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(descriptionEdit)

	statusLabel = Label.new()
	statusLabel.name = "StatusLabel"
	statusLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	statusLabel.add_theme_color_override("font_color", COLOR_INFO)
	_box.add_child(statusLabel)

	outputEdit = TextEdit.new()
	outputEdit.name = "OutputEdit"
	outputEdit.editable = false
	outputEdit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	outputEdit.custom_minimum_size = Vector2(0, 120)
	outputEdit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outputEdit.hide()
	_box.add_child(outputEdit)

	descriptionEdit.text_changed.connect(RefreshOkButton)


func OnUploadPressed() -> void:
	if running:
		return
	var _message := descriptionEdit.text.strip_edges()
	if _message.is_empty():
		return
	running = true
	descriptionEdit.editable = false
	get_ok_button().disabled = true
	get_cancel_button().disabled = true
	dialog_close_on_escape = false
	outputEdit.text = ""
	outputEdit.hide()
	SetStatus("正在提交并推送，请稍候……", COLOR_INFO)
	SetTerminalPromptOff()
	thread = Thread.new()
	var _err := thread.start(RunGit.bind(_message))
	if _err != OK:
		thread = null
		RestoreTerminalPrompt()
		running = false
		descriptionEdit.editable = true
		get_cancel_button().disabled = false
		dialog_close_on_escape = true
		SetStatus("启动后台任务失败：%s" % error_string(_err), COLOR_ERROR)
		RefreshOkButton()
		return
	set_process(true)


func RunGit(message: String) -> void:
	threadResult = runner.Run(projectRoot, message)


func _process(_delta: float) -> void:
	if thread == null or thread.is_alive():
		return
	thread.wait_to_finish()
	thread = null
	set_process(false)
	Finish(threadResult)


func Finish(result: Dictionary) -> void:
	running = false
	RestoreTerminalPrompt()
	descriptionEdit.editable = true
	get_cancel_button().disabled = false
	get_cancel_button().text = "关闭"
	dialog_close_on_escape = true
	RefreshOkButton()
	if bool(result.get("ok", false)):
		if bool(result.get("committed", false)):
			SetStatus("上传成功", COLOR_OK)
		else:
			SetStatus("没有新改动，已推送（或远端已是最新）", COLOR_OK)
		return
	SetStatus("上传失败：%s" % StepLabel(str(result.get("step", ""))), COLOR_ERROR)
	outputEdit.text = str(result.get("output", ""))
	outputEdit.show()


func RefreshOkButton() -> void:
	get_ok_button().disabled = running or descriptionEdit.text.strip_edges().is_empty()


func SetStatus(text: String, color: Color) -> void:
	statusLabel.text = text
	statusLabel.add_theme_color_override("font_color", color)


func StepLabel(step: String) -> String:
	match step:
		"git":
			return "找不到 git"
		"add":
			return "暂存改动"
		"check":
			return "检查改动"
		"commit":
			return "提交"
		"push":
			return "推送"
		_:
			return step


# 无控制台启动 git 时终端提示会一直等输入；关掉它，图形化的凭据窗口不受影响。
func SetTerminalPromptOff() -> void:
	envHad = OS.has_environment("GIT_TERMINAL_PROMPT")
	envValue = OS.get_environment("GIT_TERMINAL_PROMPT")
	envSaved = true
	OS.set_environment("GIT_TERMINAL_PROMPT", "0")


func RestoreTerminalPrompt() -> void:
	if not envSaved:
		return
	if envHad:
		OS.set_environment("GIT_TERMINAL_PROMPT", envValue)
	else:
		OS.unset_environment("GIT_TERMINAL_PROMPT")
	envSaved = false


func _exit_tree() -> void:
	if thread != null:
		thread.wait_to_finish()
		thread = null
	RestoreTerminalPrompt()
