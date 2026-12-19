# 登录页 , 负责账号密码，手机验证码，抖音一键三种登录与实名闸门 .
extends Control

# 验证码重发冷却秒数 .
const SMS_COOLDOWN_SECONDS := 60
# 启动屏脚本 , 只取它的登录失败文案 .
const BOOT_SCRIPT := preload("res://Assets/Scripts/Boot/Boot.gd")

# 账号密码页签 .
@onready var tabPassword: Button = %TabPassword
# 手机验证码页签 .
@onready var tabPhone: Button = %TabPhone
# 抖音一键页签 .
@onready var tabDouyin: Button = %TabDouyin
# 账号密码页 .
@onready var pagePassword: Control = %PagePassword
# 手机验证码页 .
@onready var pagePhone: Control = %PagePhone
# 抖音一键页 .
@onready var pageDouyin: Control = %PageDouyin
# 账号输入框 .
@onready var accountEdit: LineEdit = %AccountEdit
# 密码输入框 .
@onready var passwordEdit: LineEdit = %PasswordEdit
# 登录按钮 .
@onready var loginButton: Button = %LoginBtn
# 注册按钮 .
@onready var registerButton: Button = %RegisterBtn
# 手机号输入框 .
@onready var phoneEdit: LineEdit = %PhoneEdit
# 验证码输入框 .
@onready var codeEdit: LineEdit = %CodeEdit
# 发送验证码按钮 .
@onready var sendCodeButton: Button = %SendCodeBtn
# 手机验证码登录按钮 .
@onready var phoneLoginButton: Button = %PhoneLoginBtn
# 抖音一键登录按钮 .
@onready var douyinButton: Button = %DouyinBtn
# 状态文字 .
@onready var statusLabel: Label = %LoginStatus
# 实名弹层 .
@onready var realnameOverlay: Control = %RealnameOverlay
# 实名姓名输入框 .
@onready var realnameName: LineEdit = %RealNameEdit
# 实名身份证输入框 .
@onready var realnameId: LineEdit = %RealIdEdit
# 实名提交按钮 .
@onready var realnameSubmit: Button = %RealSubmit
# 实名状态文字 .
@onready var realnameStatus: Label = %RealStatus

# 实名弹层关闭时发出的信号，由弹层内提交触发。
signal RealnameFinished(ok: bool)

# 验证码冷却剩余秒数 .
var smsCooldown := 0


# Godot 就绪回调：接按钮，切默认页并显示版本 .
func _ready() -> void:
	# 把页签，登录按钮和实名提交按钮接到对应处理方法 .
	tabPassword.pressed.connect(SwitchPage.bind("password"))
	tabPhone.pressed.connect(SwitchPage.bind("phone"))
	tabDouyin.pressed.connect(SwitchPage.bind("douyin"))
	loginButton.pressed.connect(OnLoginPasswordPressed)
	registerButton.pressed.connect(OnRegisterPressed)
	sendCodeButton.pressed.connect(OnSendCodePressed)
	phoneLoginButton.pressed.connect(OnPhoneLoginPressed)
	douyinButton.pressed.connect(OnDouyinPressed)
	realnameSubmit.pressed.connect(OnRealnameSubmitPressed)
	# 默认打开账号密码页并应用平台入口配置 .
	tabPassword.button_pressed = true
	SwitchPage("password")
	ApplyPlatformEntry()
	# 构建版本号 .
	var _buildVersion := str(Kernel.Config.Config().get("version", ""))
	if _buildVersion != "":
		# 内容版本号 .
		var _contentVersion := ""
		if AssetGateway.RemoteContentEnabled() and is_instance_valid(Kernel) and Kernel.HotUpdate != null:
			_contentVersion = str(Kernel.HotUpdate.CurrentVersion())
		if _contentVersion.is_empty():
			SetStatus("构建 " + _buildVersion + " · 内置内容")
		else:
			SetStatus("构建 " + _buildVersion + " · 内容 " + _contentVersion)


# 按平台决定是否显示抖音一键入口 .
func ApplyPlatformEntry() -> void:
	# 平台名 .
	var _platformName := "desktop"
	if is_instance_valid(Kernel) and Kernel.Platform != null and Kernel.Platform.has_method("PlatformName"):
		_platformName = str(Kernel.Platform.PlatformName())
	# 是否显示抖音登录按钮 .
	var _showDouyin := _platformName == "douyin"
	tabDouyin.visible = _showDouyin
	if not _showDouyin and pageDouyin.visible:
		tabPassword.button_pressed = true
		SwitchPage("password")


# Godot 每帧回调：推进验证码冷却显示 .
func _process(delta: float) -> void:
	if smsCooldown <= 0:
		return
	smsCooldown = maxi(0, smsCooldown - int(ceil(delta)))
	if smsCooldown <= 0:
		sendCodeButton.disabled = false
		sendCodeButton.text = "获取验证码"
	else:
		sendCodeButton.text = "重发(%ds)" % smsCooldown


# 切换登录方式页 .
func SwitchPage(page: String) -> void:
	pagePassword.visible = page == "password"
	pagePhone.visible = page == "phone"
	pageDouyin.visible = page == "douyin"


# 账号密码登录 .
func OnLoginPasswordPressed() -> void:
	# 输入的账号 .
	var _username := accountEdit.text.strip_edges()
	# 输入的密码 .
	var _password := passwordEdit.text
	if _username.is_empty() or _password.length() < 6:
		SetStatus("请输入账号和至少 6 位密码")
		return
	SetBusy(true)
	# 密码登录结果 .
	var _result: Dictionary = await Kernel.Account.LoginWithPassword(_username, _password)
	await AfterAuth(_result)


# 账号密码注册 .
func OnRegisterPressed() -> void:
	# 输入的账号 .
	var _username := accountEdit.text.strip_edges()
	# 输入的密码 .
	var _password := passwordEdit.text
	if _username.length() < 2 or _password.length() < 6:
		SetStatus("账号至少 2 位，密码至少 6 位")
		return
	SetBusy(true)
	# 注册结果 .
	var _result: Dictionary = await Kernel.Account.RegisterAccount(_username, _password)
	await AfterAuth(_result)


# 发送手机验证码 .
func OnSendCodePressed() -> void:
	# 输入的手机号 .
	var _phone := phoneEdit.text.strip_edges()
	if _phone.length() != 11 or not _phone.begins_with("1"):
		SetStatus("请输入 11 位手机号")
		return
	sendCodeButton.disabled = true
	SetStatus("验证码发送中…")
	# 发送验证码结果 .
	var _result: Dictionary = await Kernel.Account.SendSmsCode(_phone)
	if not bool(_result.get("ok", false)):
		SetStatus(AuthErrorText(str(_result.get("error", "smsFailed"))))
		smsCooldown = 0
		sendCodeButton.disabled = false
		sendCodeButton.text = "获取验证码"
		return
	smsCooldown = SMS_COOLDOWN_SECONDS
	# 开发环境验证码 .
	var _devCode := str(_result.get("devCode", ""))
	if _devCode.is_empty():
		SetStatus("验证码已发送，请查收短信")
	else:
		SetStatus("验证码已发送（开发环境回显）：%s" % _devCode)


# 手机验证码登录 .
func OnPhoneLoginPressed() -> void:
	# 输入的手机号 .
	var _phone := phoneEdit.text.strip_edges()
	# 输入的验证码 .
	var _code := codeEdit.text.strip_edges()
	if _phone.length() != 11 or _code.is_empty():
		SetStatus("请输入手机号和验证码")
		return
	SetBusy(true)
	# 验证码登录结果 .
	var _result: Dictionary = await Kernel.Account.LoginWithPhone(_phone, _code)
	await AfterAuth(_result)


# 抖音一键登录 .
func OnDouyinPressed() -> void:
	SetBusy(true)
	# 平台登录结果 .
	var _result: Dictionary = await Kernel.Account.Login()
	await AfterAuth(_result)


# 登录成功后：过实名闸门，拉云端档并按存档情况分流 .
func AfterAuth(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		SetBusy(false)
		SetStatus(AuthErrorText(str(result.get("error", "authFailed"))))
		return
	# 离线模式下跳过实名和云存档检查 .
	if bool(result.get("offline", false)):
		SetStatus("离线测试模式：跳过服务器")
	else:
		SetStatus("登录成功，检查实名状态…")
	if not bool(result.get("realnameVerified", false)):
		# 实名认证是否通过 .
		var _verified: bool = await AwaitRealname()
		if not _verified:
			SetBusy(false)
			SetStatus("未完成实名认证，暂时无法进入游戏")
			return
	SetStatus("拉取云端存档…")
	# 拉档结果 .
	var _saveResult: Dictionary = await Kernel.Saves.LoadRemote()
	if not bool(_saveResult.get("ok", false)):
		SetBusy(false)
		SetStatus("存档拉取失败：" + str(_saveResult.get("error", "unknown")))
		return
	SetStatus("进入游戏…")
	var exitResumeStore = load("res://Assets/Scripts/Adventure/ExitResumeStore.gd")
	var exitRecord: Dictionary = exitResumeStore.prepare(Kernel.Account.AuthUid())
	if not exitRecord.is_empty():
		var savedMap: Dictionary = exitRecord.get("map", {})
		var scenePath := "user://scenes/scene_%d.json" % int(savedMap.get("width", 0))
		if FileAccess.file_exists(scenePath):
			AdventureMgr.Instance.SetPendingMapPath(scenePath)
		AdventureMgr.Instance.requestResume(true)
		var resumed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_WORLD)
		if resumed:
			return
		AdventureMgr.Instance.takeResumeRequest()
		AdventureMgr.Instance.takeExitResumeRequest()
		AdventureMgr.Instance.TakePendingMapPath()
	# 没有有效退出记录时进入角色主页。
	var _changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_CHARACTER_SELECT)
	if not _changed:
		SetBusy(false)


# 打开实名弹层，等它关闭。
func AwaitRealname() -> bool:
	realnameName.text = ""
	realnameId.text = ""
	realnameStatus.text = ""
	realnameOverlay.visible = true
	# 实名认证结果 .
	var _ok: bool = await RealnameFinished
	realnameOverlay.visible = false
	return _ok


# 提交实名信息 .
func OnRealnameSubmitPressed() -> void:
	# 输入的实名 .
	var _realName := realnameName.text.strip_edges()
	# 输入的证件号 .
	var _idNumber := realnameId.text.strip_edges()
	if _realName.is_empty() or _idNumber.is_empty():
		realnameStatus.text = "请填写姓名与身份证号"
		return
	realnameSubmit.disabled = true
	realnameStatus.text = "核验中…"
	# 实名提交结果 .
	var _result: Dictionary = await Kernel.Account.SubmitRealname(_realName, _idNumber)
	realnameSubmit.disabled = false
	if not bool(_result.get("ok", false)):
		realnameStatus.text = AuthErrorText(str(_result.get("error", "realnameFailed")))
		return
	RealnameFinished.emit(true)


# 登录请求期间禁用按钮 .
func SetBusy(busy: bool) -> void:
	loginButton.disabled = busy
	registerButton.disabled = busy
	phoneLoginButton.disabled = busy
	douyinButton.disabled = busy
	if busy:
		SetStatus("处理中…")
	elif smsCooldown <= 0:
		sendCodeButton.disabled = false


# 更新状态文字 .
func SetStatus(text: String) -> void:
	statusLabel.text = text


# 把服务端错误码翻译成玩家可读文案 .
func AuthErrorText(error: String) -> String:
	match error:
		"badCredentials":
			return "账号或密码错误"
		# 账号名或密码错误提示 .
		"usernameTaken":
			return "账号已被占用，换一个或直接登录"
		"badUsername":
			return "账号需 2~24 位（中文/英文/数字/下划线）"
		"badPassword":
			return "密码至少 6 位"
		# 手机号和验证码错误提示 .
		"badPhone":
			return "手机号格式不对"
		"badCode":
			return "验证码错误或已过期"
		"smsRateLimited":
			return "验证码发送太频繁，稍后再试"
		"smsProviderMissing":
			return "短信通道未配置"
		# 实名信息错误提示 .
		"badName":
			return "姓名格式不对"
		"badIdNumber":
			return "身份证号格式不对"
		# 其他错误交给启动屏统一翻译 .
		_:
			return BOOT_SCRIPT.LoginFailMessage(error)
