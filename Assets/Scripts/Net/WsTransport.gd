class_name WsTransport
extends RefCounted

## 长连接传输基类，子类覆写 raw 钩子接入真实 WebSocket。
## 状态：offline / connecting / online / closed。
signal StateChanged(state: String)
# 收到服务器消息时发出，内容是消息本身。
signal MessageReceived(payload: Variant)
# 连接关闭时发出，参数是关闭原因。
signal Closed(reason: String)
# 安排重连时发出，参数是第几次尝试与等待秒数。
signal Reconnecting(attempt: int, delay: float)
# 被服务端踢下线（4001 replaced）时发出，不再自动重连。
signal Kicked(reason: String)
# 令牌失效（4401 authExpired）时发出，等待上层 SetToken 后重连一次。
signal AuthExpired(reason: String)

#region 变量
const STATE_OFFLINE: String = "offline"
const STATE_CONNECTING: String = "connecting"
const STATE_ONLINE: String = "online"
const STATE_CLOSED: String = "closed"
const TYPE_PING: String = "ping"
const TYPE_PONG: String = "pong"
const TYPE_SUBSCRIBE: String = "subscribe"
const TYPE_UNSUBSCRIBE: String = "unsubscribe"
const TYPE_AUTH: String = "auth"
const ENVELOPE_VERSION: int = 1
const DEFAULT_HEARTBEAT_INTERVAL: float = 15.0
const DEFAULT_HEARTBEAT_TIMEOUT: float = 10.0
const DEFAULT_CONNECT_TIMEOUT: float = 10.0
const DEFAULT_RECONNECT_BASE_DELAY: float = 1.0
const DEFAULT_RECONNECT_FACTOR: float = 2.0
const DEFAULT_RECONNECT_MAX_DELAY: float = 30.0
const CLOSE_CODE_REPLACED: int = 4001
const CLOSE_CODE_AUTH_EXPIRED: int = 4401
const CLOSE_CODE_FORBIDDEN: int = 4403
const POLICY_KICKED: String = "kicked"
const POLICY_TERMINAL: String = "terminal"
const POLICY_AUTH_EXPIRED: String = "authExpired"
const POLICY_RECONNECT: String = "reconnect"

var url: String = ""
var state: String = STATE_OFFLINE
var token: String = ""
var heartbeatInterval: float = DEFAULT_HEARTBEAT_INTERVAL
var heartbeatTimeout: float = DEFAULT_HEARTBEAT_TIMEOUT
var connectTimeout: float = DEFAULT_CONNECT_TIMEOUT
var connectElapsed: float = 0.0
var autoReconnect: bool = true
var reconnectBaseDelay: float = DEFAULT_RECONNECT_BASE_DELAY
var reconnectFactor: float = DEFAULT_RECONNECT_FACTOR
var reconnectMaxDelay: float = DEFAULT_RECONNECT_MAX_DELAY
var maxReconnectAttempts: int = 0
var manualClose: bool = false
var reconnectAttempt: int = 0
var reconnectPending: bool = false
var reconnectRemaining: float = 0.0
var awaitingAuthRefresh: bool = false
var authRefreshRetryUsed: bool = false
var authInFirstFrame: bool = false
var requestSeq: int = 0
var pendingRequests: Dictionary = {} # reqId -> { waiter, remaining }
# 可注入的随机源 Callable() -> float [0.0, 1.0]，为空时使用 randf()。
var jitterSource: Callable = Callable()
var heartbeatElapsed: float = 0.0
var awaitingPong: bool = false
var pongWaitElapsed: float = 0.0
var nextSeq: int = 0
var subscriptions: Dictionary = {}
var handlers: Dictionary = {}
#endregion

#region 函数
#region 保护钩子
func _IsRealTransport() -> bool:
	return false


func _OpenRawSocket(_connectUrl: String) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


func _PollRawSocket() -> void:
	pass


func _SendRawText(_text: String) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


func _CloseRawSocket(_reason: String) -> void:
	pass
#endregion

#region 配置与状态
func Configure(wsUrl: String, options: Dictionary = {}) -> void:
	url = wsUrl
	if options.has("token"):
		token = str(options["token"])
	if options.has("heartbeatInterval"):
		heartbeatInterval = float(options["heartbeatInterval"])
	if options.has("heartbeatTimeout"):
		heartbeatTimeout = float(options["heartbeatTimeout"])
	if options.has("connectTimeout"):
		connectTimeout = float(options["connectTimeout"])
	if options.has("autoReconnect"):
		autoReconnect = bool(options["autoReconnect"])
	if options.has("reconnectBaseDelay"):
		reconnectBaseDelay = float(options["reconnectBaseDelay"])
	if options.has("reconnectFactor"):
		reconnectFactor = float(options["reconnectFactor"])
	if options.has("reconnectMaxDelay"):
		reconnectMaxDelay = float(options["reconnectMaxDelay"])
	if options.has("maxReconnectAttempts"):
		maxReconnectAttempts = int(options["maxReconnectAttempts"])
	if options.has("authInFirstFrame"):
		authInFirstFrame = bool(options["authInFirstFrame"])
	if options.has("jitterSource") and options["jitterSource"] is Callable:
		jitterSource = options["jitterSource"]


func SetToken(value: String) -> void:
	token = value
	# 收到 4401 后等待上层刷新 token，拿到新 token 后仅重连一次。
	if awaitingAuthRefresh and not value.is_empty():
		awaitingAuthRefresh = false
		if not authRefreshRetryUsed and _IsRealTransport() and not manualClose and not url.is_empty():
			authRefreshRetryUsed = true
			if state == STATE_OFFLINE:
				_BeginRawConnect()


func GetToken() -> String:
	return token


func State() -> String:
	return state


func IsOpen() -> bool:
	return state == STATE_ONLINE


func IsAwaitingAuthRefresh() -> bool:
	return awaitingAuthRefresh


# 通用协程请求辅助器：按 reqId 匹配回包或超时清理，断连时自动释放全部挂起 waiter。
class RequestWaiter extends RefCounted:
	signal Done
	var done: bool = false
	var response: Dictionary = {}
	func Resolve(res: Dictionary) -> void:
		if done:
			return
		done = true
		response = res
		Done.emit()


func Request(typeName: String, payload: Dictionary = {}, timeoutSec: float = 5.0) -> Dictionary:
	if not _IsRealTransport():
		return {"ok": false, "error": "notImplemented"}
	if not IsOpen():
		return {"ok": false, "error": "notOpen"}
	requestSeq += 1
	var _reqId: String = "r%d_%d" % [requestSeq, nextSeq + 1]
	var _waiter := RequestWaiter.new()
	pendingRequests[_reqId] = {"waiter": _waiter, "remaining": maxf(0.05, timeoutSec)}
	var _sendRes: Dictionary = SendEnvelope(typeName, payload, _reqId)
	if not bool(_sendRes.get("ok", false)):
		pendingRequests.erase(_reqId)
		return _sendRes
	await _waiter.Done
	return _waiter.response


func FailAllPendingRequests(errorCode: String) -> void:
	if pendingRequests.is_empty():
		return
	var _entries: Array = pendingRequests.values()
	pendingRequests.clear()
	for _raw in _entries:
		if _raw is Dictionary:
			var _w: Variant = (_raw as Dictionary).get("waiter", null)
			if _w is RequestWaiter:
				(_w as RequestWaiter).Resolve({"ok": false, "error": errorCode})
#endregion

#region 连接与收发
func ConnectSocket() -> Dictionary:
	if not _IsRealTransport():
		return {"ok": false, "error": "notImplemented"}
	if url.is_empty():
		return {"ok": false, "error": "noUrl"}
	if state == STATE_ONLINE:
		return {"ok": true, "alreadyOpen": true}
	if state == STATE_CONNECTING:
		return {"ok": false, "error": "connectingInFlight"}
	manualClose = false
	reconnectAttempt = 0
	reconnectPending = false
	reconnectRemaining = 0.0
	awaitingAuthRefresh = false
	authRefreshRetryUsed = false
	return _BeginRawConnect()


# 回到前台时重置退避计数并立即重连（被踢或手动关闭状态不重连）。
func ResetBackoffAndReconnect() -> Dictionary:
	if not _IsRealTransport():
		return {"ok": false, "error": "notImplemented"}
	if manualClose:
		return {"ok": false, "error": "manualClosed"}
	if awaitingAuthRefresh:
		return {"ok": false, "error": "awaitingAuthRefresh"}
	if state == STATE_ONLINE:
		return {"ok": true, "alreadyOpen": true}
	if state == STATE_CONNECTING:
		return {"ok": false, "error": "connectingInFlight"}
	if state == STATE_CLOSED:
		return {"ok": false, "error": "closed"}
	reconnectAttempt = 0
	reconnectPending = false
	reconnectRemaining = 0.0
	return _BeginRawConnect()


func Send(payload: Variant) -> Dictionary:
	if not _IsRealTransport():
		return {"ok": false, "error": "notImplemented"}
	if not IsOpen():
		return {"ok": false, "error": "notOpen"}
	var _text: String = ""
	if payload is Dictionary:
		_text = JSON.stringify(payload)
	elif payload is String:
		_text = String(payload)
	else:
		_text = str(payload)
	return _SendRawText(_text)


func CloseSocket(reason: String = "manual") -> void:
	if not _IsRealTransport():
		return
	manualClose = true
	reconnectAttempt = 0
	reconnectPending = false
	reconnectRemaining = 0.0
	awaitingAuthRefresh = false
	_ResetHeartbeat()
	_CloseRawSocket(reason)
	if state != STATE_CLOSED:
		_SetState(STATE_CLOSED)
		Closed.emit(reason)
#endregion

#region 轮询与回调
func Poll(delta: float) -> void:
	if not _IsRealTransport():
		return
	_PollRawSocket()
	var _dt: float = maxf(0.0, delta)
	if state == STATE_CONNECTING and connectTimeout > 0.0:
		connectElapsed += _dt
		if connectElapsed >= connectTimeout:
			connectElapsed = 0.0
			_CloseRawSocket("connectTimeout")
			_HandleRawClose("connectTimeout", 1006)
	elif state == STATE_ONLINE and heartbeatInterval > 0.0:
		if not pendingRequests.is_empty():
			var _timedOut: Array = []
			for _rid in pendingRequests.keys():
				var _entry: Dictionary = pendingRequests[_rid]
				var _rem: float = float(_entry.get("remaining", 0.0)) - _dt
				if _rem <= 0.0:
					_timedOut.append(_rid)
				else:
					_entry["remaining"] = _rem
			for _rid in _timedOut:
				var _expired: Dictionary = pendingRequests.get(_rid, {})
				pendingRequests.erase(_rid)
				var _w: Variant = _expired.get("waiter", null)
				if _w is RequestWaiter:
					(_w as RequestWaiter).Resolve({"ok": false, "error": "requestTimeout", "reqId": str(_rid)})
		if awaitingPong:
			pongWaitElapsed += _dt
			if heartbeatTimeout > 0.0 and pongWaitElapsed >= heartbeatTimeout:
				_CloseRawSocket("heartbeatTimeout")
				_HandleRawClose("heartbeatTimeout", 1001)
		else:
			heartbeatElapsed += _dt
			if heartbeatElapsed >= heartbeatInterval:
				heartbeatElapsed = 0.0
				awaitingPong = true
				pongWaitElapsed = 0.0
				SendEnvelope(TYPE_PING, {})
	elif state == STATE_OFFLINE and reconnectPending and not manualClose:
		reconnectRemaining -= _dt
		if reconnectRemaining <= 0.0:
			reconnectPending = false
			reconnectRemaining = 0.0
			_BeginRawConnect()


func _HandleRawOpen() -> void:
	if manualClose:
		return
	reconnectAttempt = 0
	reconnectPending = false
	reconnectRemaining = 0.0
	awaitingAuthRefresh = false
	authRefreshRetryUsed = false
	_ResetHeartbeat()
	_SetState(STATE_ONLINE)
	if authInFirstFrame and not token.is_empty():
		SendEnvelope(TYPE_AUTH, {"token": token})
	_ResubscribeAll()


func ResolveClosePolicy(code: int, reason: String) -> String:
	if code == CLOSE_CODE_REPLACED or reason == "replaced":
		return POLICY_KICKED
	if code == CLOSE_CODE_FORBIDDEN or reason == "minorRestricted" or reason == "realnameRequired" \
			or reason == "accountBanned" or reason == "accountDeleted":
		return POLICY_TERMINAL
	if code == CLOSE_CODE_AUTH_EXPIRED or reason == "authExpired":
		return POLICY_AUTH_EXPIRED
	return POLICY_RECONNECT


func _HandleRawClose(reason: String, code: int = 1000) -> void:
	var _cleanReason: String = reason
	if _cleanReason.is_empty():
		_cleanReason = "closed"
	_ResetHeartbeat()
	FailAllPendingRequests("connectionClosed")
	if manualClose:
		if state != STATE_CLOSED:
			_SetState(STATE_CLOSED)
			Closed.emit(_cleanReason)
		return
	if state != STATE_ONLINE and state != STATE_CONNECTING:
		return
	var _policy: String = ResolveClosePolicy(code, _cleanReason)
	if _policy == POLICY_KICKED or _policy == POLICY_TERMINAL:
		reconnectPending = false
		reconnectRemaining = 0.0
		awaitingAuthRefresh = false
		authRefreshRetryUsed = true
		_SetState(STATE_CLOSED)
		Closed.emit(_cleanReason)
		Kicked.emit(_cleanReason)
		return
	if _policy == POLICY_AUTH_EXPIRED:
		reconnectPending = false
		reconnectRemaining = 0.0
		awaitingAuthRefresh = not authRefreshRetryUsed
		_SetState(STATE_OFFLINE)
		Closed.emit(_cleanReason)
		AuthExpired.emit(_cleanReason)
		return
	_SetState(STATE_OFFLINE)
	Closed.emit(_cleanReason)
	_ScheduleReconnect()
#endregion

#region 订阅
func Subscribe(channelKey: String, payload: Dictionary = {}) -> Dictionary:
	if channelKey.is_empty():
		return {"ok": false, "error": "invalidChannel"}
	subscriptions[channelKey] = payload.duplicate(true)
	if IsOpen():
		var _sendPayload: Dictionary = payload.duplicate(true)
		_sendPayload["channel"] = channelKey
		return SendEnvelope(TYPE_SUBSCRIBE, _sendPayload)
	return {"ok": true, "queued": true}


func Unsubscribe(channelKey: String) -> Dictionary:
	subscriptions.erase(channelKey)
	if IsOpen():
		SendEnvelope(TYPE_UNSUBSCRIBE, {"channel": channelKey})
	return {"ok": true}


func SubscribedChannels() -> Array:
	var _keys: Array = subscriptions.keys()
	_keys.sort()
	return _keys


func ClearSubscriptions() -> void:
	subscriptions.clear()


func _ResubscribeAll() -> void:
	var _keys: Array = SubscribedChannels()
	for _channelKey in _keys:
		var _key: String = String(_channelKey)
		var _payload: Dictionary = {}
		var _stored: Variant = subscriptions.get(_key, {})
		if _stored is Dictionary:
			var _source: Dictionary = _stored
			_payload = _source.duplicate(true)
		_payload["channel"] = _key
		SendEnvelope(TYPE_SUBSCRIBE, _payload)
#endregion

#region 路由
func RegisterHandler(msgType: String, handler: Callable) -> void:
	if msgType.is_empty() or not handler.is_valid():
		return
	var _list: Array = []
	if handlers.has(msgType):
		var _existing: Variant = handlers[msgType]
		if _existing is Array:
			_list = _existing
	if not _list.has(handler):
		_list.append(handler)
	handlers[msgType] = _list


func UnregisterHandler(msgType: String, handler: Callable) -> void:
	if not handlers.has(msgType):
		return
	var _existing: Variant = handlers[msgType]
	if not (_existing is Array):
		handlers.erase(msgType)
		return
	var _list: Array = _existing
	var _index: int = _list.find(handler)
	if _index >= 0:
		_list.remove_at(_index)
	if _list.is_empty():
		handlers.erase(msgType)
	else:
		handlers[msgType] = _list


func ClearHandlers(msgType: String = "") -> void:
	if msgType.is_empty():
		handlers.clear()
	else:
		handlers.erase(msgType)


func _HandleRawMessage(rawText: String) -> void:
	var _parser: JSON = JSON.new()
	var _parseError: int = _parser.parse(rawText)
	if _parseError != OK:
		MessageReceived.emit(rawText)
		return
	var _parsed: Variant = _parser.data
	if not (_parsed is Dictionary):
		MessageReceived.emit(_parsed)
		return
	var _dict: Dictionary = _parsed
	var _msgType: String = str(_dict.get("type", "")).strip_edges()
	if _msgType.is_empty():
		MessageReceived.emit(_parsed)
		return
	var _env: Dictionary = {
		"type": _msgType,
		"seq": int(_dict.get("seq", 0)),
		"reqId": str(_dict.get("reqId", "")),
		"payload": _dict.get("payload", {}),
	}
	if _msgType == TYPE_PONG:
		awaitingPong = false
		pongWaitElapsed = 0.0
		heartbeatElapsed = 0.0
	elif _msgType == TYPE_PING and IsOpen():
		SendEnvelope(TYPE_PONG, {}, str(_env["reqId"]))
	var _envReqId: String = str(_env["reqId"])
	if not _envReqId.is_empty() and pendingRequests.has(_envReqId):
		var _entry: Dictionary = pendingRequests[_envReqId]
		pendingRequests.erase(_envReqId)
		var _w: Variant = _entry.get("waiter", null)
		if _w is RequestWaiter:
			(_w as RequestWaiter).Resolve({"ok": true, "envelope": _env, "payload": _env.get("payload", {})})
	var _handlersRaw: Variant = handlers.get(_msgType, [])
	var _list: Array = []
	if _handlersRaw is Array:
		var _source: Array = _handlersRaw
		_list = _source.duplicate()
	for _cb in _list:
		if not (_cb is Callable):
			continue
		var _callable: Callable = _cb
		if not _callable.is_valid():
			continue
		_callable.call(_env)
	MessageReceived.emit(_env)
#endregion

#region 信封
func BuildEnvelope(typeName: String, payload: Variant = {}, reqId: String = "") -> Dictionary:
	nextSeq += 1
	var _envelope: Dictionary = {
		"v": ENVELOPE_VERSION,
		"type": typeName,
		"seq": nextSeq,
		"reqId": reqId,
		"payload": payload,
	}
	return _envelope


func SendEnvelope(typeName: String, payload: Variant = {}, reqId: String = "") -> Dictionary:
	if not _IsRealTransport():
		return {"ok": false, "error": "notImplemented"}
	if not IsOpen():
		return {"ok": false, "error": "notOpen"}
	var _env: Dictionary = BuildEnvelope(typeName, payload, reqId)
	var _result: Dictionary = Send(_env)
	if not bool(_result.get("ok", false)):
		return _result
	return {"ok": true, "seq": int(_env["seq"]), "reqId": reqId, "envelope": _env}
#endregion

#region 平台矩阵
static func _HasJsSocketApi(apiName: String) -> bool:
	if not Engine.has_singleton("JavaScriptBridge"):
		return false
	var _bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if _bridge == null:
		return false
	var _api: Variant = _bridge.call("get_interface", apiName)
	return _api != null


static func ResolveTransportKind(context: Dictionary = {}) -> String:
	if bool(context.get("forceNull", false)):
		return "null"
	if context.has("enabled") and not bool(context["enabled"]):
		return "null"
	var _platform: String = str(context.get("platform", "")).strip_edges().to_lower()
	var _isWeb: bool = OS.has_feature("web")
	if context.has("isWeb"):
		_isWeb = bool(context["isWeb"])
	var _hasTt: bool = _HasJsSocketApi("tt")
	if context.has("hasTtSocket"):
		_hasTt = bool(context["hasTtSocket"])
	var _hasWx: bool = _HasJsSocketApi("wx")
	if context.has("hasWxSocket"):
		_hasWx = bool(context["hasWxSocket"])
	if _platform == "douyin" or _platform == "tiktok":
		if _hasTt:
			return "minigame_tt"
		if _isWeb and _hasWx:
			return "minigame_wx"
		return "native"
	if _platform == "wechat":
		if _hasWx:
			return "minigame_wx"
		return "native"
	if _hasTt:
		return "minigame_tt"
	if _hasWx:
		return "minigame_wx"
	return "native"


static func CreateForPlatform(context: Dictionary = {}) -> WsTransport:
	var _kind: String = ResolveTransportKind(context)
	var _scriptPath: String = "res://Assets/Scripts/Net/NativeWsTransport.gd"
	if _kind == "null":
		_scriptPath = "res://Assets/Scripts/Net/NullWsTransport.gd"
	elif _kind == "minigame_tt" or _kind == "minigame_wx":
		_scriptPath = "res://Assets/Scripts/Net/MiniGameWsTransport.gd"
	var _resource: Resource = load(_scriptPath)
	if _resource == null or not (_resource is GDScript):
		return null
	var _script: GDScript = _resource
	var _newObject: Variant = _script.new()
	var _transport: WsTransport = _newObject
	if _kind == "minigame_tt":
		_transport.call("SetPreferredApi", "tt")
	elif _kind == "minigame_wx":
		_transport.call("SetPreferredApi", "wx")
	if context.has("wsUrl"):
		var _options: Dictionary = {}
		var _rawOptions: Variant = context.get("options", null)
		if _rawOptions is Dictionary:
			_options = _rawOptions
		_transport.Configure(str(context["wsUrl"]), _options)
	return _transport
#endregion

#region 内部辅助
func _SetState(nextState: String) -> void:
	if state == nextState:
		return
	state = nextState
	StateChanged.emit(state)


func _ResetHeartbeat() -> void:
	heartbeatElapsed = 0.0
	awaitingPong = false
	pongWaitElapsed = 0.0


func _NextJitterUnit() -> float:
	if jitterSource.is_valid():
		return clampf(float(jitterSource.call()), 0.0, 1.0)
	return randf()


func NextReconnectCap(attemptIndex: int) -> float:
	return minf(reconnectMaxDelay, reconnectBaseDelay * float(pow(reconnectFactor, maxf(0.0, float(attemptIndex - 1)))))


func NextReconnectDelay(attemptIndex: int) -> float:
	# full-jitter 退避：delay = rand(0, min(max, base * factor^(n-1)))
	return _NextJitterUnit() * NextReconnectCap(attemptIndex)


func _ScheduleReconnect() -> void:
	if not autoReconnect:
		return
	if maxReconnectAttempts > 0 and reconnectAttempt >= maxReconnectAttempts:
		reconnectPending = false
		reconnectRemaining = 0.0
		return
	reconnectAttempt += 1
	var _delay: float = NextReconnectDelay(reconnectAttempt)
	reconnectPending = true
	reconnectRemaining = _delay
	Reconnecting.emit(reconnectAttempt, _delay)


func _BeginRawConnect() -> Dictionary:
	connectElapsed = 0.0
	_ResetHeartbeat()
	_SetState(STATE_CONNECTING)
	var _result: Dictionary = _OpenRawSocket(url)
	if not bool(_result.get("ok", false)):
		_SetState(STATE_OFFLINE)
		if not manualClose and autoReconnect:
			_ScheduleReconnect()
	return _result
#endregion
#endregion
