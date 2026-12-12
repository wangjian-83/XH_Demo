extends Node

## 交互 UI 回归实测（只测 UI，不测采集/对话逻辑）：
##  1) 对话视图：真实 UI 模块注册 + open_popup 打开 + 说话人/正文/选项渲染 + 选项/继续信号 + 立绘左右 + 关闭；
##  2) 采集读条 loadingUI：开始/进度/完成/结果(成败)/打断/取消按钮 + 非阻塞 + 点对点不拼容器。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TestInteractionUi.tscn

const UIMODULE := preload("res://Assets/Scripts/UI/Module.gd")
const DIALOGUE_SCENE := preload("res://Assets/Resources/UI/Views/DialogueView.tscn")
const GATHER_SCENE := preload("res://Assets/Resources/UI/World/GatherLoading.tscn")

var passCount := 0
var fail := 0
var optIndex := -1
var optPayload: Dictionary = {}
var continued := 0
var completed := 0
var cancelled := 0


## 最小内核替身：只供 UI 模块 setup/activate 所需的四个服务，不 boot 整个游戏。
class StubKernel extends Node:
	var Services := ServiceRegistry.new()
	var Events := EventBus.new()
	var Assets := AssetGateway.new()
	var Saves := SaveStore.new()


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func OnOption(index: int, option: Dictionary) -> void:
	optIndex = index
	optPayload = option


func OnContinued() -> void:
	continued += 1


func OnCompleted() -> void:
	completed += 1


func OnCancelled() -> void:
	cancelled += 1


func Run() -> void:
	print("---- 对话视图：真实 UI 模块注册 + 打开 + 渲染 + 信号 ----")
	var _kernel := StubKernel.new()
	add_child(_kernel)
	var _uiModule := UIMODULE.new()
	_kernel.add_child(_uiModule)
	_uiModule.Configure(_kernel, {"id": &"ui"})
	Check(_uiModule.Setup(), "UI 模块 setup 成功")
	Check(_uiModule.Activate(), "UI 模块 activate 成功")
	var _ui: UIService = _uiModule.Ui
	Check(_ui.HasView(&"dialogue"), "UI 模块注册了 dialogue 视图")

	var _options: Array = [
		{"text": "再聊聊", "NextNodeId": "n2", "TriggerEventId": null},
		{"text": "领取物资", "NextNodeId": null, "TriggerEventId": "t1"},
	]
	var _view := _ui.OpenPopup(&"dialogue", {
		"speaker": "村长",
		"text": "欢迎来到循环村。",
		"options": _options,
		"portraitSide": "left",
	})
	Check(_view != null and _view is UIView, "open_popup 返回 UIView（根节点挂 UIView 脚本）")
	Check(_ui.IsViewOpen(&"dialogue"), "对话视图压栈可见")
	await get_tree().process_frame
	Check((_view.get_node("%SpeakerName") as Label).text == "村长", "说话人渲染")
	Check((_view.get_node("%DialogueText") as RichTextLabel).text == "欢迎来到循环村。", "正文渲染")
	var _optBox := _view.get_node("%Options") as VBoxContainer
	Check(_optBox.get_child_count() == 2, "渲染 2 个选项（实际 %d）" % _optBox.get_child_count())
	Check((_optBox.get_child(1) as Button).text == "领取物资", "选项文字正确")
	Check((_view as Control).mouse_filter == Control.MOUSE_FILTER_STOP, "对话根节点收输入（挡世界）")
	Check((_view.get_node("%PortraitLeft") as Control).visible and not (_view.get_node("%PortraitRight") as Control).visible, "默认立绘在左")
	_view.OptionSelected.connect(OnOption)
	(_optBox.get_child(1) as Button).pressed.emit()
	Check(optIndex == 1, "点选项发 option_selected 索引 1（实际 %d）" % optIndex)
	Check(str(optPayload.get("TriggerEventId", "")) == "t1", "选项字典原样透传 TriggerEventId=t1")

	# 原地换内容（对话→对话 不重开面板）+ 右立绘 + 无选项继续。
	_view.Render("村长", "村子最近不太平。", [], "right", "")
	await get_tree().process_frame
	Check((_view.get_node("%SpeakerName") as Label).text == "村长", "render 原地换正文说话人")
	Check(_optBox.get_child_count() == 0, "无选项时清空选项")
	Check((_view.get_node("%ContinueHint") as Label).visible, "无选项显示点击继续")
	Check((_view.get_node("%PortraitRight") as Control).visible and not (_view.get_node("%PortraitLeft") as Control).visible, "render 切右立绘")
	_view.Continued.connect(OnContinued)
	var _click := InputEventMouseButton.new()
	_click.button_index = MOUSE_BUTTON_LEFT
	_click.pressed = true
	_view.gui_input.emit(_click)
	Check(continued == 1, "无选项点击发 continued（实际 %d）" % continued)
	Check(_ui.CloseView(&"dialogue"), "close_view 关闭对话")
	Check(not _ui.IsViewOpen(&"dialogue"), "关闭后不再压栈")

	print("---- 采集读条 loadingUI：开始/进度/完成/结果/打断 ----")
	var _root := Control.new()
	add_child(_root)
	_root.size = Vector2(1280, 720)
	var _bar := GATHER_SCENE.instantiate()
	_root.add_child(_bar)
	await get_tree().process_frame
	Check(not _bar.visible, "读条默认隐藏")
	Check((_bar as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "读条根节点非阻塞")
	Check((_bar.get_node("%Bar") as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "条体非阻塞")
	Check((_bar.get_node("%Cancel") as Button).mouse_filter == Control.MOUSE_FILTER_STOP, "取消按钮收点击")
	var _hasContainer := false
	for _child in (_bar.get_node("%Bar") as Control).get_children():
		if _child is Container:
			_hasContainer = true
	Check(not _hasContainer, "条体内部点对点不拼容器")
	_bar.Completed.connect(OnCompleted)
	_bar.Cancelled.connect(OnCancelled)

	_bar.Begin(0.15, "采集中")
	Check(_bar.visible and _bar.IsRunning(), "begin 后显示且在读条")
	Check((_bar.get_node("%Title") as Label).text == "采集中", "读条标题")
	Check(is_equal_approx((_bar.get_node("%Progress") as ProgressBar).value, 0.0), "起始进度 0")
	for _i in range(30):
		await get_tree().process_frame
		if not _bar.IsRunning():
			break
	Check(completed == 1, "读条填满发 completed（实际 %d）" % completed)
	Check(is_equal_approx((_bar.get_node("%Progress") as ProgressBar).value, 100.0), "完成进度 100")
	Check((_bar.get_node("%Percent") as Label).text == "100%", "完成百分比 100%")
	Check(not _bar.IsRunning(), "完成后停止计时")

	_bar.ShowResult(true, "获得 木材×2")
	Check((_bar.get_node("%Result") as Label).visible, "结果行显示")
	Check((_bar.get_node("%Result") as Label).text == "获得 木材×2", "成功结果文案")
	Check((_bar.get_node("%Result") as Label).get_theme_color("font_color") == ConstDefine.COLOR_GREEN, "成功结果绿色")
	Check(not (_bar.get_node("%Progress") as ProgressBar).visible, "结果态隐藏进度条")
	_bar.HideResult()
	Check(not _bar.visible, "hide_result 收起")

	_bar.ShowResult(false, "采集失败")
	Check((_bar.get_node("%Result") as Label).get_theme_color("font_color") == ConstDefine.COLOR_RED, "失败结果红色")
	_bar.HideResult()

	_bar.Begin(1.0, "挖掘中")
	_bar.Cancel()
	Check(cancelled == 1, "cancel 发 cancelled（实际 %d）" % cancelled)
	Check(not _bar.visible and not _bar.IsRunning(), "cancel 后隐藏停表")
	_bar.Begin(1.0, "挖掘中")
	(_bar.get_node("%Cancel") as Button).pressed.emit()
	Check(cancelled == 2, "点取消按钮同样打断（实际 %d）" % cancelled)
	Check(not _bar.visible, "按钮取消后隐藏")

	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)