extends Node

## 登录页平台一键入口探针：验证 PLATFORM_ENTRIES / PlatformEntryFor 纯函数与真实场景页签切换 .
## 覆盖抖音 / 微信 / TapTap / TikTok / 桌面及未知平台，不触发真实登录请求 .

const LOGIN_SCENE := preload("res://Assets/Scene/Login/login.tscn")
const LOGIN_SCRIPT := preload("res://Assets/Scripts/Boot/Login.gd")

# 通过项数 .
var passCount := 0
# 失败项数 .
var failCount := 0


# Godot 就绪回调：延迟一帧跑探针，避免与场景初始化抢顺序 .
func _ready() -> void:
	call_deferred("Run")


# 探针主流程 .
func Run() -> void:
	TestPureEntryTable()
	# 实例化真实登录场景并进树触发 _ready() .
	var _login: Variant = LOGIN_SCENE.instantiate()
	add_child(_login)
	Check(_login != null, "真实 login.tscn 实例化成功")
	Check(_login.has_method("OnDouyinPressed") and _login.has_method("OnPlatformLoginPressed"), "保留 OnDouyinPressed 与 OnPlatformLoginPressed 方法")

	TestDouyinPlatform(_login)
	TestWechatPlatform(_login)
	TestTaptapPlatform(_login)
	TestTiktokPlatform(_login)
	TestDesktopAndUnknownPlatform(_login)
	TestLegacyAliasAcrossPlatforms(_login)
	TestOverrideArgument(_login)

	# 恢复桌面后端并释放登录节点 .
	Kernel.Platform.Setup({"platform": {"backend": "desktop"}})
	_login.queue_free()
	await get_tree().process_frame
	print("[LOGIN_PLATFORM_ENTRY] RESULT pass=%d fail=%d" % [passCount, failCount])
	get_tree().quit(0 if failCount == 0 else 1)


# 纯静态查表函数验证 .
func TestPureEntryTable() -> void:
	var _cases := [
		{"key": "douyin", "tab": "抖音一键", "btn": "抖音一键登录", "hint": "使用抖音账号授权，首次进入自动创建游戏账号", "prefer": true},
		{"key": "wechat", "tab": "微信一键", "btn": "微信一键登录", "hint": "使用微信账号授权，首次进入自动创建游戏账号", "prefer": true},
		{"key": "taptap", "tab": "TapTap 一键", "btn": "TapTap 一键登录", "hint": "使用 TapTap 账号授权，首次进入自动创建游戏账号", "prefer": false},
		{"key": "tiktok", "tab": "TikTok 一键", "btn": "TikTok 一键登录", "hint": "使用 TikTok 账号授权，首次进入自动创建游戏账号", "prefer": false},
	]
	for _case in _cases:
		var _name := str(_case["key"])
		var _entry: Dictionary = LOGIN_SCRIPT.PlatformEntryFor("  " + _name.to_upper() + " ")
		Check(not _entry.is_empty(), "PlatformEntryFor 命中并归一化大小写：" + _name)
		Check(str(_entry.get("tabText", "")) == str(_case["tab"]), _name + " tabText 正确")
		Check(str(_entry.get("buttonText", "")) == str(_case["btn"]), _name + " buttonText 正确")
		Check(str(_entry.get("hintText", "")) == str(_case["hint"]), _name + " hintText 正确")
		Check(bool(_entry.get("preferOneClick", not bool(_case["prefer"]))) == bool(_case["prefer"]), _name + " preferOneClick 正确")
	# 验证返回深拷贝，外部修改不污染常量表 .
	var _copy: Dictionary = LOGIN_SCRIPT.PlatformEntryFor("douyin")
	_copy["tabText"] = "污染测试"
	Check(str(LOGIN_SCRIPT.PlatformEntryFor("douyin").get("tabText", "")) == "抖音一键", "PlatformEntryFor 返回深拷贝不污染常量")
	for _miss in ["", "desktop", "android", "notAPlatform"]:
		Check(LOGIN_SCRIPT.PlatformEntryFor(_miss).is_empty(), "未命中平台返回空表：" + _miss)


# 抖音平台：优先切一键页，页签/按钮/提示文案正确 .
func TestDouyinPlatform(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "douyin"}})
	login.ApplyPlatformEntry()
	Check(str(Kernel.Platform.PlatformName()) == "douyin", "Kernel.Platform 切到 douyin")
	CheckPlatformEntryUi(login, "抖音一键", "抖音一键登录", "抖音", true, "douyin")
	# 先切到手机页，再用 douyin 别名切回一键页 .
	login.SwitchPage("phone")
	Check(login.pagePhone.visible and login.tabPhone.button_pressed and not login.pageDouyin.visible, "douyin 下可切到手机验证码页")
	login.SwitchPage("douyin")
	Check(login.pageDouyin.visible and login.tabDouyin.button_pressed and not login.pagePassword.visible and not login.pagePhone.visible, "SwitchPage(douyin) 别名切到一键页并同步按钮状态")


# 微信平台：优先切一键页，文案换为微信 .
func TestWechatPlatform(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "wechat"}})
	login.ApplyPlatformEntry()
	Check(str(Kernel.Platform.PlatformName()) == "wechat", "Kernel.Platform 切到 wechat")
	CheckPlatformEntryUi(login, "微信一键", "微信一键登录", "微信", true, "wechat")


# TapTap 平台：显示一键页签但默认停在账号密码页，手动可切一键页 .
func TestTaptapPlatform(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "taptap"}})
	login.ApplyPlatformEntry()
	Check(str(Kernel.Platform.PlatformName()) == "taptap", "Kernel.Platform 切到 taptap")
	CheckPlatformEntryUi(login, "TapTap 一键", "TapTap 一键登录", "TapTap", false, "taptap")
	login.SwitchPage("platform")
	Check(login.pageDouyin.visible and login.tabDouyin.button_pressed and not login.pagePassword.visible and not login.tabPassword.button_pressed, "taptap 手动 SwitchPage(platform) 切到一键页")


# TikTok 平台：显示一键页签但默认停在账号密码页 .
func TestTiktokPlatform(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "tiktok"}})
	login.ApplyPlatformEntry()
	Check(str(Kernel.Platform.PlatformName()) == "tiktok", "Kernel.Platform 切到 tiktok")
	CheckPlatformEntryUi(login, "TikTok 一键", "TikTok 一键登录", "TikTok", false, "tiktok")


# 桌面 / 安卓 / 未登记平台：隐藏一键页签并回退账号密码页 .
func TestDesktopAndUnknownPlatform(login: Variant) -> void:
	for _backend in ["desktop", "android", "notAPlatform"]:
		login.SwitchPage("platform")
		Kernel.Platform.Setup({"platform": {"backend": _backend}})
		login.ApplyPlatformEntry()
		Check(not login.tabDouyin.visible, _backend + " 一键页签隐藏")
		Check(not login.pageDouyin.visible and login.pagePassword.visible, _backend + " 页面停在账号密码页")
		Check(login.tabPassword.button_pressed and not login.tabDouyin.button_pressed and not login.tabPhone.button_pressed, _backend + " 三个页签按钮状态同步")


# 切回小游戏平台前后的 SwitchPage(douyin) 兼容别名验证 .
func TestLegacyAliasAcrossPlatforms(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "desktop"}})
	login.ApplyPlatformEntry()
	login.SwitchPage("douyin")
	Check(login.pageDouyin.visible and login.tabDouyin.button_pressed, "desktop 下旧别名 SwitchPage(douyin) 仍可切到一键页")
	Kernel.Platform.Setup({"platform": {"backend": "wechat"}})
	login.ApplyPlatformEntry()
	login.SwitchPage("password")
	Check(login.pagePassword.visible and login.tabPassword.button_pressed and not login.tabDouyin.button_pressed, "wechat 下切回 password 页并同步按钮")
	login.SwitchPage("douyin")
	Check(login.pageDouyin.visible and login.tabDouyin.button_pressed and not login.pagePassword.visible and not login.tabPassword.button_pressed, "切回小游戏平台后 SwitchPage(douyin) 别名正常")


# ApplyPlatformEntry 外部指定平台名参数优先级验证 .
func TestOverrideArgument(login: Variant) -> void:
	Kernel.Platform.Setup({"platform": {"backend": "desktop"}})
	login.ApplyPlatformEntry("wechat")
	Check(login.tabDouyin.visible and login.tabDouyin.text == "微信一键" and login.pageDouyin.visible, "override=wechat 优先于 Kernel.Platform 当前平台")
	login.ApplyPlatformEntry("douyin")
	Check(login.tabDouyin.visible and login.tabDouyin.text == "抖音一键" and login.pageDouyin.visible, "override=douyin 覆盖 wechat")
	login.ApplyPlatformEntry("android")
	Check(not login.tabDouyin.visible and login.pagePassword.visible, "override=android 覆盖为隐藏一键入口")


# 校验一键页文案与默认落点页签 .
func CheckPlatformEntryUi(login: Variant, tabText: String, btnText: String, hintKey: String, preferOneClick: bool, label: String) -> void:
	Check(login.tabDouyin.visible, label + " 一键页签可见")
	Check(login.tabDouyin.text == tabText, label + " 页签文案=" + tabText)
	Check(login.douyinButton.text == btnText, label + " 按钮文案=" + btnText)
	var _hint: Variant = login.pageDouyin.get_node_or_null("DouyinHint")
	Check(_hint is Label and (_hint as Label).text.contains(hintKey), label + " 提示文案包含「" + hintKey + "」")
	if preferOneClick:
		Check(login.pageDouyin.visible and login.tabDouyin.button_pressed and not login.pagePassword.visible and not login.tabPassword.button_pressed, label + " 默认优先切到一键页且按钮同步")
	else:
		Check(login.pagePassword.visible and login.tabPassword.button_pressed and not login.pageDouyin.visible and not login.tabDouyin.button_pressed, label + " 默认停在账号密码页且按钮同步")


# 断言计数 .
func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		failCount += 1
		print("  FAIL " + label)
