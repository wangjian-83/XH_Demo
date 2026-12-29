extends Node

## 账号和存档的网络服务，服务 id 是 "net"。
## Kernel 启动时创建它，加入场景树，调用 Setup 并注册到服务表。
## 对外方法：Login，GetSave，PutSave，ClearAuth，IsAuthed，AuthUid。
## 网络状态真变了才通过 Kernel 的事件总线发事件，不轮询。
## 存档数据由调用方传进来，这里不直接改游戏存档。
## Setup 的第三个参数可以传自己的请求对象，不需要真服务器。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")
# 请求传输脚本，默认用它创建请求对象。
const TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/Transport.gd")

# 宿主节点引用，用来发事件。
var kernel: Node = null
# 请求对象，负责发 HTTP 请求和重试。
var transport: Variant = null
# 网络配置副本，来自 game.json 的 network 节点。
var networkConfig: Dictionary = {}
# 当前登录账号的 uid，没登录是 0。
var uid := 0
# 当前登录 token，没登录是空字符串。
var token := ""
# 当前网络状态。
var state := NET_MODEL.STATE_OFFLINE
# 当前分区标识，默认 main。
var zoneId := "main"


## 只保存引用和创建请求对象，不发请求。
## 第三个参数是自定义请求对象，正常启动只传前两个参数就行。
func Setup(kernelRef: Node, gameConfig: Dictionary, transportOverride: Variant = null) -> void:
	kernel = kernelRef
	# 整理后的网络配置。
	var _network: Dictionary = {}
	# 从总配置里取出的 network 节点原始值。
	var _rawNetwork: Variant = gameConfig.get("network", null)
	# 只有确实是字典才用。
	if _rawNetwork is Dictionary:
		_network = _rawNetwork
	networkConfig = _network.duplicate(true)
	SetZoneId(str(_network.get("zoneId", "main")))
	# 有传入自定义请求对象就用它。
	if transportOverride != null:
		transport = transportOverride
	else:
		transport = TRANSPORT_SCRIPT.new(self)
	# 请求对象支持 Configure 就把网络配置写进去。
	if transport != null and transport.has_method("Configure"):
		transport.Configure(networkConfig)
	if token != "" and transport != null and transport.has_method("SetToken"):
		transport.SetToken(token)


# 返回当前网络状态。
func State() -> String:
	return state


## 分区设置。只影响请求参数，不写进存档 JSON；切区前要重新拉存档。
func SetZoneId(value: String) -> void:
	# 去掉首尾空白后的分区标识。
	var _text := value.strip_edges()
	zoneId = _text if not _text.is_empty() else "main"


# 返回当前分区标识。
func ZoneId() -> String:
	return zoneId


## 用平台授权码登录，成功后保存 uid 和 token，状态切成已登录。
## 返回 {ok, uid, token, saveRev, hasSave}，失败返回 {ok=false, error, code}。
func Login(code: String, anonymousCode: String, clientVersion: String, platform: String = "douyin") -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN, {
		"platform": platform,
		"code": code,
		"anonymousCode": anonymousCode,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "login")


## 账号注册入口，返回结构和 /login 一样，成功即进入已登录状态。
func Register(username: String, password: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_REGISTER, {
		"username": username,
		"password": password,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "register")


# 账号密码登录，成功后保存身份并进入已登录状态。
func LoginPassword(username: String, password: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN_PASSWORD, {
		"username": username,
		"password": password,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "loginPassword")


# 手机验证码登录，成功后保存身份并进入已登录状态。
func LoginPhone(phone: String, code: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN_PHONE, {
		"phone": phone,
		"code": code,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "loginPhone")


## 发手机验证码（不用登录），返回 {ok} 或 {ok, devCode}（开发环境会回显）。
func SmsSend(phone: String) -> Dictionary:
	# 请求的原始响应。
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_SMS_SEND, {"phone": phone})
	if bool(_res.get("ok", false)):
		# 响应 data 里的业务结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			NoteResult(_res)
			return {"ok": true, "devCode": str(_shell.get("devCode", ""))}
	return Failure("smsSend", _res)


## 查当前账号概况（要登录），含 identities，实名信息和存档概况。
func Me() -> Dictionary:
	# 请求的原始响应。
	var _res: Dictionary = await Request(HTTPClient.METHOD_GET, NET_MODEL.PATH_ME)
	if bool(_res.get("ok", false)):
		# 响应 data 里的账号概况。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("me", _res)


## 绑定手机号（要登录），验证码通过后挂到当前 uid。
func BindPhone(phone: String, code: String) -> Dictionary:
	# 请求的原始响应。
	var _res: Dictionary = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_BIND_PHONE, {"phone": phone, "code": code})
	if bool(_res.get("ok", false)):
		# 响应 data 里的绑定结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("bindPhone", _res)


## 提交实名认证（要登录），传姓名和证件号，服务器只返回年龄段结果。
func RealnameSubmit(realName: String, idNumber: String) -> Dictionary:
	# 请求的原始响应。
	var _res: Dictionary = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_REALNAME, {
		"name": realName, "idNumber": idNumber,
	})
	if bool(_res.get("ok", false)):
		# 响应 data 里的实名结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("realname", _res)


## 登录类请求的公共处理（/login，注册，账号密码登录，手机验证码登录），成功后写入登录状态并返回结果。
func SessionShell(path: String, body: Dictionary, op: String) -> Dictionary:
	# 请求的原始响应。
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, path, body)
	if bool(_res.get("ok", false)):
		# 响应 data 里的登录结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			uid = int(_shell.get("uid", 0))
			token = str(_shell.get("token", ""))
			# 服务器返回的分区标识，去掉首尾空白。
			var _returnedZone := str(_shell.get("zoneId", "")).strip_edges()
			if not _returnedZone.is_empty():
				zoneId = _returnedZone
			# 把新 token 写进请求对象，状态切成已登录。
			transport.SetToken(token)
			SetState(NET_MODEL.STATE_AUTHED)
			# 组装返回的登录结果。
			return {
				"ok": true,
				"uid": uid,
				"zoneId": zoneId,
				"token": token,
				"saveRev": int(_shell.get("saveRev", 0)),
				"hasSave": bool(_shell.get("hasSave", false)),
				# 实名信息和账号绑定情况。
				"realnameVerified": bool(_shell.get("realnameVerified", false)),
				"requireRealname": bool(_shell.get("requireRealname", true)) if _shell.has("requireRealname") else true,
				"hasRequireRealname": _shell.has("requireRealname"),
				"ageBand": str(_shell.get("ageBand", "")),
				"identities": _shell.get("identities", []),
			}
	return Failure(op, _res)


## 拉存档。成功返回 {ok, saveRev, data}，没存档返回 {ok=false, error="noSave"}。
func GetSave() -> Dictionary:
	if not IsAuthed():
		return NotAuthed("getSave")
	# 带上分区参数的存档路径。
	var _path := NET_MODEL.PATH_SAVE + "?zoneId=" + zoneId.uri_encode()
	# 请求的原始响应。
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_GET, _path)
	if bool(_res.get("ok", false)):
		# 响应 data 里的业务结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			# 业务结果里的存档数据。
			var _data: Variant = _shell.get("data", {})
			if not (_data is Dictionary):
				return {"ok": false, "error": "badPayload", "code": int(_res.get("code", 0))}
			NoteResult(_res)
			return {
				"ok": true,
				"saveRev": int(_shell.get("saveRev", 0)),
				"lastRequestId": str(_shell.get("lastRequestId", "")),
				"data": _data,
			}
	return Failure("getSave", _res)


## 上传存档。成功返回 {ok, saveRev}，版本冲突返回 {ok=false, error="revConflict", saveRev}。requestId 非空时附带幂等请求号。
func PutSave(rev: int, data: Dictionary, requestId: String = "") -> Dictionary:
	if not IsAuthed():
		return NotAuthed("putSave")
	# 上传存档的请求体，带版本号，修订号，分区和存档数据。
	var _payload := {
		"schemaVersion": NET_MODEL.SCHEMA_VERSION,
		"saveRev": rev,
		"zoneId": zoneId,
		"data": data,
	}
	if not requestId.is_empty():
		_payload["requestId"] = requestId
	if JSON.stringify(_payload).to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		EmitError("putSave", "tooLarge", 413)
		return {"ok": false, "error": "tooLarge", "code": 413}
	# 请求的原始响应。
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_PUT, NET_MODEL.PATH_SAVE, _payload)
	if bool(_res.get("ok", false)):
		# 响应 data 里的上传结果。
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			NoteResult(_res)
			return {"ok": true, "saveRev": int(_shell.get("saveRev", rev + 1))}
	return Failure("putSave", _res)


## 续期令牌（要登录），轮换 sessionId 并更新本地 token。
func RefreshToken() -> Dictionary:
	if not IsAuthed():
		return NotAuthed("refreshToken")
	var _res: Dictionary = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_TOKEN_REFRESH, {})
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			var _newToken := str(_shell.get("token", ""))
			if not _newToken.is_empty():
				token = _newToken
				if transport != null and transport.has_method("SetToken"):
					transport.SetToken(token)
				return {"ok": true, "uid": int(_shell.get("uid", uid)), "token": token, "expiresInMs": int(_shell.get("expiresInMs", 0))}
	return Failure("refreshToken", _res)


## 主动登出（要登录），吊销服务端会话并清空本地 token。
func Logout() -> Dictionary:
	var _res: Dictionary = {"ok": true}
	if IsAuthed():
		_res = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_LOGOUT, {})
	ClearAuth()
	return _res


## 查询账号级羽毛钱包余额、复活档位与今日广告进度。
func GetWallet() -> Dictionary:
	if not IsAuthed():
		return NotAuthed("getWallet")
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_GET, NET_MODEL.PATH_WALLET)
	if bool(_res.get("ok", false)):
		var _shell: Variant = _res.get("data", {})
		if _shell is Dictionary and bool((_shell as Dictionary).get("ok", false)):
			NoteResult(_res)
			return (_shell as Dictionary).duplicate(true)
	return WalletFailure("getWallet", _res)


## 申请激励视频羽毛奖励入账（服务端幂等、日限与冷却校验）。
func ClaimFeatherAdReward(requestId: String) -> Dictionary:
	if not IsAuthed():
		return NotAuthed("claimFeatherAdReward")
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_WALLET_FEATHER_AD, {
		"requestId": requestId,
	})
	if bool(_res.get("ok", false)):
		var _shell: Variant = _res.get("data", {})
		if _shell is Dictionary and bool((_shell as Dictionary).get("ok", false)):
			NoteResult(_res)
			return (_shell as Dictionary).duplicate(true)
	return WalletFailure("claimFeatherAdReward", _res)


## 发起羽毛消费意图事务（shopBuy / revive / talentReset，价格以服务端配置为准）。
func SpendFeather(action: String, requestId: String, goodsId: String = "") -> Dictionary:
	if not IsAuthed():
		return NotAuthed("spendFeather")
	var _payload := {
		"action": action,
		"requestId": requestId,
	}
	if not goodsId.is_empty():
		_payload["goodsId"] = goodsId
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_WALLET_FEATHER_SPEND, _payload)
	if bool(_res.get("ok", false)):
		var _shell: Variant = _res.get("data", {})
		if _shell is Dictionary and bool((_shell as Dictionary).get("ok", false)):
			NoteResult(_res)
			return (_shell as Dictionary).duplicate(true)
	return WalletFailure("spendFeather", _res)


## 解析钱包接口失败响应，保留 balance / required / retryAfterMs / reviveCost 等业务字段。
func WalletFailure(op: String, res: Dictionary) -> Dictionary:
	var _out: Dictionary = Failure(op, res)
	var _data: Variant = res.get("data")
	if _data is Dictionary:
		var _dict := _data as Dictionary
		for _k in ["balance", "required", "reviveCost", "retryAfterMs", "adCount", "adDailyLimit"]:
			if _dict.has(_k):
				_out[_k] = _dict[_k]
	return _out


## 需要登录的通用请求入口。以后邮箱，排行，广播等接口都走这里，统一带 token 和重试。
## 返回 {ok, code, data/error}。没登录返回 notAuthed。
func Request(method: int, path: String, body: Variant = null) -> Dictionary:
	if not IsAuthed():
		return NotAuthed("request")
	# 请求的原始响应。
	var _res: Dictionary = await transport.Request(method, path, body)
	NoteResult(_res)
	return _res


## 清掉登录信息（登出或 token 失效时调用）。
func ClearAuth() -> void:
	uid = 0
	token = ""
	if transport != null and transport.has_method("SetToken"):
		transport.SetToken("")
	if state == NET_MODEL.STATE_AUTHED:
		SetState(NET_MODEL.STATE_ONLINE)


# 是否已经拿到 uid 和 token。
func IsAuthed() -> bool:
	return uid != 0 and token != ""


# 当前登录账号的 uid。
func AuthUid() -> int:
	return uid


# 把失败结果整理一下，必要时发错误事件。
func Failure(op: String, res: Dictionary) -> Dictionary:
	NoteResult(res)
	# 失败响应的状态码。
	var _code := int(res.get("code", 0))
	# 失败响应的原因。
	var _error := str(res.get("error", "unknown"))
	# 要返回的错误结果。
	var _out := {"ok": false, "error": _error, "code": _code}
	# 失败响应里附带的业务数据。
	var _data: Variant = res.get("data")
	if _data is Dictionary and (_data as Dictionary).has("saveRev"):
		_out["saveRev"] = int((_data as Dictionary)["saveRev"])
	if _data is Dictionary and (_data as Dictionary).has("lastRequestId"):
		_out["lastRequestId"] = str((_data as Dictionary)["lastRequestId"])
	if not IsNormalOutcome(_error):
		EmitError(op, _error, _code)
	return _out


# 没登录时返回错误并发错误事件。
func NotAuthed(op: String) -> Dictionary:
	EmitError(op, "notAuthed", 0)
	return {"ok": false, "error": "notAuthed", "code": 0}


## 发网络错误事件的入口。一次操作失败只发一次。
func EmitError(op: String, error: String, code: int) -> void:
	if kernel == null:
		return
	kernel.Events.Dispatch(Topics.NETWORK_ERROR, {"op": op, "error": error, "code": code})


## noSave（第一次登录没存档）、revConflict（存档版本冲突）与钱包业务拒单不算网络错误。
func IsNormalOutcome(error: String) -> bool:
	return error in ["noSave", "revConflict", "insufficientFunds", "adDailyLimit", "adCooldown", "invalidGoods"]


## 服务器有回应（哪怕是 4xx 或 5xx）就当在线；连不上（code=0）就当离线。状态真变了才切换。
func NoteResult(res: Dictionary) -> void:
	# 响应状态码，0 表示连不上。
	var _code := int(res.get("code", 0))
	if _code == 0:
		SetState(NET_MODEL.STATE_OFFLINE)
		return
	if state == NET_MODEL.STATE_OFFLINE:
		SetState(NET_MODEL.STATE_AUTHED if IsAuthed() else NET_MODEL.STATE_ONLINE)


# 状态变化时更新并发出网络状态事件。
func SetState(next: String) -> void:
	if next == state:
		return
	state = next
	if kernel == null:
		return
	kernel.Events.Dispatch(Topics.NETWORK_STATE, {"state": next})
