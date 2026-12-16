@tool
extends ConfirmationDialog

# 预加载 git 执行器脚本
const GIT_RUNNER_SCRIPT: Script = preload("res://Addons/GitUpload/GitRunner.gd")

# 普通提示文字的颜色
const COLOR_INFO := Color(0.74, 0.78, 0.84)
# 成功状态文字的颜色
const COLOR_OK := Color(0.36, 0.8, 0.45)
# 失败状态文字的颜色
const COLOR_ERROR := Color(0.95, 0.45, 0.4)

# 变更说明输入框
var descriptionEdit: TextEdit = null
# 显示当前状态的标签
var statusLabel: Label = null
# 显示 git 输出的文本框
var outputEdit: TextEdit = null

# 负责执行 git 流程的执行器实例
var runner = GIT_RUNNER_SCRIPT.new()
# 当前项目根目录路径
var projectRoot := ""
# 后台执行 git 的线程
var thread: Thread = null
# 后台线程返回的结果
var threadResult: Dictionary = {}
# 是否正在执行上传任务
var running := false
# 是否已保存终端提示环境变量
var envSaved := false
# 原来是否已经设置过该环境变量
var envHad := false
# 原来的环境变量值
var envValue := ""


# 初始化对话框的文案, 按钮和信号连接
func _ready() -> void:
	title = "上传到 Gitee"
	ok_button_text = "上传"
	get_cancel_button().text = "取消"
	dialog_hide_on_ok = false
	exclusive = true
	transient = true
	BuildContent()
	# 搭建内容后先禁用上传按钮, 并连接确认信号
	get_ok_button().disabled = true
	confirmed.connect(OnUploadPressed)
	set_process(false)


# 打开对话框, 重置界面状态并聚焦说明输入框
func Open(rootPath: String) -> void:
	projectRoot = rootPath
	if visible:
		popup_centered(Vector2i(640, 520))
		descriptionEdit.grab_focus()
		return
	if running:
		popup_centered(Vector2i(640, 520))
		return
	# 清空上一次的说明和输出, 恢复编辑状态
	descriptionEdit.text = ""
	descriptionEdit.editable = true
	outputEdit.text = ""
	outputEdit.hide()
	statusLabel.text = ""
	# 恢复取消按钮的文案和可用状态
	get_cancel_button().text = "取消"
	get_cancel_button().disabled = false
	get_ok_button().disabled = true
	dialog_close_on_escape = true
	popup_centered(Vector2i(640, 520))
	descriptionEdit.grab_focus()


# 搭建对话框内的输入区, 状态标签和输出区
func BuildContent() -> void:
	# 创建纵向布局容器并设置最小尺寸与间距
	var _box := VBoxContainer.new()
	_box.name = "Content"
	_box.custom_minimum_size = Vector2(560, 360)
	_box.add_theme_constant_override("separation", 8)
	add_child(_box)

	# 创建并添加说明输入框上方的提示标签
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


# 点击上传按钮后校验说明, 锁定界面并启动后台任务
func OnUploadPressed() -> void:
	if running:
		return
	# 读取并去掉说明文字首尾的空白
	var _message := descriptionEdit.text.strip_edges()
	if _message.is_empty():
		return
	# 锁定界面, 防止任务执行期间重复点击或关闭对话框
	running = true
	descriptionEdit.editable = false
	get_ok_button().disabled = true
	get_cancel_button().disabled = true
	dialog_close_on_escape = false
	outputEdit.text = ""
	outputEdit.hide()
	# 关闭终端提示, 准备在后台线程执行 git
	SetStatus("正在提交并推送，请稍候……", COLOR_INFO)
	SetTerminalPromptOff()
	thread = Thread.new()
	# 在后台线程启动 git 流程, 并检查启动是否成功
	var _err := thread.start(RunGit.bind(_message))
	if _err != OK:
		thread = null
		RestoreTerminalPrompt()
		running = false
		# 启动失败时恢复界面状态并显示错误信息
		descriptionEdit.editable = true
		get_cancel_button().disabled = false
		dialog_close_on_escape = true
		SetStatus("启动后台任务失败：%s" % error_string(_err), COLOR_ERROR)
		RefreshOkButton()
		return
	set_process(true)


# 后台线程入口, 执行 git 提交和推送并保存结果
func RunGit(message: String) -> void:
	threadResult = runner.Run(projectRoot, message)


# 每帧检查后台线程, 结束后取回结果并完成收尾
func _process(_delta: float) -> void:
	if thread == null or thread.is_alive():
		return
	thread.wait_to_finish()
	thread = null
	set_process(false)
	Finish(threadResult)


# 上传结束后恢复界面, 并根据结果展示状态和输出
func Finish(result: Dictionary) -> void:
	running = false
	RestoreTerminalPrompt()
	descriptionEdit.editable = true
	get_cancel_button().disabled = false
	get_cancel_button().text = "关闭"
	dialog_close_on_escape = true
	RefreshOkButton()
	# 成功时根据是否产生新提交显示不同提示
	if bool(result.get("ok", false)):
		if bool(result.get("committed", false)):
			SetStatus("上传成功", COLOR_OK)
		else:
			SetStatus("没有新改动，已推送（或远端已是最新）", COLOR_OK)
		return
	SetStatus("上传失败：%s" % StepLabel(str(result.get("step", ""))), COLOR_ERROR)
	outputEdit.text = str(result.get("output", ""))
	outputEdit.show()


# 根据运行状态和说明内容刷新上传按钮的可用状态
func RefreshOkButton() -> void:
	get_ok_button().disabled = running or descriptionEdit.text.strip_edges().is_empty()


# 设置状态标签的文字和颜色
func SetStatus(text: String, color: Color) -> void:
	statusLabel.text = text
	statusLabel.add_theme_color_override("font_color", color)


# 把内部步骤名转换成界面显示的中文说明
func StepLabel(step: String) -> String:
	match step:
		# 依次匹配各步骤名并返回对应文案
		"git":
			return "找不到 git"
		"add":
			return "暂存改动"
		"check":
			return "检查改动"
		# 提交和推送步骤的界面文案
		"commit":
			return "提交"
		"push":
			return "推送"
		_:
			return step


# 无控制台启动 git 时终端提示会一直等输入; 关掉它, 图形化的凭据窗口不受影响.
func SetTerminalPromptOff() -> void:
	envHad = OS.has_environment("GIT_TERMINAL_PROMPT")
	envValue = OS.get_environment("GIT_TERMINAL_PROMPT")
	envSaved = true
	OS.set_environment("GIT_TERMINAL_PROMPT", "0")


# 恢复终端提示环境变量到上传前的状态
func RestoreTerminalPrompt() -> void:
	if not envSaved:
		return
	if envHad:
		OS.set_environment("GIT_TERMINAL_PROMPT", envValue)
	else:
		OS.unset_environment("GIT_TERMINAL_PROMPT")
	envSaved = false


# 退出场景树时等待后台线程结束并恢复环境变量
func _exit_tree() -> void:
	if thread != null:
		thread.wait_to_finish()
		thread = null
	RestoreTerminalPrompt()
