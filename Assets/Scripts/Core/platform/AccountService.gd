# 账号服务 , 把平台登录结果换成服务端账号身份 .
extends Node

# 平台登录缺省 code .
const MOCK_CODE := "devOpenid"
# 登录最多尝试次数 .
const MAX_LOGIN_ATTEMPTS := 2
# 缺省客户端版本 .
const DEFAULT_CLIENT_VERSION := "0.1.0"
# 离线测试 uid .
const OFFLINE_UID := 1
# 离线测试 token .
const OFFLINE_TOKEN := "offlineTest"

# 底座引用 .
var kernel: Node = null
# 客户端版本 .
var clientVersion := DEFAULT_CLIENT_VERSION
# 当前账号 uid .
var uid := 0
# 当前账号 token .
var token := ""
# 是否正在登录 .
var loginRunning := false
# 是否离线测试 .
var offlineTest := false


# 设置底座和客户端版本。
func Setup(kernelRef: Node, gameConfig: Dictionary) -> void:
	kernel = kernelRef
	clientVersion = str(gameConfig.get("version", DEFAULT_CLIENT_VERSION))
	# 调试配置 .
	var _debugConfig: Variant = gameConfig.get("debug", {})
	offlineTest = _debugConfig is Dictionary and bool((_debugConfig as Dictionary).get("offlineTest", false))


# 完整登录：平台凭据换服务端 uid 与 token .
func Login() -> Dictionary:
	if offlineTest:
		return OfflineShell()
	if loginRunning:
		return {"ok": false, "error": "loginInFlight"}
	# 平台桥 .
	var _platform: Variant = RequirePlatform()
	if _platform == null:
		return Fail("platformUnavailable")
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null:
		return Fail("offline")
	loginRunning = true
	# 登录错误码 .
	var _error := "loginFailed"
	# 按次数重试登录 .
	for _attempt in range(MAX_LOGIN_ATTEMPTS):
		# 平台登录结果 .
		var _platformResult: Dictionary = await _platform.call("Login")
		if not bool(_platformResult.get("ok", false)):
			loginRunning = false
			return Fail(str(_platformResult.get("error", "platformLoginFailed")))
		# 平台授权码 .
		var _code := MOCK_CODE if bool(_platformResult.get("mock", false)) else str(_platformResult.get("code", ""))
		# 匿名登录码 .
		var _anonymousCode := str(_platformResult.get("anonymousCode", ""))
		if _code.is_empty():
			loginRunning = false
			return Fail("emptyLoginCode")
		if _attempt > 0 and _net.has_method("ClearAuth"):
			_net.call("ClearAuth")
		# 平台名 .
		var _platformName := "douyin"
		if _platform.has_method("PlatformName"):
			_platformName = str(_platform.call("PlatformName"))
		# 登录响应 .
		var _response: Dictionary = await _net.call("Login", _code, _anonymousCode, clientVersion, _platformName)
		# 登录成功后保存账号编号和令牌 .
		if bool(_response.get("ok", false)):
			loginRunning = false
			uid = int(_response.get("uid", 0))
			token = str(_response.get("token", ""))
			# 返回登录结果 , 包含版本号，实名状态和身份信息 .
			return {
				"ok": true,
				"uid": uid,
				"token": token,
				# 补齐云端存档版本，实名状态和身份信息 .
				"saveRev": int(_response.get("saveRev", 0)),
				"hasSave": bool(_response.get("hasSave", false)),
				"realnameVerified": bool(_response.get("realnameVerified", false)),
				"ageBand": str(_response.get("ageBand", "")),
				"identities": _response.get("identities", []),
			}
		# 保存错误码 , 判断是否需要重试 .
		_error = str(_response.get("error", "loginFailed"))
		# code 一次性 , 失效时重新拿一次再试 .
		if _error == "invalidCode" or _error == "invalidToken":
			continue
		loginRunning = false
		return Fail(_error)
	loginRunning = false
	return Fail(_error)


# 账号密码注册 , 注册即登录 .
func RegisterAccount(username: String, password: String) -> Dictionary:
	return await CredentialSession("Register", [username, password, clientVersion])


# 账号密码登录 .
func LoginWithPassword(username: String, password: String) -> Dictionary:
	return await CredentialSession("LoginPassword", [username, password, clientVersion])


# 手机验证码登录 , 首次自动建号 .
func LoginWithPhone(phone: String, code: String) -> Dictionary:
	return await CredentialSession("LoginPhone", [phone, code, clientVersion])


# 发送手机验证码 .
func SendSmsCode(phone: String) -> Dictionary:
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null:
		return Fail("offline")
	# 发送验证码响应 .
	var _response: Dictionary = await _net.call("SmsSend", phone)
	if bool(_response.get("ok", false)):
		return {"ok": true, "devCode": str(_response.get("devCode", ""))}
	return Fail(str(_response.get("error", "smsFailed")))


# 绑定手机号 , 需已登录 .
func BindPhone(phone: String, code: String) -> Dictionary:
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null or not IsLoggedIn():
		return Fail("notAuthed")
	# 绑定手机响应 .
	var _response: Dictionary = await _net.call("BindPhone", phone, code)
	if bool(_response.get("ok", false)):
		return {"ok": true, "identities": _response.get("identities", [])}
	return Fail(str(_response.get("error", "bindFailed")))


# 提交实名 , 需已登录 .
func SubmitRealname(realName: String, idNumber: String) -> Dictionary:
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null or not IsLoggedIn():
		return Fail("notAuthed")
	# 实名提交响应 .
	var _response: Dictionary = await _net.call("RealnameSubmit", realName, idNumber)
	if bool(_response.get("ok", false)):
		return {"ok": true, "ageBand": str(_response.get("ageBand", ""))}
	return Fail(str(_response.get("error", "realnameFailed")))


# 取当前账号概况 , 需已登录 .
func FetchMe() -> Dictionary:
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null or not IsLoggedIn():
		return Fail("notAuthed")
	# 当前账号响应 .
	var _response: Dictionary = await _net.call("Me")
	if bool(_response.get("ok", false)):
		return _response
	return Fail(str(_response.get("error", "meFailed")))


# 会话型登录公共段：锁并发，调网络，落身份 .
func CredentialSession(op: String, args: Array) -> Dictionary:
	if loginRunning:
		return Fail("loginInFlight")
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net == null:
		return Fail("offline")
	loginRunning = true
	if _net.has_method("ClearAuth"):
		_net.call("ClearAuth")
	# 透传请求响应 .
	var _response: Dictionary = await _net.callv(op, args)
	loginRunning = false
	if bool(_response.get("ok", false)):
		uid = int(_response.get("uid", 0))
		token = str(_response.get("token", ""))
		return _response
	return Fail(str(_response.get("error", "authFailed")))


# 登出 , 清本地身份并通知网络层 .
func Clear() -> void:
	uid = 0
	token = ""
	# 网络服务 .
	var _net: Variant = RequireNet()
	if _net != null and _net.has_method("ClearAuth"):
		_net.call("ClearAuth")


# 是否已登录 .
func IsLoggedIn() -> bool:
	return uid != 0 and not token.is_empty()


# 当前账号 uid , 0 表示未登录 .
func AuthUid() -> int:
	return uid


# 当前是否模拟平台 .
func IsMock() -> bool:
	# 平台桥 .
	var _platform: Variant = RequirePlatform()
	if _platform == null:
		return true
	if _platform.has_method("IsMock"):
		return bool(_platform.call("IsMock"))
	if _platform.has_method("IsDouyin"):
		return not bool(_platform.call("IsDouyin"))
	return true


# 当前账号 uid .
func Uid() -> int:
	return uid


# 当前账号 token .
func Token() -> String:
	return token


# 离线测试身份壳 .
func OfflineShell() -> Dictionary:
	print("[OFFLINE] login shell")
	uid = OFFLINE_UID
	token = OFFLINE_TOKEN
	return {
		# 返回离线登录结果 .
		"ok": true,
		"uid": uid,
		"token": token,
		"saveRev": 0,
		"hasSave": false,
		# 离线模式跳过实名和存档检查 .
		"realnameVerified": true,
		"ageBand": "adult",
		"identities": [],
		"offline": true,
	}


# 统一失败壳 .
func Fail(error: String) -> Dictionary:
	return {"ok": false, "error": error}


# 取平台桥 , 调用那一刻才读 .
func RequirePlatform() -> Variant:
	if kernel == null:
		return null
	# 平台节点 .
	var _platform: Variant = kernel.get("Platform")
	if _platform == null or not (_platform is Object):
		return null
	if not (_platform as Object).has_method("Login"):
		return null
	return _platform


# 取网络服务 .
func RequireNet() -> Variant:
	if kernel == null:
		return null
	# 服务注册表 .
	var _services: Variant = kernel.get("Services")
	if _services == null or not (_services is Object):
		return null
	if not (_services as Object).has_method("Has") or not (_services as Object).has_method("Require"):
		return null
	if not bool((_services as Object).call("Has", ConstDefine.SERVICE_NET)):
		return null
	return (_services as Object).call("Require", ConstDefine.SERVICE_NET)
