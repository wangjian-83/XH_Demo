extends Node

const TEST_URL := "wss://mock.invalid/ws"
const WS_TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/WsTransport.gd")
const NULL_WS_SCRIPT := preload("res://Assets/Scripts/Net/NullWsTransport.gd")
const NATIVE_WS_SCRIPT := preload("res://Assets/Scripts/Net/NativeWsTransport.gd")
const MINIGAME_WS_SCRIPT := preload("res://Assets/Scripts/Net/MiniGameWsTransport.gd")

#region 变量
var passCount := 0
var fail := 0
#endregion

#region 函数
func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	TestStateMachine()
	TestHeartbeatAndTimeout()
	TestExponentialBackoffReconnect()
	TestCloseCodePolicyAndJitter()
	TestAutoResubscribe()
	TestEnvelopeAndRouting()
	TestNativeWsTransport()
	TestMiniGameWsTransport()
	TestPlatformMatrix()
	print("[WS_TRANSPORT_PROBE] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)

func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
	else:
		fail += 1
		print("[WS_TRANSPORT_PROBE] FAIL " + label)

func ParseSentJson(rawText: String) -> Dictionary:
	var _parsed: Variant = JSON.parse_string(rawText)
	if _parsed is Dictionary:
		var _dict: Dictionary = _parsed
		return _dict
	return {}

func TestStateMachine() -> void:
	var _ws: FakeRawWs = FakeRawWs.new()
	_ws.Configure("")
	var _res: Dictionary = _ws.ConnectSocket()
	Check(not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "noUrl", "empty url returns noUrl")
	Check(_ws.state == "offline", "starts offline")
	_res = _ws.Send("hello")
	Check(not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "notOpen", "send while offline returns notOpen")
	_ws.Configure(TEST_URL)
	_res = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)) and not _res.has("alreadyOpen"), "connect returns ok")
	Check(_ws.state == "connecting", "connect switches connecting")
	Check(_ws.openUrls.size() == 1 and _ws.openUrls[0] == TEST_URL, "connect opens raw url")
	_res = _ws.ConnectSocket()
	Check(not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "connectingInFlight", "duplicate connect while connecting")
	_ws.SimulateOpen()
	Check(_ws.state == "online", "simulate open switches online")
	_res = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)) and bool(_res.get("alreadyOpen", false)), "duplicate connect while online returns alreadyOpen")

	var _closedReasons: Array[String] = []
	_ws.Closed.connect(func(reason: String) -> void: _closedReasons.append(reason))
	_ws.CloseSocket("manualClose")
	Check(_ws.state == "closed", "manual close switches closed")
	Check(not _ws.reconnectPending, "manual close does not schedule reconnect")
	Check(_closedReasons.size() == 1 and _closedReasons[0] == "manualClose", "manual close emits Closed once")
	Check(_ws.closeReasons.size() == 1 and _ws.closeReasons[0] == "manualClose", "manual close closes raw once")
	_ws.CloseSocket("manualClose")
	Check(_closedReasons.size() == 1, "second CloseSocket is idempotent")
	_res = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)) and not _res.has("alreadyOpen"), "connect after closed returns ok")
	Check(_ws.state == "connecting", "connect after closed switches connecting")
	Check(_ws.openUrls.size() == 2, "connect after closed opens raw again")

func TestHeartbeatAndTimeout() -> void:
	var _ws: FakeRawWs = FakeRawWs.new()
	_ws.Configure(TEST_URL)
	_ws.heartbeatInterval = 1
	_ws.heartbeatTimeout = 3
	var _closedReasons: Array[String] = []
	_ws.Closed.connect(func(reason: String) -> void: _closedReasons.append(reason))
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "connect for heartbeat")
	_ws.SimulateOpen()

	_ws.Poll(1)
	Check(_ws.awaitingPong, "poll at interval sets awaitingPong")
	Check(_ws.sentTexts.size() == 1, "poll at interval sends ping")
	var _ping: Dictionary = ParseSentJson(_ws.sentTexts[0])
	Check(_ping.get("type", "") == "ping", "heartbeat ping has ping type")
	var _pingReqId: Variant = _ping.get("reqId", "")

	_ws.SimulateMessage(JSON.stringify({"type": "pong", "reqId": _pingReqId}))
	Check(not _ws.awaitingPong, "pong clears awaitingPong")

	var _serverReqId: String = "serverReq1"
	_ws.SimulateMessage(JSON.stringify({"type": "ping", "reqId": _serverReqId}))
	Check(_ws.sentTexts.size() == 2, "server ping sends pong reply")
	var _pongReply: Dictionary = ParseSentJson(_ws.sentTexts[1])
	Check(_pongReply.get("type", "") == "pong", "pong reply has pong type")
	Check(_pongReply.get("reqId", "") == _serverReqId, "pong reply echoes reqId")

	_ws.Poll(1)
	Check(_ws.awaitingPong, "second heartbeat awaits pong")
	_ws.Poll(4)
	Check(_ws.state == "offline", "heartbeat timeout switches offline")
	Check(_ws.reconnectPending, "heartbeat timeout schedules reconnect")
	Check(_closedReasons.size() == 1 and _closedReasons[0] == "heartbeatTimeout", "timeout emits Closed heartbeatTimeout")
	_ws.Poll(4)
	_ws.Poll(1)
	Check(_closedReasons.size() == 1, "timeout emits Closed only once")
	Check(_ws.closeReasons.count("heartbeatTimeout") == 1, "timeout closes raw once")

func TestExponentialBackoffReconnect() -> void:
	var _ws: FakeRawWs = FakeRawWs.new()
	_ws.reconnectMaxDelay = 4.0
	_ws.maxReconnectAttempts = 3
	# 注入固定随机源 1.0 验证指数上限 1 / 2 / 4 .
	_ws.jitterSource = func() -> float: return 1.0
	Check(is_equal_approx(float(_ws.NextReconnectDelay(1)), 1.0), "next delay attempt 1 is 1")
	Check(is_equal_approx(float(_ws.NextReconnectDelay(2)), 2.0), "next delay attempt 2 is 2")
	Check(is_equal_approx(float(_ws.NextReconnectDelay(3)), 4.0), "next delay attempt 3 is 4")
	Check(is_equal_approx(float(_ws.NextReconnectDelay(4)), 4.0), "next delay capped at 4")
	Check(is_equal_approx(float(_ws.NextReconnectDelay(5)), 4.0), "next delay stays capped at 4")

	var _delays: Array[float] = []
	_ws.Reconnecting.connect(func(_attempt: Variant = null, _delay: Variant = null) -> void:
		var _value: float = float(_delay) if _delay != null else float(_attempt)
		_delays.append(_value)
	)
	_ws.Configure(TEST_URL)
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "connect for backoff")
	_ws.SimulateOpen()
	_ws.SimulateClose("networkDown", 1006)
	Check(_ws.reconnectPending, "network close schedules reconnect")
	_ws.failNextOpen = true
	_ws.Poll(1)
	_ws.failNextOpen = true
	_ws.Poll(2)
	_ws.failNextOpen = true
	_ws.Poll(4)
	Check(_delays.size() == 3 and is_equal_approx(_delays[0], 1.0) and is_equal_approx(_delays[1], 2.0) and is_equal_approx(_delays[2], 4.0), "Reconnecting delays grow 1 2 4")
	var _openCount: int = _ws.openUrls.size()
	Check(not _ws.reconnectPending, "maxReconnectAttempts stops retries")
	_ws.Poll(8)
	Check(_ws.openUrls.size() == _openCount, "truncated backoff does not open again")

	var _wsReset: FakeRawWs = FakeRawWs.new()
	_wsReset.reconnectMaxDelay = 4.0
	_wsReset.maxReconnectAttempts = 5
	_wsReset.jitterSource = func() -> float: return 1.0
	var _resetDelays: Array[float] = []
	_wsReset.Reconnecting.connect(func(_attempt: Variant = null, _delay: Variant = null) -> void:
		var _value: float = float(_delay) if _delay != null else float(_attempt)
		_resetDelays.append(_value)
	)
	_wsReset.Configure(TEST_URL)
	_wsReset.ConnectSocket()
	_wsReset.SimulateOpen()
	_wsReset.SimulateClose("networkDown", 1006)
	_wsReset.failNextOpen = true
	_wsReset.Poll(1)
	Check(_wsReset.reconnectPending, "failed reconnect reschedules")
	_wsReset.Poll(2)
	Check(_wsReset.state == "connecting", "second reconnect opens socket")
	_wsReset.SimulateOpen()
	Check(_wsReset.state == "online", "reconnect succeeds")
	Check(_wsReset.reconnectAttempt == 0, "reconnectAttempt resets after success")
	_wsReset.SimulateClose("networkDown", 1006)
	_wsReset.Poll(1)
	Check(_resetDelays.size() > 0 and is_equal_approx(_resetDelays[_resetDelays.size() - 1], 1.0), "reconnect delay restarts at 1")

	var _wsCancel: FakeRawWs = FakeRawWs.new()
	_wsCancel.Configure(TEST_URL)
	_wsCancel.ConnectSocket()
	_wsCancel.SimulateOpen()
	_wsCancel.SimulateClose("networkDown", 1006)
	Check(_wsCancel.reconnectPending, "disconnect pending before cancel")
	var _cancelOpenCount: int = _wsCancel.openUrls.size()
	_wsCancel.CloseSocket("manualCancel")
	Check(not _wsCancel.reconnectPending, "CloseSocket cancels pending reconnect")
	Check(_wsCancel.state == "closed", "CloseSocket while pending switches closed")
	_wsCancel.Poll(100)
	Check(_wsCancel.openUrls.size() == _cancelOpenCount, "poll after cancel does not reconnect")

func TestCloseCodePolicyAndJitter() -> void:
	# 4001 replaced：不重连、发 Kicked、ResetBackoffAndReconnect 不复活 .
	var _wsKick: FakeRawWs = FakeRawWs.new()
	var _kicked: Array[String] = []
	_wsKick.Kicked.connect(func(reason: String) -> void: _kicked.append(reason))
	_wsKick.Configure(TEST_URL)
	_wsKick.ConnectSocket()
	_wsKick.SimulateOpen()
	_wsKick.SimulateClose("replaced", 4001)
	Check(_wsKick.state == "closed", "4001 closes transport without offline backoff")
	Check(not _wsKick.reconnectPending, "4001 does not schedule reconnect")
	Check(_kicked.size() == 1 and _kicked[0] == "replaced", "4001 emits Kicked once")
	var _kickOpens: int = _wsKick.openUrls.size()
	_wsKick.Poll(60.0)
	var _resumeKick: Dictionary = _wsKick.ResetBackoffAndReconnect()
	Check(not bool(_resumeKick.get("ok", true)) and _wsKick.openUrls.size() == _kickOpens, "4001 kicked cannot be resumed by foreground")

	# 4401 authExpired：发 AuthExpired，SetToken 后重连一次；连续失败不再循环 .
	var _wsAuth: FakeRawWs = FakeRawWs.new()
	var _authExpired: Array[String] = []
	_wsAuth.AuthExpired.connect(func(reason: String) -> void: _authExpired.append(reason))
	_wsAuth.Configure(TEST_URL, {"token": "old-tok"})
	_wsAuth.ConnectSocket()
	_wsAuth.SimulateOpen()
	_wsAuth.SimulateClose("authExpired", 4401)
	Check(_wsAuth.state == "offline" and not _wsAuth.reconnectPending, "4401 pauses reconnect awaiting refresh")
	Check(_authExpired.size() == 1 and _authExpired[0] == "authExpired", "4401 emits AuthExpired")
	var _opensBeforeToken: int = _wsAuth.openUrls.size()
	_wsAuth.Poll(60.0)
	Check(_wsAuth.openUrls.size() == _opensBeforeToken, "4401 does not reconnect before SetToken")
	_wsAuth.SetToken("fresh-tok")
	Check(_wsAuth.token == "fresh-tok" and _wsAuth.state == "connecting" and _wsAuth.openUrls.size() == _opensBeforeToken + 1, "SetToken triggers single reconnect after 4401")
	# 刷新后仍返回 4401，不再触发第二次 SetToken 自动重连 .
	_wsAuth.SimulateClose("authExpired", 4401)
	var _opensAfterSecond4401: int = _wsAuth.openUrls.size()
	_wsAuth.SetToken("another-tok")
	Check(_wsAuth.openUrls.size() == _opensAfterSecond4401, "4401 refresh retries only once per cycle")
	# 手动重连成功后标志位重置 .
	_wsAuth.ConnectSocket()
	_wsAuth.SimulateOpen()
	Check(not _wsAuth.authRefreshRetryUsed and not _wsAuth.awaitingAuthRefresh, "open resets auth refresh retry flag")

	# full-jitter 随机源注入测试：delay = rand * min(max, base * factor^(n-1)) .
	var _wsJitter: FakeRawWs = FakeRawWs.new()
	_wsJitter.reconnectBaseDelay = 1.0
	_wsJitter.reconnectFactor = 2.0
	_wsJitter.reconnectMaxDelay = 10.0
	_wsJitter.jitterSource = func() -> float: return 0.25
	Check(is_equal_approx(_wsJitter.NextReconnectDelay(1), 0.25), "full jitter 0.25 * cap(1)")
	Check(is_equal_approx(_wsJitter.NextReconnectDelay(3), 1.0), "full jitter 0.25 * cap(4)")
	_wsJitter.jitterSource = func() -> float: return 0.5
	Check(is_equal_approx(_wsJitter.NextReconnectDelay(5), 5.0), "full jitter 0.5 * cap(10)")
	_wsJitter.jitterSource = func() -> float: return 0.0
	Check(is_equal_approx(_wsJitter.NextReconnectDelay(2), 0.0), "full jitter 0.0 gives 0")

	# ResetBackoffAndReconnect：退避中回到前台立即重连并归零计数 .
	var _wsFg: FakeRawWs = FakeRawWs.new()
	_wsFg.jitterSource = func() -> float: return 1.0
	_wsFg.Configure(TEST_URL)
	_wsFg.ConnectSocket()
	_wsFg.SimulateOpen()
	_wsFg.SimulateClose("networkDown", 1006)
	Check(_wsFg.reconnectPending and _wsFg.reconnectAttempt == 1, "backoff pending before foreground resume")
	var _fgRes: Dictionary = _wsFg.ResetBackoffAndReconnect()
	Check(bool(_fgRes.get("ok", false)) and _wsFg.reconnectAttempt == 0 and not _wsFg.reconnectPending and _wsFg.state == "connecting", "ResetBackoffAndReconnect resets backoff and connects now")

	# 4403 minorRestricted / realnameRequired 及 accountBanned / accountDeleted 终态不重连且不尝试刷新 token .
	for _case in [[4403, "minorRestricted"], [4403, "realnameRequired"], [4401, "accountBanned"], [4401, "accountDeleted"]]:
		var _wsTerm: FakeRawWs = FakeRawWs.new()
		var _termKicked: Array[String] = []
		var _termAuth: Array[String] = []
		_wsTerm.Kicked.connect(func(r: String) -> void: _termKicked.append(r))
		_wsTerm.AuthExpired.connect(func(r: String) -> void: _termAuth.append(r))
		_wsTerm.Configure(TEST_URL, {"token": "tok"})
		_wsTerm.ConnectSocket()
		_wsTerm.SimulateOpen()
		_wsTerm.SimulateClose(str(_case[1]), int(_case[0]))
		Check(_wsTerm.state == "closed" and not _wsTerm.reconnectPending and not _wsTerm.awaitingAuthRefresh, "terminal close stops reconnect for " + str(_case[1]))
		Check(_termKicked.size() == 1 and _termKicked[0] == str(_case[1]) and _termAuth.is_empty(), "terminal close emits Kicked with exact reason for " + str(_case[1]))

func TestAutoResubscribe() -> void:
	var _ws: FakeRawWs = FakeRawWs.new()
	_ws.Configure(TEST_URL)
	var _subRes: Dictionary = _ws.Subscribe("", {"room": 1})
	Check(not bool(_subRes.get("ok", true)) and str(_subRes.get("error", "")) == "invalidChannel", "empty channel returns invalidChannel")
	_subRes = _ws.Subscribe("chat:b", {"limit": 20})
	Check(bool(_subRes.get("ok", false)) and bool(_subRes.get("queued", false)), "offline subscribe returns queued")
	Check(_ws.sentTexts.is_empty(), "offline subscribe does not send")
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "connect for subscribe")
	_ws.SimulateOpen()
	_ws.Subscribe("chat:a", {"room": 1})
	var _join: Dictionary = ParseSentJson(_ws.sentTexts[_ws.sentTexts.size() - 1])
	Check(str(_join.get("type", "")) == "subscribe", "online subscribe sends subscribe envelope")
	var _joinPayload: Dictionary = _join.get("payload", {})
	Check(str(_joinPayload.get("channel", "")) == "chat:a", "subscribe envelope carries channel")
	Check(int(_joinPayload.get("room", 0)) == 1, "subscribe envelope flattens params into payload")
	_ws.Subscribe("chat:z", {"room": 30})
	var _joinZ: Dictionary = ParseSentJson(_ws.sentTexts[_ws.sentTexts.size() - 1])
	var _joinZPayload: Dictionary = _joinZ.get("payload", {})
	Check(str(_joinZPayload.get("channel", "")) == "chat:z" and int(_joinZPayload.get("room", 0)) == 30, "second online subscribe sends chat:z")
	_ws.Unsubscribe("chat:b")
	var _unsub: Dictionary = ParseSentJson(_ws.sentTexts[_ws.sentTexts.size() - 1])
	Check(str(_unsub.get("type", "")) == "unsubscribe", "unsubscribe sends unsubscribe envelope")
	var _unsubPayload: Dictionary = _unsub.get("payload", {})
	Check(str(_unsubPayload.get("channel", "")) == "chat:b", "unsubscribe envelope carries channel")
	var _beforeReconnect: int = _ws.sentTexts.size()
	_ws.SimulateClose("networkDown", 1006)
	_ws.Poll(1)
	Check(_ws.state == "connecting", "reconnect for resubscribe starts")
	_ws.SimulateOpen()
	Check(_ws.state == "online", "reconnected online")
	var _resubChannels: Array[String] = []
	var _resubRooms: Dictionary = {}
	for _i in range(_beforeReconnect, _ws.sentTexts.size()):
		var _env: Dictionary = ParseSentJson(_ws.sentTexts[_i])
		if str(_env.get("type", "")) == "subscribe":
			var _payload: Dictionary = _env.get("payload", {})
			var _channel: String = str(_payload.get("channel", ""))
			_resubChannels.append(_channel)
			_resubRooms[_channel] = int(_payload.get("room", 0))
	Check(_resubChannels.size() == 2 and _resubChannels[0] == "chat:a" and _resubChannels[1] == "chat:z", "reconnect resubscribes sorted chat:a then chat:z")
	Check(not _resubChannels.has("chat:b"), "cancelled channel is not resubscribed")
	Check(int(_resubRooms.get("chat:a", 0)) == 1, "resubscribe keeps room param")
	Check(int(_resubRooms.get("chat:z", 0)) == 30, "resubscribe keeps second channel params")

func TestEnvelopeAndRouting() -> void:
	var _ws: FakeRawWs = FakeRawWs.new()
	_ws.token = "secret-tok"
	_ws.Configure(TEST_URL)
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "connect for envelope routing")
	_ws.SimulateOpen()
	var _env1: Dictionary = _ws.BuildEnvelope("chat", {"text": "hi"}, "")
	Check(_env1.size() == 5 and int(_env1.get("v", 0)) == 1 and _env1.has("type") and _env1.has("seq") and _env1.has("reqId") and _env1.has("payload") and not _env1.has("token"), "BuildEnvelope has five keys with v=1")
	Check(str(_env1.get("reqId", "missing")) == "", "empty reqId preserved")
	Check(not JSON.stringify(_env1).contains("secret-tok"), "BuildEnvelope excludes token")
	var _env2: Dictionary = _ws.BuildEnvelope("chat", {"text": "next"}, "req1")
	var _seq1: Variant = _env1.get("seq", 0)
	var _seq2: Variant = _env2.get("seq", 0)
	Check(int(_seq2) > int(_seq1), "envelope seq increases")
	_ws.SendEnvelope("chat", {"text": "hello"}, "req2")
	var _sent: Dictionary = ParseSentJson(_ws.sentTexts[_ws.sentTexts.size() - 1])
	Check(_ws.sentTexts.size() == 1 and _sent.size() == 5 and int(_sent.get("v", 0)) == 1 and _sent.has("type") and _sent.has("seq") and _sent.has("reqId") and _sent.has("payload") and not _sent.has("token"), "SendEnvelope has five keys with v=1")
	Check(str(_sent.get("type", "")) == "chat" and str(_sent.get("reqId", "")) == "req2", "SendEnvelope keeps type and reqId")

	var _aCalls: Array = []
	var _bCalls: Array = []
	var _handlerA: Callable = func(_payload: Variant = null) -> void: _aCalls.append(_payload)
	var _handlerB: Callable = func(_payload: Variant = null) -> void: _bCalls.append(_payload)
	_ws.RegisterHandler("chat", _handlerA)
	_ws.RegisterHandler("chat", _handlerA)
	_ws.RegisterHandler("chat", _handlerB)
	_ws.SimulateMessage(JSON.stringify({"type": "chat", "payload": {"text": "hi"}}))
	Check(_aCalls.size() == 1 and _bCalls.size() == 1, "RegisterHandler dedups and routes to all handlers")
	_ws.UnregisterHandler("chat", _handlerA)
	_ws.SimulateMessage(JSON.stringify({"type": "chat", "payload": {"text": "again"}}))
	Check(_aCalls.size() == 1 and _bCalls.size() == 2, "UnregisterHandler removes only target handler")

	var _host: RoutingHost = RoutingHost.new()
	_host.ws = _ws
	_host.selfCallable = Callable(_host, "HandleSelf")
	var _afterCalls: Array = []
	_ws.RegisterHandler("selfRemove", _host.selfCallable)
	_ws.RegisterHandler("selfRemove", func(_payload: Variant = null) -> void: _afterCalls.append(_payload))
	_ws.SimulateMessage(JSON.stringify({"type": "selfRemove", "payload": {}}))
	Check(_host.calls == 1 and _afterCalls.size() == 1, "self-unregister inside callback is safe")
	_ws.SimulateMessage(JSON.stringify({"type": "selfRemove", "payload": {}}))
	Check(_host.calls == 1 and _afterCalls.size() == 2, "self-unregistered handler stops receiving")

	var _clearCalls: Array = []
	var _clearHandler: Callable = func(_payload: Variant = null) -> void: _clearCalls.append(_payload)
	_ws.RegisterHandler("alpha", _clearHandler)
	_ws.RegisterHandler("beta", _clearHandler)
	_ws.ClearHandlers("alpha")
	_ws.SimulateMessage(JSON.stringify({"type": "alpha", "payload": {}}))
	_ws.SimulateMessage(JSON.stringify({"type": "beta", "payload": {}}))
	Check(_clearCalls.size() == 1, "ClearHandlers(type) clears only that type")
	_ws.ClearHandlers()
	_ws.SimulateMessage(JSON.stringify({"type": "beta", "payload": {}}))
	Check(_clearCalls.size() == 1, "ClearHandlers clears all handlers")

	var _messageEvents: Array = []
	_ws.MessageReceived.connect(func(_message: Variant = null) -> void: _messageEvents.append(_message))
	var _beforeMessages: int = _messageEvents.size()
	_ws.SimulateMessage("{badJson")
	_ws.SimulateMessage(JSON.stringify({"payload": {"text": "noType"}}))
	Check(_messageEvents.size() == _beforeMessages + 2, "malformed messages still emit MessageReceived")

func TestNativeWsTransport() -> void:
	var _peer: FakeWebSocketPeer = FakeWebSocketPeer.new()
	var _ws: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	_ws.Configure(TEST_URL)
	_ws.token = "secret-tok"
	_ws.peerFactory = func() -> Variant: return _peer
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "native connect starts")
	Check(_peer.connectedUrl == TEST_URL, "native connect passes url")
	Check(_peer.handshake_headers.size() == 1 and _peer.handshake_headers[0] == "Authorization: Bearer secret-tok", "native token writes auth header")
	var _received: Array = []
	_ws.RegisterHandler("incoming", func(_env: Variant = null) -> void: _received.append(_env))
	_peer.incomingPackets.append(JSON.stringify({"type": "incoming", "payload": {"text": "hi"}}).to_utf8_buffer())
	_peer.readyState = WebSocketPeer.STATE_OPEN
	_ws.Poll(0.0)
	Check(_ws.state == "online", "native STATE_OPEN switches online")
	Check(_received.size() == 1 and _peer.incomingPackets.is_empty(), "native poll consumes queued packets")
	var _sendRes: Dictionary = _ws.SendEnvelope("chat", {"text": "hello"}, "req1")
	Check(bool(_sendRes.get("ok", false)) and _peer.sentTexts.size() == 1, "native SendEnvelope calls send_text")
	var _sent: Dictionary = ParseSentJson(str(_peer.sentTexts[0]))
	Check(str(_sent.get("type", "")) == "chat" and _sent.size() == 5 and int(_sent.get("v", 0)) == 1, "native sent envelope has five keys with v=1")

	var _peer2: FakeWebSocketPeer = FakeWebSocketPeer.new()
	var _ws2: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	_ws2.Configure(TEST_URL)
	_ws2.peerFactory = func() -> Variant: return _peer2
	var _res2: Dictionary = _ws2.ConnectSocket()
	Check(bool(_res2.get("ok", false)), "native connect for reentrant close")
	var _closed2: Array[String] = []
	_ws2.Closed.connect(func(reason: String) -> void: _closed2.append(reason))
	var _laterCalls: Array = []
	_ws2.RegisterHandler("closeNow", func(_env: Variant = null) -> void: _ws2.CloseSocket("callbackClose"))
	_ws2.RegisterHandler("afterClose", func(_env: Variant = null) -> void: _laterCalls.append(_env))
	_peer2.incomingPackets.append(JSON.stringify({"type": "closeNow", "payload": {}}).to_utf8_buffer())
	_peer2.incomingPackets.append(JSON.stringify({"type": "afterClose", "payload": {}}).to_utf8_buffer())
	_peer2.readyState = WebSocketPeer.STATE_OPEN
	_ws2.Poll(0.0)
	Check(_ws2.state == "closed" and _closed2.size() == 1 and _closed2[0] == "callbackClose", "native close inside callback is safe")
	Check(_laterCalls.is_empty(), "native stops consuming packets after close")
	_ws2.ClearHandlers()

	var _peer3: FakeWebSocketPeer = FakeWebSocketPeer.new()
	var _ws3: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	_ws3.Configure(TEST_URL)
	_ws3.peerFactory = func() -> Variant: return _peer3
	_ws3.ConnectSocket()
	_peer3.readyState = WebSocketPeer.STATE_OPEN
	_ws3.Poll(0.0)
	Check(_ws3.state == "online", "native online before peer close")
	var _closed3: Array[String] = []
	_ws3.Closed.connect(func(reason: String) -> void: _closed3.append(reason))
	_peer3.closeCode = 1006
	_peer3.closeReason = "networkDown"
	_peer3.readyState = WebSocketPeer.STATE_CLOSED
	_ws3.Poll(0.0)
	Check(_ws3.peer == null, "native STATE_CLOSED clears peer")
	Check(_ws3.state == "offline", "native STATE_CLOSED switches offline")
	Check(_ws3.reconnectPending, "native STATE_CLOSED schedules reconnect")
	Check(_closed3.size() == 1 and _closed3[0] == "networkDown", "native STATE_CLOSED emits Closed")
	_ws3.Poll(0.0)
	Check(_closed3.size() == 1, "native closed peer does not emit Closed again")

	var _peer4: FakeWebSocketPeer = FakeWebSocketPeer.new()
	_peer4.connectError = ERR_CANT_CONNECT
	var _ws4: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	_ws4.Configure(TEST_URL)
	_ws4.peerFactory = func() -> Variant: return _peer4
	var _res4: Dictionary = _ws4.ConnectSocket()
	Check(not bool(_res4.get("ok", true)) and str(_res4.get("error", "")) == "connectFailed", "native connect error returns connectFailed")
	Check(_ws4.peer == null, "native connect failure clears peer")

	var _ws5: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	_ws5.Configure(TEST_URL)
	_ws5.peerFactory = func() -> Variant: return null
	var _res5: Dictionary = _ws5.ConnectSocket()
	Check(not bool(_res5.get("ok", true)) and str(_res5.get("error", "")) == "peerUnavailable", "native null peer returns peerUnavailable")

	var _ws6: NATIVE_WS_SCRIPT = NATIVE_WS_SCRIPT.new()
	var _created: Variant = _ws6._CreatePeer()
	Check(_created is WebSocketPeer, "native default CreatePeer returns WebSocketPeer")
	_ws.ClearHandlers()

func TestMiniGameWsTransport() -> void:
	var _ttApi: FakeMiniGameApi = FakeMiniGameApi.new()
	var _ws: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_ws.Configure(TEST_URL, {"token": "mini-tok"})
	_ws.SetPreferredApi("tt")
	_ws.apiResolver = func(_apiName: String) -> Variant: return _ttApi if _apiName == "tt" else null
	_ws.objectFactory = func() -> Variant: return {}
	_ws.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	Check(_ws.preferredApi == "tt", "mini game tt preferredApi is tt")
	var _res: Dictionary = _ws.ConnectSocket()
	Check(bool(_res.get("ok", false)), "mini game tt connect returns ok")
	Check(_ws.ActiveApiName() == "tt" and _ws.ActiveCallbackCount() == 5, "mini game tt uses tt api with five callbacks")
	var _task: FakeMiniGameSocketTask = _ttApi.LastTask()
	Check(_task != null and _ttApi.connectOptions.size() == 1, "mini game tt calls connectSocket")
	var _connectOptions: Dictionary = _ttApi.connectOptions[0]
	Check(str(_connectOptions.get("url", "")) == TEST_URL, "mini game tt connect passes url")
	var _header: Dictionary = _connectOptions.get("header", {})
	Check(str(_header.get("Authorization", "")) == "Bearer mini-tok", "mini game tt token writes Authorization header")
	var _messages: Array = []
	_ws.MessageReceived.connect(func(_payload: Variant = null) -> void: _messages.append(_payload))
	_task.TriggerOpen()
	Check(_ws.state == "online", "mini game TriggerOpen switches online")
	_task.TriggerMessage({"data": JSON.stringify({"type": "chat", "payload": {"text": "one"}})})
	var _firstMessage: Variant = _messages[0] if _messages.size() == 1 else null
	Check(_firstMessage is Dictionary and str(_firstMessage.get("type", "")) == "chat", "mini game TriggerMessage accepts Dictionary data")
	_task.TriggerMessage(JSON.stringify({"type": "chat", "payload": {"text": "two"}}))
	var _secondMessage: Variant = _messages[1] if _messages.size() == 2 else null
	Check(_secondMessage is Dictionary and str(_secondMessage.get("type", "")) == "chat", "mini game TriggerMessage accepts String")
	var _sendRes: Dictionary = _ws.SendEnvelope("chat", {"text": "hi"}, "req1")
	Check(bool(_sendRes.get("ok", false)) and _task.sentOptions.size() == 1, "mini game SendEnvelope calls task.send")
	var _sendOptions: Dictionary = _task.sentOptions[0]
	var _sentEnvelope: Dictionary = ParseSentJson(str(_sendOptions.get("data", "")))
	Check(str(_sentEnvelope.get("type", "")) == "chat" and _sentEnvelope.size() == 5 and int(_sentEnvelope.get("v", 0)) == 1, "mini game sent envelope has five keys with v=1")
	Check(_sendOptions.get("fail") != null and _ws.ActiveCallbackCount() == 5, "mini game send attaches reusable fail callback without leaking")
	_ws.SendEnvelope("chat", {"text": "hi2"}, "req2")
	Check(_ws.ActiveCallbackCount() == 5, "mini game repeated send keeps callback count at five")
	var _oversized: String = "x".repeat(MINIGAME_WS_SCRIPT.MAX_INBOUND_BYTES + 16)
	var _wsSizeTest: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	var _sizeApi: FakeMiniGameApi = FakeMiniGameApi.new()
	_wsSizeTest.Configure(TEST_URL)
	_wsSizeTest.SetPreferredApi("tt")
	_wsSizeTest.apiResolver = func(_apiName: String) -> Variant: return _sizeApi if _apiName == "tt" else null
	_wsSizeTest.objectFactory = func() -> Variant: return {}
	_wsSizeTest.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	_wsSizeTest.ConnectSocket()
	var _sizeTask: FakeMiniGameSocketTask = _sizeApi.LastTask()
	_sizeTask.TriggerOpen()
	var _sizeClosed: Array[String] = []
	_wsSizeTest.Closed.connect(func(reason: String) -> void: _sizeClosed.append(reason))
	_sizeTask.TriggerMessage(_oversized)
	Check(_sizeClosed.size() == 1 and _sizeClosed[0] == "messageTooBig" and _wsSizeTest.ActiveCallbackCount() == 0, "mini game oversized inbound closes with messageTooBig")
	var _wsFailTest: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	var _failApi: FakeMiniGameApi = FakeMiniGameApi.new()
	_wsFailTest.Configure(TEST_URL)
	_wsFailTest.SetPreferredApi("tt")
	_wsFailTest.apiResolver = func(_apiName: String) -> Variant: return _failApi if _apiName == "tt" else null
	_wsFailTest.objectFactory = func() -> Variant: return {}
	_wsFailTest.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	_wsFailTest.ConnectSocket()
	var _failTask: FakeMiniGameSocketTask = _failApi.LastTask()
	_failTask.TriggerOpen()
	var _failClosed: Array[String] = []
	_wsFailTest.Closed.connect(func(reason: String) -> void: _failClosed.append(reason))
	_wsFailTest.SendEnvelope("chat", {"text": "failTest"}, "reqFail")
	var _failCb: Variant = _failTask.sentOptions[0].get("fail")
	Check(_failCb is Callable and _failCb.is_valid(), "mini game send fail callback is callable")
	if _failCb is Callable and _failCb.is_valid():
		_failCb.call([{"errMsg": "sendErr"}])
	Check(_failClosed.size() == 1 and _failClosed[0] == "sendErr", "mini game send fail callback triggers close")
	var _closedReasons: Array[String] = []
	_ws.Closed.connect(func(reason: String) -> void: _closedReasons.append(reason))
	_ws.CloseSocket("manualClose")
	Check(_ws.state == "closed" and _closedReasons.size() == 1 and _closedReasons[0] == "manualClose", "mini game manual close emits Closed")
	Check(_task.closeOptions.size() == 1, "mini game CloseSocket calls task.close")
	var _closeOptions: Dictionary = _task.closeOptions[0]
	Check(int(_closeOptions.get("code", 0)) == 1000 and str(_closeOptions.get("reason", "")) == "manualClose", "mini game close passes code and reason")
	Check(_ws.ActiveCallbackCount() == 0, "mini game manual close clears ActiveCallbackCount")

	var _wxApi: FakeMiniGameApi = FakeMiniGameApi.new()
	var _wsWx: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_wsWx.Configure(TEST_URL)
	_wsWx.SetPreferredApi("wx")
	_wsWx.apiResolver = func(_apiName: String) -> Variant: return _wxApi if _apiName == "wx" else null
	_wsWx.objectFactory = func() -> Variant: return {}
	_wsWx.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	var _wxRes: Dictionary = _wsWx.ConnectSocket()
	Check(bool(_wxRes.get("ok", false)) and _wsWx.preferredApi == "wx" and _wsWx.ActiveApiName() == "wx", "mini game wx preference uses wx api")
	Check(_wsWx.ActiveCallbackCount() == 5, "mini game wx registers five callbacks")

	var _autoApi: FakeMiniGameApi = FakeMiniGameApi.new()
	var _wsAuto: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_wsAuto.Configure(TEST_URL)
	_wsAuto.SetPreferredApi("auto")
	_wsAuto.apiResolver = func(_apiName: String) -> Variant: return _autoApi if _apiName == "wx" else null
	_wsAuto.objectFactory = func() -> Variant: return {}
	_wsAuto.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	var _autoRes: Dictionary = _wsAuto.ConnectSocket()
	Check(bool(_autoRes.get("ok", false)) and _wsAuto.preferredApi == "auto" and _wsAuto.ActiveApiName() == "wx", "mini game auto falls back to wx")
	Check(_wsAuto.ActiveCallbackCount() == 5, "mini game auto fallback registers five callbacks")

	var _wsNone: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_wsNone.Configure(TEST_URL)
	_wsNone.SetPreferredApi("auto")
	_wsNone.apiResolver = func(_apiName: String) -> Variant: return null
	_wsNone.objectFactory = func() -> Variant: return {}
	_wsNone.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	var _noneRes: Dictionary = _wsNone.ConnectSocket()
	Check(not bool(_noneRes.get("ok", true)) and str(_noneRes.get("error", "")) == "miniGameWsUnavailable", "mini game missing api returns miniGameWsUnavailable")
	Check(_wsNone.ActiveApiName() == "" and _wsNone.ActiveCallbackCount() == 0, "mini game missing api leaves no active callbacks")

	var _isoApi: FakeMiniGameApi = FakeMiniGameApi.new()
	var _wsIso: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_wsIso.Configure(TEST_URL)
	_wsIso.SetPreferredApi("tt")
	_wsIso.apiResolver = func(_apiName: String) -> Variant: return _isoApi if _apiName == "tt" else null
	_wsIso.objectFactory = func() -> Variant: return {}
	_wsIso.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	var _isoRes: Dictionary = _wsIso.ConnectSocket()
	Check(bool(_isoRes.get("ok", false)), "mini game isolation connect returns ok")
	var _taskOld: FakeMiniGameSocketTask = _isoApi.LastTask()
	_taskOld.TriggerOpen()
	Check(_wsIso.state == "online", "mini game isolation session online")
	var _isoClosed: Array[String] = []
	_wsIso.Closed.connect(func(reason: String) -> void: _isoClosed.append(reason))
	var _isoMessages: Array = []
	_wsIso.MessageReceived.connect(func(_payload: Variant = null) -> void: _isoMessages.append(_payload))
	_taskOld.TriggerError({"errMsg": "netErr"})
	_taskOld.TriggerClose({"code": 1006, "reason": "late"})
	Check(_wsIso.ActiveCallbackCount() == 0, "mini game error cleanup clears ActiveCallbackCount")
	Check(_isoClosed.size() == 1 and _isoClosed[0] == "netErr", "mini game late close after error emits Closed once")
	_wsIso.Poll(1)
	Check(_wsIso.state == "connecting" and _isoApi.tasks.size() == 2 and _wsIso.ActiveCallbackCount() == 5, "mini game reconnect creates new task with five callbacks")
	var _taskNew: FakeMiniGameSocketTask = _isoApi.LastTask()
	_taskNew.TriggerOpen()
	Check(_wsIso.state == "online" and _taskNew != _taskOld, "mini game reconnect task opens online")
	var _msgCountBefore: int = _isoMessages.size()
	_taskOld.TriggerMessage(JSON.stringify({"type": "chat", "payload": {"text": "stale"}}))
	_taskOld.TriggerClose({"code": 1006, "reason": "staleClose"})
	Check(_isoMessages.size() == _msgCountBefore and _isoClosed.size() == 1, "mini game old task message and close are ignored")
	Check(_wsIso.ActiveCallbackCount() == 5, "mini game old task does not clear new callbacks")

	var _leakApi: FakeMiniGameApi = FakeMiniGameApi.new()
	var _weak: WeakRef = _CreateUnclosedMiniGameWeakRef(_leakApi)
	Check(_weak.get_ref() == null, "mini game unclosed transport is freed without cycle")
	var _orphanTask: FakeMiniGameSocketTask = _leakApi.LastTask()
	Check(_orphanTask != null, "mini game unclosed transport created task")
	if _orphanTask != null:
		_orphanTask.TriggerOpen()
		_orphanTask.TriggerMessage(JSON.stringify({"type": "chat", "payload": {}}))
		_orphanTask.TriggerError({"errMsg": "late"})
		_orphanTask.TriggerClose({"code": 1006, "reason": "late"})
	Check(true, "mini game orphan task callbacks are safe after release")

func _CreateUnclosedMiniGameWeakRef(api: FakeMiniGameApi) -> WeakRef:
	var _mini: MINIGAME_WS_SCRIPT = MINIGAME_WS_SCRIPT.new()
	_mini.Configure(TEST_URL)
	_mini.SetPreferredApi("tt")
	_mini.apiResolver = func(_apiName: String) -> Variant: return api
	_mini.objectFactory = func() -> Variant: return {}
	_mini.callbackFactory = func(_fn: Callable) -> Callable: return _fn
	_mini.ConnectSocket()
	Check(int(_mini.ActiveCallbackCount()) == 5, "mini game unclosed transport holds five callbacks")
	return weakref(_mini)

func TestPlatformMatrix() -> void:
	Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind({"platform": "douyin", "hasTtSocket": true, "forceNull": true}) == "null", "forceNull resolves null")
	var _forceNull: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform({"platform": "douyin", "hasTtSocket": true, "forceNull": true})
	Check(_forceNull is NULL_WS_SCRIPT, "forceNull creates NullWsTransport")
	Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind({"platform": "android", "enabled": false, "hasTtSocket": true}) == "null", "enabled false resolves null")
	var _disabled: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform({"platform": "android", "enabled": false, "hasTtSocket": true})
	Check(_disabled is NULL_WS_SCRIPT, "enabled false creates NullWsTransport")

	for _platform in ["douyin", "tiktok"]:
		var _context: Dictionary = {"platform": _platform, "hasTtSocket": true, "hasWxSocket": false, "isWeb": false}
		Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind(_context) == "minigame_tt", "tt socket resolves minigame_tt")
		var _mini: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_context)
		Check(_mini is MINIGAME_WS_SCRIPT and str(_mini.get("preferredApi")) == "tt", "tt socket creates mini game tt transport")
	var _douyinContext: Dictionary = {"platform": "douyin", "hasTtSocket": false, "hasWxSocket": true, "isWeb": false}
	Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind(_douyinContext) == "native", "douyin without tt on non web resolves native")
	var _douyinNative: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_douyinContext)
	Check(_douyinNative is NATIVE_WS_SCRIPT, "douyin without tt on non web creates NativeWsTransport")
	var _wechatContext: Dictionary = {"platform": "wechat", "hasTtSocket": false, "hasWxSocket": true, "isWeb": true}
	Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind(_wechatContext) == "minigame_wx", "wechat wx socket resolves minigame_wx")
	var _wechatMini: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_wechatContext)
	Check(_wechatMini is MINIGAME_WS_SCRIPT and str(_wechatMini.get("preferredApi")) == "wx", "wechat wx socket creates mini game wx transport")
	var _wechatNativeContext: Dictionary = {"platform": "wechat", "hasTtSocket": false, "hasWxSocket": false, "isWeb": false}
	Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind(_wechatNativeContext) == "native", "wechat without wx resolves native")
	var _wechatNative: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_wechatNativeContext)
	Check(_wechatNative is NATIVE_WS_SCRIPT, "wechat without wx creates NativeWsTransport")

	for _plainPlatform in ["desktop", "android", "ios", "taptap", "web"]:
		var _nativeContext: Dictionary = {"platform": _plainPlatform, "hasTtSocket": false, "hasWxSocket": false, "isWeb": _plainPlatform == "web"}
		Check(WS_TRANSPORT_SCRIPT.ResolveTransportKind(_nativeContext) == "native", "no mini game api resolves native")
		var _nativeTransport: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_nativeContext)
		Check(_nativeTransport is NATIVE_WS_SCRIPT, "no mini game api creates NativeWsTransport")

	var _configureContext: Dictionary = {"platform": "desktop", "hasTtSocket": false, "hasWxSocket": false, "isWeb": false, "wsUrl": TEST_URL, "options": {"token": "matrix-tok"}}
	var _configured: WS_TRANSPORT_SCRIPT = WS_TRANSPORT_SCRIPT.CreateForPlatform(_configureContext)
	Check(_configured is NATIVE_WS_SCRIPT, "configured platform creates NativeWsTransport")
	Check(_configured.url == TEST_URL and _configured.token == "matrix-tok", "CreateForPlatform auto configures url and options")
	Check(_configured.state == "offline", "created transport stays offline")
#endregion

class FakeRawWs extends "res://Assets/Scripts/Net/WsTransport.gd":
	var openUrls: Array[String] = []
	var sentTexts: Array[String] = []
	var closeReasons: Array[String] = []
	var failNextOpen := false

	func _IsRealTransport() -> bool:
		return true

	func _OpenRawSocket(connectUrl: String) -> Dictionary:
		openUrls.append(connectUrl)
		if failNextOpen:
			failNextOpen = false
			return {"ok": false, "error": "connectFailed"}
		return {"ok": true}

	func _SendRawText(text: String) -> Dictionary:
		sentTexts.append(text)
		return {"ok": true}

	func _CloseRawSocket(reason: String) -> void:
		closeReasons.append(reason)

	func SimulateOpen() -> void:
		_HandleRawOpen()

	func SimulateMessage(rawText: String) -> void:
		_HandleRawMessage(rawText)

	func SimulateClose(reason: String, code: int = 1000) -> void:
		_HandleRawClose(reason, code)

class RoutingHost extends RefCounted:
	var ws: FakeRawWs
	var calls := 0
	var selfCallable: Callable

	func HandleSelf(_payload: Variant = null) -> void:
		calls += 1
		ws.UnregisterHandler("selfRemove", selfCallable)

class FakeWebSocketPeer extends RefCounted:
	var handshake_headers: PackedStringArray = PackedStringArray()
	var connectedUrl: String = ""
	var readyState: int = WebSocketPeer.STATE_CONNECTING
	var incomingPackets: Array = []
	var sentTexts: Array = []
	var closeCode: int = 1000
	var closeReason: String = ""
	var connectError: int = OK
	var pollCount: int = 0

	func connect_to_url(url: String, _tls: Variant = null) -> int:
		connectedUrl = url
		return connectError

	func poll() -> void:
		pollCount += 1

	func get_ready_state() -> int:
		return readyState

	func get_available_packet_count() -> int:
		return incomingPackets.size()

	func get_packet() -> PackedByteArray:
		if incomingPackets.is_empty():
			return PackedByteArray()
		var _packet: PackedByteArray = incomingPackets.pop_front()
		return _packet

	func send_text(text: String) -> int:
		sentTexts.append(text)
		return OK

	func close(code: int = 1000, reason: String = "") -> void:
		closeCode = code
		closeReason = reason

	func get_close_code() -> int:
		return closeCode

	func get_close_reason() -> String:
		return closeReason

class FakeMiniGameSocketTask extends RefCounted:
	var openCallback: Callable = Callable()
	var messageCallback: Callable = Callable()
	var closeCallback: Callable = Callable()
	var errorCallback: Callable = Callable()
	var sentOptions: Array = []
	var closeOptions: Array = []

	func onOpen(callback: Callable) -> void:
		openCallback = callback

	func onMessage(callback: Callable) -> void:
		messageCallback = callback

	func onClose(callback: Callable) -> void:
		closeCallback = callback

	func onError(callback: Callable) -> void:
		errorCallback = callback

	func send(options: Dictionary) -> void:
		sentOptions.append(options.duplicate(true))

	func close(options: Dictionary) -> void:
		closeOptions.append(options.duplicate(true))

	func TriggerOpen() -> void:
		if openCallback.is_valid():
			openCallback.call([])

	func TriggerMessage(payload: Variant) -> void:
		if messageCallback.is_valid():
			messageCallback.call([payload])

	func TriggerError(payload: Dictionary) -> void:
		if errorCallback.is_valid():
			errorCallback.call([payload])

	func TriggerClose(payload: Dictionary) -> void:
		if closeCallback.is_valid():
			closeCallback.call([payload])

class FakeMiniGameApi extends RefCounted:
	var connectOptions: Array = []
	var tasks: Array = []

	func connectSocket(options: Dictionary) -> FakeMiniGameSocketTask:
		connectOptions.append(options.duplicate(true))
		var _task: FakeMiniGameSocketTask = FakeMiniGameSocketTask.new()
		tasks.append(_task)
		return _task

	func LastTask() -> FakeMiniGameSocketTask:
		if tasks.is_empty():
			return null
		var _task: FakeMiniGameSocketTask = tasks[tasks.size() - 1]
		return _task
