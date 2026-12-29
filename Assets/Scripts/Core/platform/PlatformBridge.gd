# 平台桥。按配置选一个平台后端，业务层只跟它打交道。
class_name PlatformBridge
extends RefCounted

# 平台登录结束信号。
signal LoginFinished(result: Dictionary)

# 平台后端注册表 .
const REGISTRY := preload("res://Assets/Scripts/Core/platform/PlatformBackendRegistry.gd")
# 缺省平台名 .
const DEFAULT_BACKEND := "desktop"

# 平台段配置 .
var config: Dictionary = {}
# 游戏配置快照 .
var gameConfig: Dictionary = {}
# 当前后端 .
var backend: Variant = null
# 当前平台名 .
var backendName := DEFAULT_BACKEND
# 是否允许 mock 登录 .
var mockLogin := true
# 是否强制 mock 登录 , 发布必须为 false .
var forceMockLogin := false


# 判断是否该用触屏操作 , 桌面固定键鼠 .
static func UsesTouchControls() -> bool:
	if OS.has_feature("pc"):
		return false
	if OS.has_feature("mobile") or OS.has_feature("webAndroid") or OS.has_feature("webIos"):
		return true
	return DisplayServer.is_touchscreen_available()


# 设置平台桥和后端。
func Setup(configRef: Dictionary) -> void:
	# 读取平台配置和登录开关 .
	gameConfig = configRef
	config = configRef.get("platform", {}) as Dictionary
	mockLogin = bool(config.get("mockLogin", true))
	forceMockLogin = bool(config.get("forceMockLogin", false))
	backendName = str(config.get("backend", DEFAULT_BACKEND)).strip_edges()
	if backendName.is_empty():
		backendName = DEFAULT_BACKEND
	# 按平台名创建平台后端并初始化 .
	backend = REGISTRY.Create(backendName)
	if backend != null and backend.has_method("Setup"):
		backend.Setup(config)


# 当前平台名 .
func PlatformName() -> String:
	return backendName


# 后端是否真的能调原生接口 .
func IsNative() -> bool:
	if backend == null:
		return false
	return bool(backend.call("IsNative"))


# 是否抖音平台 .
func IsDouyin() -> bool:
	return backendName == "douyin" and IsNative()


# 是否模拟环境 .
func IsMock() -> bool:
	return not IsNative()


# 平台登录 .
func Login() -> Dictionary:
	if backend == null:
		# 平台后端缺失结果 .
		var _missing := {"ok": false, "error": "platformBackendUnavailable"}
		LoginFinished.emit(_missing)
		return _missing
	if not forceMockLogin and IsNative():
		# 平台登录结果 .
		var _result: Variant = await backend.call("Login")
		if _result is Dictionary:
			LoginFinished.emit(_result)
			return _result
	if mockLogin or forceMockLogin:
		# 桌面模拟登录结果 .
		var _mock := {"ok": true, "mock": true, "openid": "devOpenid", "nickname": "寻渊者"}
		LoginFinished.emit(_mock)
		return _mock
	# 后端不可用结果 .
	var _failed := {"ok": false, "error": "platformBackendUnavailable"}
	LoginFinished.emit(_failed)
	return _failed


# 旧广告接口 , 保留只返回提示 .
func ShowRewardAd(_adUnitId: String = "") -> Dictionary:
	return {"ok": false, "error": "useAdService"}


# 短震动 .
func VibrateShort() -> void:
	if backend != null and IsNative():
		backend.call("VibrateShort")


# 显示或隐藏侧边栏 .
func SetSidebarHidden(hidden: bool) -> void:
	if backend != null and IsNative():
		backend.call("SetSidebarHidden", hidden)


# 取 CDN 根地址 .
func GetCdnBaseUrl() -> String:
	# CDN 基础地址 .
	var _url := str(config.get("cdnBaseUrl", ""))
	if _url.is_empty():
		_url = str(gameConfig.get("cdnBaseUrl", ""))
	return _url


# 取平台段配置 .
func GetConfig() -> Dictionary:
	return config


# 取当前后端 .
func GetBackend() -> Variant:
	return backend


# 取当前区域标识 , 归一小写且空值回退 cn .
func Region() -> String:
	# 归一化区域名 .
	var _region := str(gameConfig.get("region", "cn")).strip_edges().to_lower()
	return _region if not _region.is_empty() else "cn"


# 是否要求实名认证 , 缺省按区域判断（国内 true / 海外 false） .
func RequireRealname() -> bool:
	# 合规配置段 .
	var _compliance: Dictionary = {}
	if gameConfig.get("compliance") is Dictionary:
		_compliance = gameConfig["compliance"]
	return bool(_compliance.get("requireRealname", Region() == "cn"))


# 是否要求内容审核 , 缺省按区域判断（国内 true / 海外 false） .
func RequireContentAudit() -> bool:
	# 合规配置段 .
	var _compliance: Dictionary = {}
	if gameConfig.get("compliance") is Dictionary:
		_compliance = gameConfig["compliance"]
	return bool(_compliance.get("requireContentAudit", Region() == "cn"))
