# 启动屏。负责热更检查，装载底座，然后进登录页。
extends Control

# 服务端要求强制升级时返回的错误码 .
const UPGRADE_ERROR := "upgradeRequired"

# 进度条 .
@onready var progressBar: ProgressBar = %Progress
# 状态文字 .
@onready var statusLabel: Label = %Status
# 重试按钮 .
@onready var retryButton: Button = %Retry
# 版本文字 .
@onready var versionLabel: Label = %Version

# 是否正在走启动流程 , 防止重入 .
var running := false


# Godot 就绪回调：限帧，接重试，显示版本并启动流程 .
func _ready() -> void:
	# 限 60 帧 , 避免高刷屏全速渲染全屏效果 .
	Engine.max_fps = 60
	retryButton.pressed.connect(Run)
	retryButton.hide()
	# 游戏配置 .
	var _gameConfig: Dictionary = Kernel.Config.Config()
	versionLabel.text = "v%s  /  主包启动器" % str(_gameConfig.get("version", "0.0.0"))
	# 抖音 tt 节点 .
	var _tt: Node = get_node_or_null("/root/tt")
	if _tt != null and _tt.has_signal("on_hide"):
		_tt.connect("on_hide", OnHideFlush)
	Run()


# 切后台时立刻把存档改动传上去 , 桌面 mock 不触发 .
func OnHideFlush() -> void:
	await Kernel.Saves.FlushAsync()


# 启动主流程：热更 → 模块装载 → 进登录页 .
func Run() -> void:
	if running:
		return
	running = true
	retryButton.hide()
	statusLabel.remove_theme_color_override("font_color")
	progressBar.value = 0
	# 启动计时起点 .
	var _started := Time.get_ticks_msec()
	if not Kernel.HotUpdate.Progress.is_connected(OnUpdateProgress):
		Kernel.HotUpdate.Progress.connect(OnUpdateProgress)
	if not Kernel.BootProgress.is_connected(OnBootProgress):
		Kernel.BootProgress.connect(OnBootProgress)
	SetStatus("唤醒底座")
	await get_tree().process_frame
	# 编辑器里不连 CDN，只有导出包才走热更。
	var _updateResult: Dictionary = {"ok": true, "skipped": true, "reason": "localBuild"}
	if AssetGateway.RemoteContentEnabled():
		_updateResult = await Kernel.HotUpdate.CheckAndDownload()
	if not bool(_updateResult.get("ok", false)):
		if UpdateRequired():
			Fail("内容更新失败：" + str(_updateResult.get("error", "unknown")))
			return
		SetStatus("更新不可用，使用内置内容")
		await get_tree().create_timer(0.2).timeout
	# 热更装完后让可热更开关立即生效 .
	if bool(_updateResult.get("ok", false)) and not bool(_updateResult.get("skipped", false)):
		Kernel.Social.Setup(Kernel, Kernel.Config.Config())
	# 登录与拉档在登录页 , boot 只负责底座 .
	SetStatus("装载功能模块")
	progressBar.value = 15
	# 底座启动结果 .
	var _bootOk: bool = await Kernel.Boot()
	if not _bootOk:
		Fail("模块装载失败，请查看控制台")
		return
	# 最短启动展示毫秒数 .
	var _minimumMs := int((Kernel.Config.Config().get("boot", {}) as Dictionary).get("minLoadMs", 350))
	# 已耗时毫秒数 .
	var _elapsed := Time.get_ticks_msec() - _started
	if _elapsed < _minimumMs:
		await get_tree().create_timer((_minimumMs - _elapsed) / 1000.0).timeout
	progressBar.value = 100
	SetStatus("进入登录")
	await get_tree().create_timer(0.15).timeout
	await Kernel.Scene.ChangeScene(ConstDefine.SCENE_LOGIN)


# 热更进度回调 , 映射到进度条前 15% .
func OnUpdateProgress(done: int, total: int, text: String) -> void:
	# 进度比例 .
	var _ratio := 0.0 if total <= 0 else float(done) / float(total)
	progressBar.value = clampf(_ratio * 15.0, 0.0, 15.0)
	SetStatus(text)


# 底座装载进度回调 , 映射到进度条后 85% .
func OnBootProgress(step: int, total: int, text: String) -> void:
	# 分步进度比例 .
	var _ratio := 0.0 if total <= 0 else float(step) / float(total)
	progressBar.value = 15.0 + _ratio * 85.0
	SetStatus(text)


# 更新状态文字 .
func SetStatus(text: String) -> void:
	statusLabel.text = text


# 启动失败：显示原因并放出重试按钮 .
func Fail(message: String) -> void:
	running = false
	SetStatus(message)
	statusLabel.add_theme_color_override("font_color", Color("d95c52"))
	retryButton.show()


# 配置里是否要求本次必须升级 .
func UpdateRequired() -> bool:
	# 更新配置 .
	var _updateConfig: Dictionary = Kernel.Config.Config().get("update", {})
	return bool(_updateConfig.get("required", false))


# 登录失败文案：版本过旧走请更新 , 其余通用失败 .
static func LoginFailMessage(error: String) -> String:
	if error == UPGRADE_ERROR:
		return "版本过旧，请更新到最新版后重新进入"
	return "登录失败：" + error
