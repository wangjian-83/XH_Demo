extends Node

## 账号/存档网服务（服务号 &"net"）——底座级，跟 SaveStore / PlatformBridge / HotUpdateService 同层。
## 由主管在 Kernel.gd:_ready() 里装配（new + add_child + Setup + register），不写 module.gd（docs/网络模块设计.md）。
##   - 六方法跨路接口（docs/网络模块设计.md）：Login / GetSave / PutSave / ClearAuth / IsAuthed / AuthUid。
##   - 状态只在真正变化后经 kernel.Events 派发 NETWORK_STATE / NETWORK_ERROR，禁轮询。
##   - 不调 B/C 路实现类；存档内容由调用方传进来。
## 探针/装配可以 Setup(kernelRef, gameConfig, transportOverride) 注入假 transport，不需要真服务器。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")
const TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/Transport.gd")

var kernel: Node = null
var transport: Variant = null
var networkConfig: Dictionary = {}
var uid := 0
var token := ""
var state := NET_MODEL.STATE_OFFLINE
var zoneId := "main"


## 底座样板同 HotUpdateService.Setup：只存引用、建传输、不发请求。
## transportOverride 只给探针注入假请求用，正式装配传两参即可。
func Setup(kernelRef: Node, gameConfig: Dictionary, transportOverride: Variant = null) -> void:
	kernel = kernelRef
	var _network: Dictionary = {}
	var _rawNetwork: Variant = gameConfig.get("network", null)
	if _rawNetwork is Dictionary:
		_network = _rawNetwork
	networkConfig = _network.duplicate(true)
	SetZoneId(str(_network.get("zoneId", "main")))
	if transportOverride != null:
		transport = transportOverride
	else:
		transport = TRANSPORT_SCRIPT.new(self)
	if transport != null and transport.has_method("Configure"):
		transport.Configure(networkConfig)
	if token != "" and transport != null and transport.has_method("SetToken"):
		transport.SetToken(token)


func State() -> String:
	return state


## 分区预留：只影响请求协议，不写进存档 JSON；切区前调用方需要重新拉档。
func SetZoneId(value: String) -> void:
	var _text := value.strip_edges()
	zoneId = _text if not _text.is_empty() else "main"


func ZoneId() -> String:
	return zoneId


## C 路调：POST /login。成功后内部保存 uid/token 并派发 NETWORK_STATE=authed。
## 返回 docs/网络模块设计.md 的 200 壳：{ok, uid, token, saveRev, hasSave}；失败为 {ok:false, error, code}。
func Login(code: String, anonymousCode: String, clientVersion: String, platform: String = "douyin") -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN, {
		"platform": platform,
		"code": code,
		"anonymousCode": anonymousCode,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "login")


## 账号体系：注册 / 账号密码登录 / 手机验证码登录——与 /login 同壳，成功即落鉴权态。
func Register(username: String, password: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_REGISTER, {
		"username": username,
		"password": password,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "register")


func LoginPassword(username: String, password: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN_PASSWORD, {
		"username": username,
		"password": password,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "loginPassword")


func LoginPhone(phone: String, code: String, clientVersion: String) -> Dictionary:
	return await SessionShell(NET_MODEL.PATH_LOGIN_PHONE, {
		"phone": phone,
		"code": code,
		"clientVersion": clientVersion,
		"apiVersion": NET_MODEL.API_VERSION,
		"zoneId": zoneId,
	}, "loginPhone")


## 手机验证码发送（未鉴权）：{ok} 或 {ok, devCode}（仅开发回显）。
func SmsSend(phone: String) -> Dictionary:
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_SMS_SEND, {"phone": phone})
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			NoteResult(_res)
			return {"ok": true, "devCode": str(_shell.get("devCode", ""))}
	return Failure("smsSend", _res)


## 当前账号概况（鉴权）：identities / 实名 / 存档概况。
func Me() -> Dictionary:
	var _res: Dictionary = await Request(HTTPClient.METHOD_GET, NET_MODEL.PATH_ME)
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("me", _res)


## 绑定手机号（鉴权）：验证码通过后挂到当前 uid。
func BindPhone(phone: String, code: String) -> Dictionary:
	var _res: Dictionary = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_BIND_PHONE, {"phone": phone, "code": code})
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("bindPhone", _res)


## 实名认证（鉴权）：姓名 + 证件号，服务端只回年龄段的判定结果。
func RealnameSubmit(realName: String, idNumber: String) -> Dictionary:
	var _res: Dictionary = await Request(HTTPClient.METHOD_POST, NET_MODEL.PATH_REALNAME, {
		"name": realName, "idNumber": idNumber,
	})
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			return _shell
	return Failure("realname", _res)


## 会话型请求共用（/login 与注册/账号密码/手机验证码）：成功即写鉴权态并返回扁平壳。
func SessionShell(path: String, body: Dictionary, op: String) -> Dictionary:
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_POST, path, body)
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			uid = int(_shell.get("uid", 0))
			token = str(_shell.get("token", ""))
			var _returnedZone := str(_shell.get("zoneId", "")).strip_edges()
			if not _returnedZone.is_empty():
				zoneId = _returnedZone
			transport.SetToken(token)
			SetState(NET_MODEL.STATE_AUTHED)
			return {
				"ok": true,
				"uid": uid,
				"zoneId": zoneId,
				"token": token,
				"saveRev": int(_shell.get("saveRev", 0)),
				"hasSave": bool(_shell.get("hasSave", false)),
				"realnameVerified": bool(_shell.get("realnameVerified", false)),
				"ageBand": str(_shell.get("ageBand", "")),
				"identities": _shell.get("identities", []),
			}
	return Failure(op, _res)


## B 路调：GET /save。返回 docs/网络模块设计.md 壳：{ok, saveRev, data} / {ok:false, error:"noSave"}。
func GetSave() -> Dictionary:
	if not IsAuthed():
		return NotAuthed("getSave")
	var _path := NET_MODEL.PATH_SAVE + "?zoneId=" + zoneId.uri_encode()
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_GET, _path)
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			var _data: Variant = _shell.get("data", {})
			if not (_data is Dictionary):
				return {"ok": false, "error": "badPayload", "code": int(_res.get("code", 0))}
			NoteResult(_res)
			return {"ok": true, "saveRev": int(_shell.get("saveRev", 0)), "data": _data}
	return Failure("getSave", _res)


## B 路调：PUT /save。返回 docs/网络模块设计.md 壳：{ok, saveRev} / {ok:false, error:"revConflict", saveRev} 等。
func PutSave(rev: int, data: Dictionary) -> Dictionary:
	if not IsAuthed():
		return NotAuthed("putSave")
	var _payload := {
		"schemaVersion": NET_MODEL.SCHEMA_VERSION,
		"saveRev": rev,
		"zoneId": zoneId,
		"data": data,
	}
	if JSON.stringify(_payload).to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		EmitError("putSave", "tooLarge", 413)
		return {"ok": false, "error": "tooLarge", "code": 413}
	var _res: Dictionary = await transport.Request(HTTPClient.METHOD_PUT, NET_MODEL.PATH_SAVE, _payload)
	if bool(_res.get("ok", false)):
		var _shell: Dictionary = _res.get("data", {})
		if bool(_shell.get("ok", false)):
			NoteResult(_res)
			return {"ok": true, "saveRev": int(_shell.get("saveRev", rev + 1))}
	return Failure("putSave", _res)


## 通用鉴权请求出口（总纲 A2）：二期邮箱/排行/广播等 HTTP 端点共用 token/状态/重试。
## 返回 transport 归一壳 {ok, code, data?|error?}；未鉴权返回 notAuthed。错误是否上报由调用方定。
func Request(method: int, path: String, body: Variant = null) -> Dictionary:
	if not IsAuthed():
		return NotAuthed("request")
	var _res: Dictionary = await transport.Request(method, path, body)
	NoteResult(_res)
	return _res


## 主管/boot 调：清身份（登出、token 失效）。
func ClearAuth() -> void:
	uid = 0
	token = ""
	if transport != null and transport.has_method("SetToken"):
		transport.SetToken("")
	if state == NET_MODEL.STATE_AUTHED:
		SetState(NET_MODEL.STATE_ONLINE)


func IsAuthed() -> bool:
	return uid != 0 and token != ""


func AuthUid() -> int:
	return uid


func Failure(op: String, res: Dictionary) -> Dictionary:
	NoteResult(res)
	var _code := int(res.get("code", 0))
	var _error := str(res.get("error", "unknown"))
	var _out := {"ok": false, "error": _error, "code": _code}
	var _data: Variant = res.get("data")
	if _data is Dictionary and (_data as Dictionary).has("saveRev"):
		_out["saveRev"] = int((_data as Dictionary)["saveRev"])
	if not IsNormalOutcome(_error):
		EmitError(op, _error, _code)
	return _out


func NotAuthed(op: String) -> Dictionary:
	EmitError(op, "notAuthed", 0)
	return {"ok": false, "error": "notAuthed", "code": 0}


## 派发点收口：只在操作失败（重试耗尽）后各发一次；payload 形状按 docs/网络模块设计.md。
func EmitError(op: String, error: String, code: int) -> void:
	if kernel == null:
		return
	kernel.Events.Dispatch(Topics.NETWORK_ERROR, {"op": op, "error": error, "code": code})


## noSave（首次登录无档）与 revConflict（最后写入者胜）是协议正常分支，不算 NETWORK_ERROR。
func IsNormalOutcome(error: String) -> bool:
	return error == "noSave" or error == "revConflict"


## 服务器给出任何响应（哪怕 4xx/5xx）＝在线；传输级失败（code==0）＝离线。只在变化时切换。
func NoteResult(res: Dictionary) -> void:
	var _code := int(res.get("code", 0))
	if _code == 0:
		SetState(NET_MODEL.STATE_OFFLINE)
		return
	if state == NET_MODEL.STATE_OFFLINE:
		SetState(NET_MODEL.STATE_AUTHED if IsAuthed() else NET_MODEL.STATE_ONLINE)


func SetState(next: String) -> void:
	if next == state:
		return
	state = next
	if kernel == null:
		return
	kernel.Events.Dispatch(Topics.NETWORK_STATE, {"state": next})
