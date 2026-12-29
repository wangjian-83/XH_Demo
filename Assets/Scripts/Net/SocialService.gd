extends Node

## 社交服务（聊天，排行，邮箱，广播）。
## 这几个功能现在默认全部关闭。关闭时接口直接返回 disabled，不连接服务器，也不发包。
## 长连接走 WsTransport，wsUrl 为空时不连。广播只收服务器推来的消息，客户端没有发送入口。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")
const WS_TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/WsTransport.gd")
const NULL_WS_SCRIPT := preload("res://Assets/Scripts/Net/NullWsTransport.gd")
const MAX_LOCAL_HISTORY := 100

# 宿主节点引用，用来读资源和热更开关。
var kernel: Node = null
# 聊天开关。
var chatEnabled := false
# 排行开关。
var rankEnabled := false
# 邮箱开关。
var mailEnabled := false
# 在线成就开关。
var achievementOnline := false
# 当前订阅的聊天频道，-1 表示没订阅。
var channel := -1
# 长连接地址，空表示不连 .
var wsUrl: String = ""
# 长连接传输对象，没装配时为 null .
var wsTransport: WsTransport = null
# 各频道最近消息缓存，key 是频道号字符串 .
var chatHistoryByChannel: Dictionary = {}
# 频道列表缓存 .
var channelsCache: Array = []
# 请求号自增计数 .
var reqSeq: int = 0
# 是否正在处理 token 过期刷新 .
var authRefreshing: bool = false
# 当前连接是否已派发过被踢通知（避免 envelope 与 close(4001) 双发） .
var kickedNotified: bool = false
# 前台恢复事件订阅句柄 .
var appResumedHandle: int = -1
# 登录拉档完成事件订阅句柄 .
var playerLoadedHandle: int = -1
# UI 主题订阅句柄（避免重复订阅与泄漏） .
var uiTopicsBound: bool = false


## 保存引用，读取功能开关。gameConfig 传整份 game.json。
## 开关先读 AssetGateway 的 data/featureFlags.json（可以热更），读不到再读 gameConfig
## （顶层或 network 节点都认，没有就按 false）。
func Setup(kernelRef: Node, gameConfig: Dictionary, wsTransportOverride: Variant = null) -> void:
	kernel = kernelRef
	chatEnabled = ResolveFlag(gameConfig, "chatEnabled")
	rankEnabled = ResolveFlag(gameConfig, "rankEnabled")
	mailEnabled = ResolveFlag(gameConfig, "mailEnabled")
	achievementOnline = ResolveFlag(gameConfig, "achievementOnline")
	# wsUrl 先读 network.wsUrl，空再读顶层 .
	var _wsRaw: Variant = null
	var _network: Variant = gameConfig.get("network", null)
	if _network is Dictionary:
		_wsRaw = (_network as Dictionary).get("wsUrl", null)
	if _wsRaw == null or str(_wsRaw).strip_edges().is_empty():
		_wsRaw = gameConfig.get("wsUrl", null)
	wsUrl = str(_wsRaw).strip_edges() if _wsRaw != null else ""
	_DetachWsTransport()
	_UnsubscribeAppResumed()
	_UnsubscribePlayerLoaded()
	UnsubscribeUiTopics()
	if chatEnabled and (wsTransportOverride != null or not wsUrl.is_empty()):
		if wsTransportOverride != null:
			wsTransport = wsTransportOverride as WsTransport
		else:
			var _platName: String = ""
			if kernelRef != null:
				var _plat: Variant = kernelRef.get("Platform")
				if _plat is Object and (_plat as Object).has_method("PlatformName"):
					_platName = str((_plat as Object).call("PlatformName")).strip_edges()
			wsTransport = WS_TRANSPORT_SCRIPT.CreateForPlatform({
				"wsUrl": wsUrl,
				"platform": _platName,
				"options": {"authInFirstFrame": true},
			})
		_BindWsTransport()
	_SubscribeAppResumed()
	_SubscribePlayerLoaded()
	SubscribeUiTopics()
	set_process(_HasRealWs())


func _process(delta: float) -> void:
	if not _HasRealWs():
		return
	wsTransport.Poll(delta)


func _exit_tree() -> void:
	_UnsubscribeAppResumed()
	_UnsubscribePlayerLoaded()
	UnsubscribeUiTopics()
	_DetachWsTransport()


# 订阅聊天 UI 请求主题（打开面板才进线、关闭即退订、发送优先走真 WS） .
func SubscribeUiTopics() -> void:
	if uiTopicsBound or kernel == null:
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("Subscribe"):
		(_events as Object).call("Subscribe", Topics.CHAT_UI_PANEL_TOGGLED, OnChatUiPanelToggled, 0, false, self)
		(_events as Object).call("Subscribe", Topics.CHAT_UI_SEND_REQUEST, OnChatUiSendRequest, 0, false, self)
		(_events as Object).call("Subscribe", Topics.CHAT_UI_SWITCH_LINE, OnChatUiSwitchLine, 0, false, self)
		uiTopicsBound = true


# 对称退订聊天 UI 请求主题 .
func UnsubscribeUiTopics() -> void:
	if not uiTopicsBound or kernel == null:
		uiTopicsBound = false
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("UnsubscribeOwner"):
		(_events as Object).call("UnsubscribeOwner", self)
	uiTopicsBound = false


func OnChatUiPanelToggled(payload: Variant = null) -> void:
	if not chatEnabled or not (payload is Dictionary):
		return
	if bool((payload as Dictionary).get("open", false)):
		ChatSubscribeAuto()
	else:
		ChatUnsubscribe()


func OnChatUiSendRequest(payload: Variant = null) -> void:
	if not chatEnabled or not _HasRealWs() or not (payload is Dictionary):
		return
	var _req: Dictionary = payload
	if str(_req.get("channel", "world")) != "world":
		return
	var _text: String = str(_req.get("text", "")).strip_edges()
	if _text.is_empty():
		return
	if not wsTransport.IsOpen():
		ChatSubscribeAuto()
	var _res: Dictionary = ChatSend(_text)
	if bool(_res.get("ok", false)):
		_req["handled"] = true
	else:
		_req["error"] = str(_res.get("error", ""))


func OnChatUiSwitchLine(payload: Variant = null) -> void:
	if not chatEnabled or not (payload is Dictionary):
		return
	var _cid: int = int((payload as Dictionary).get("channelId", 0))
	if _cid > 0:
		ChatSubscribe(_cid)


func _SubscribeAppResumed() -> void:
	if appResumedHandle >= 0 or kernel == null:
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("Subscribe"):
		appResumedHandle = int((_events as Object).call("Subscribe", Topics.APP_RESUMED, _OnAppResumed, 0, false, self))


func _UnsubscribeAppResumed() -> void:
	if appResumedHandle < 0 or kernel == null:
		appResumedHandle = -1
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("Unsubscribe"):
		(_events as Object).call("Unsubscribe", Topics.APP_RESUMED, appResumedHandle)
	appResumedHandle = -1


func _OnAppResumed(_payload: Variant = null) -> void:
	if not chatEnabled or not _HasRealWs() or authRefreshing:
		return
	if wsTransport.State() == WsTransport.STATE_OFFLINE:
		wsTransport.ResetBackoffAndReconnect()


# 订阅登录拉档完成事件, 登录后立刻建会话长连接 .
func _SubscribePlayerLoaded() -> void:
	if playerLoadedHandle >= 0 or kernel == null:
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("Subscribe"):
		playerLoadedHandle = int((_events as Object).call("Subscribe", Topics.PLAYER_LOADED, _OnPlayerLoaded, 0, false, self))


# 对称退订登录拉档完成事件 .
func _UnsubscribePlayerLoaded() -> void:
	if playerLoadedHandle < 0 or kernel == null:
		playerLoadedHandle = -1
		return
	var _events: Variant = kernel.get("Events")
	if _events is Object and (_events as Object).has_method("Unsubscribe"):
		(_events as Object).call("Unsubscribe", Topics.PLAYER_LOADED, playerLoadedHandle)
	playerLoadedHandle = -1


# 登录拉档完成后按当前令牌建会话长连接, 只鉴权不订阅频道, 让新设备登录能立刻顶掉旧设备 .
func _OnPlayerLoaded(_payload: Variant = null) -> void:
	if not chatEnabled or not _HasRealWs():
		return
	var _tok := ResolveAuthToken()
	if _tok.is_empty():
		return
	if wsTransport.GetToken() != _tok:
		# 新登录或换号: 断开旧连接并清掉上一会话订阅, 防止重连后幽灵进线 .
		if wsTransport.State() == WsTransport.STATE_ONLINE or wsTransport.State() == WsTransport.STATE_CONNECTING:
			wsTransport.CloseSocket("accountSwitch")
		wsTransport.ClearSubscriptions()
		channel = -1
		wsTransport.SetToken(_tok)
	if wsTransport.State() == WsTransport.STATE_ONLINE or wsTransport.State() == WsTransport.STATE_CONNECTING:
		return
	wsTransport.ConnectSocket()


# 真连接才轮询，空实现和未装配都跳过 .
func _HasRealWs() -> bool:
	return wsTransport != null and not (wsTransport is NULL_WS_SCRIPT)


# 下一个请求号 .
func _NextReqId() -> String:
	reqSeq += 1
	return "req%d" % reqSeq


# 所有对外事件统一走宿主节点的事件总线 .
func _Dispatch(topic: StringName, payload: Dictionary) -> void:
	if kernel == null:
		return
	var _events: Variant = kernel.get("Events")
	if not (_events is Object):
		return
	if not (_events as Object).has_method("Dispatch"):
		return
	(_events as Object).call("Dispatch", topic, payload)


# 关闭后停轮询，重连前不空转，同时把状态转给上层 .
func _OnWsStateChanged(nextState: String) -> void:
	if nextState == WsTransport.STATE_ONLINE:
		kickedNotified = false
	set_process(_HasRealWs() and nextState != WsTransport.STATE_CLOSED)
	_Dispatch(Topics.CHAT_STATE_CHANGED, {"state": nextState})


# 被服务端踢下线（4001 replaced）：发系统通知，不重连 .
func _OnWsKicked(reason: String) -> void:
	if kickedNotified:
		return
	kickedNotified = true
	_Dispatch(Topics.CHAT_SYSTEM_NOTICE, {
		"type": "system.kicked",
		"reason": reason,
		"payload": {"reason": reason},
	})


# 令牌过期（4401 authExpired）：仅首次尝试刷新 token 后 SetToken 重连；二次 4401 立即停机并派发终态通知。
func _OnWsAuthExpired(reason: String) -> void:
	if authRefreshing or not _HasRealWs():
		return
	if not wsTransport.IsAwaitingAuthRefresh():
		StopAfterAuthFailure(reason, "authExpired", true)
		return
	var _account: Variant = _ResolveAccountService()
	if _account == null or not (_account as Object).has_method("Login"):
		StopAfterAuthFailure(reason, "accountUnavailable", true)
		return
	if (_account as Object).has_method("CanSilentRelogin") and not bool((_account as Object).call("CanSilentRelogin")):
		StopAfterAuthFailure(reason, "authExpired", true)
		return
	authRefreshing = true
	var _res: Variant = await (_account as Object).call("Login")
	authRefreshing = false
	if not _HasRealWs():
		return
	if _res is Dictionary and bool((_res as Dictionary).get("ok", false)):
		var _newToken: String = str((_res as Dictionary).get("token", ""))
		if not _newToken.is_empty():
			wsTransport.SetToken(_newToken)
			return
	var _err: String = str((_res as Dictionary).get("error", "authExpired")) if _res is Dictionary else "authExpired"
	StopAfterAuthFailure(reason, _err, true)


func StopAfterAuthFailure(reason: String, errorCode: String, terminal: bool = true) -> void:
	if wsTransport != null:
		wsTransport.CloseSocket("authExpired")
	_Dispatch(Topics.CHAT_SYSTEM_NOTICE, {
		"type": "auth.expired",
		"reason": reason,
		"terminal": terminal,
		"payload": {"ok": false, "error": errorCode},
	})


func _ResolveAccountService() -> Variant:
	if kernel == null:
		return null
	var _services: Variant = kernel.get("Services")
	if _services is Object and (_services as Object).has_method("Has") and bool((_services as Object).call("Has", ConstDefine.SERVICE_ACCOUNT)):
		return (_services as Object).call("Require", ConstDefine.SERVICE_ACCOUNT)
	return kernel.get("Account")


# 挂传输信号并注册消息处理器 .
func _BindWsTransport() -> void:
	if wsTransport == null:
		return
	if not wsTransport.StateChanged.is_connected(_OnWsStateChanged):
		wsTransport.StateChanged.connect(_OnWsStateChanged)
	if not wsTransport.Kicked.is_connected(_OnWsKicked):
		wsTransport.Kicked.connect(_OnWsKicked)
	if not wsTransport.AuthExpired.is_connected(_OnWsAuthExpired):
		wsTransport.AuthExpired.connect(_OnWsAuthExpired)
	wsTransport.RegisterHandler("ws.welcome", _OnWsWelcome)
	wsTransport.RegisterHandler("chat.batch", _OnChatBatch)
	wsTransport.RegisterHandler("chat.sendAck", _OnChatSendAck)
	wsTransport.RegisterHandler("chat.subscribed", _OnChatSubscribed)
	wsTransport.RegisterHandler("chat.unsubscribed", _OnChatUnsubscribed)
	wsTransport.RegisterHandler("chat.channels", _OnChatChannels)
	wsTransport.RegisterHandler("chat.history", _OnChatHistory)
	wsTransport.RegisterHandler("system.kicked", _OnSystemKicked)


# 断信号并关掉旧连接 .
func _DetachWsTransport() -> void:
	if wsTransport != null:
		wsTransport.ClearHandlers()
		if wsTransport.StateChanged.is_connected(_OnWsStateChanged):
			wsTransport.StateChanged.disconnect(_OnWsStateChanged)
		if wsTransport.Kicked.is_connected(_OnWsKicked):
			wsTransport.Kicked.disconnect(_OnWsKicked)
		if wsTransport.AuthExpired.is_connected(_OnWsAuthExpired):
			wsTransport.AuthExpired.disconnect(_OnWsAuthExpired)
		wsTransport.CloseSocket("detach")
		wsTransport = null
	authRefreshing = false
	kickedNotified = false
	set_process(false)


# 取信封里的 payload 节点 .
func _PayloadOf(env: Dictionary) -> Dictionary:
	var _raw: Variant = env.get("payload", {})
	if _raw is Dictionary:
		return _raw
	return {}


# 取 payload 里的数组字段 .
func _ArrayOf(payload: Dictionary, key: String) -> Array:
	var _raw: Variant = payload.get(key, [])
	if _raw is Array:
		return _raw
	return []


# 追加频道历史并只留最近 MAX_LOCAL_HISTORY 条 .
func _AppendChannelHistory(channelId: int, messages: Array) -> Array:
	var _key: String = str(channelId)
	var _raw: Variant = chatHistoryByChannel.get(_key, null)
	var _list: Array = []
	if _raw is Array:
		_list = _raw
	for _item in messages:
		_list.append(_item)
	if _list.size() > MAX_LOCAL_HISTORY:
		_list = _list.slice(_list.size() - MAX_LOCAL_HISTORY)
	chatHistoryByChannel[_key] = _list
	return _list


# 覆写频道历史缓存并裁剪长度 .
func _SetChannelHistory(channelId: int, messages: Array) -> Array:
	var _list: Array = messages.duplicate()
	if _list.size() > MAX_LOCAL_HISTORY:
		_list = _list.slice(_list.size() - MAX_LOCAL_HISTORY)
	chatHistoryByChannel[str(channelId)] = _list
	return _list


# 握手完成，记下当前频道（默认不自动进线时 channelId 为 null，保留 -1）.
func _OnWsWelcome(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	if _payload.has("channelId"):
		var _rawCid: Variant = _payload.get("channelId", null)
		channel = -1 if _rawCid == null else int(_rawCid)
	_Dispatch(Topics.CHAT_CHANNEL_CHANGED, {
		"ok": bool(_payload.get("ok", true)),
		"channelId": channel,
		"channel": _payload.get("channel", null),
		"online": int(_payload.get("online", 0)),
		"capacity": int(_payload.get("capacity", 0)),
		"error": str(_payload.get("error", "")),
	})


# 批量聊天消息 .
func _OnChatBatch(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	var _cid: int = int(_payload.get("channelId", channel))
	var _msgs: Array = _ArrayOf(_payload, "messages")
	_AppendChannelHistory(_cid, _msgs)
	_Dispatch(Topics.CHAT_MESSAGE_RECEIVED, {"channelId": _cid, "messages": _msgs})


# 聊天发送回执，带上请求号 .
func _OnChatSendAck(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	var _merged: Dictionary = _payload.duplicate()
	_merged["reqId"] = env.get("reqId", "")
	_Dispatch(Topics.CHAT_SEND_ACK, _merged)


# 订阅成功回执 .
func _OnChatSubscribed(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	var _cid: int = int(_payload.get("channelId", channel))
	if bool(_payload.get("ok", false)):
		channel = _cid
	if _payload.has("history") and _payload.get("history", null) is Array:
		var _hist: Array = _SetChannelHistory(_cid, _payload.get("history", []))
		_Dispatch(Topics.CHAT_HISTORY_UPDATED, {"channelId": _cid, "messages": _hist})
	_Dispatch(Topics.CHAT_CHANNEL_CHANGED, {
		"ok": bool(_payload.get("ok", false)),
		"channelId": channel,
		"channel": _payload.get("channel", null),
		"online": int(_payload.get("online", 0)),
		"capacity": int(_payload.get("capacity", 0)),
		"error": str(_payload.get("error", "")),
	})


# 取消订阅回执 .
func _OnChatUnsubscribed(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	channel = -1
	_Dispatch(Topics.CHAT_CHANNEL_CHANGED, {
		"ok": bool(_payload.get("ok", true)),
		"channelId": channel,
		"channel": _payload.get("channel", null),
		"online": int(_payload.get("online", 0)),
		"capacity": int(_payload.get("capacity", 0)),
		"error": str(_payload.get("error", "")),
	})


# 频道列表 .
func _OnChatChannels(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	channelsCache = _ArrayOf(_payload, "channels")
	_Dispatch(Topics.CHAT_CHANNELS_UPDATED, {
		"currentChannelId": int(_payload.get("currentChannelId", channel)),
		"channels": channelsCache,
	})


# 频道历史消息 .
func _OnChatHistory(env: Dictionary) -> void:
	var _payload: Dictionary = _PayloadOf(env)
	var _cid: int = int(_payload.get("channelId", channel))
	var _msgs: Array = _ArrayOf(_payload, "messages")
	var _hist: Array = _SetChannelHistory(_cid, _msgs)
	_Dispatch(Topics.CHAT_HISTORY_UPDATED, {"channelId": _cid, "messages": _hist})


# 被系统踢下线 .
func _OnSystemKicked(env: Dictionary) -> void:
	if kickedNotified:
		return
	kickedNotified = true
	var _payload: Dictionary = _PayloadOf(env)
	_Dispatch(Topics.CHAT_SYSTEM_NOTICE, {
		"type": str(env.get("type", "system.kicked")),
		"reason": str(_payload.get("reason", "")),
		"payload": _payload,
	})


# 查某个功能开关是否打开。
func IsEnabled(feature: String) -> bool:
	# 按名字匹配开关，不认识的按关闭处理。
	match feature:
		"chat":
			return chatEnabled
		"rank":
			return rankEnabled
		# 邮箱和在线成就各看各的开关。
		"mail":
			return mailEnabled
		"achievementOnline":
			return achievementOnline
	return false


## 当前订阅的频道。-1 表示没订阅；功能关着时 ChatSubscribe 不会改它。
func ActiveChannel() -> int:
	return channel


## 频道号 = hash(uid) % 64。
func ChannelIdFor(uid: int) -> int:
	return absi(hash(uid)) % NET_MODEL.CHANNEL_COUNT


# 连聊天长连接。没配真连接时按传入地址临时装配一个 .
func ConnectChat(token: String = "", wsUrlOverride: String = "") -> Dictionary:
	if not chatEnabled:
		return Disabled()
	if not _HasRealWs() and not wsUrlOverride.is_empty():
		var _platName: String = ""
		if kernel != null:
			var _plat: Variant = kernel.get("Platform")
			if _plat is Object and (_plat as Object).has_method("PlatformName"):
				_platName = str((_plat as Object).call("PlatformName")).strip_edges()
		var _created: Variant = WS_TRANSPORT_SCRIPT.CreateForPlatform({
			"wsUrl": wsUrlOverride,
			"platform": _platName,
			"options": {"authInFirstFrame": true},
		})
		wsTransport = _created as WsTransport
		_BindWsTransport()
		set_process(_HasRealWs())
	if not _HasRealWs():
		return NotImplemented()
	if not token.is_empty():
		wsTransport.SetToken(token)
	return wsTransport.ConnectSocket()


# 断开聊天长连接 .
func DisconnectChat(reason: String = "manual") -> void:
	if wsTransport != null:
		wsTransport.CloseSocket(reason)
	set_process(false)


# 请求频道列表 .
func ChatRequestChannels() -> Dictionary:
	if not chatEnabled:
		return Disabled()
	if not _HasRealWs():
		return NotImplemented()
	return wsTransport.SendEnvelope("chat.channels", {}, _NextReqId())


# 请求某个频道的历史消息，channelId 小于 0 用当前频道 .
func ChatRequestHistory(channelId: int = -1, limit: int = 50) -> Dictionary:
	if not chatEnabled:
		return Disabled()
	if not _HasRealWs():
		return NotImplemented()
	var _cid: int = channelId if channelId >= 0 else channel
	return wsTransport.SendEnvelope("chat.history", {"channelId": _cid, "limit": limit}, _NextReqId())


# 发聊天消息。聊天关着时返回 disabled。
func ChatSend(text: String, nickname: String = "") -> Dictionary:
	if not chatEnabled:
		return Disabled()
	if not _HasRealWs():
		return NotImplemented()
	return wsTransport.SendEnvelope("chat.send", {"text": text, "nickname": nickname}, _NextReqId())


# 自动建连并按动态分线策略订阅（打开面板才调用，省扇出带宽） .
func ChatSubscribeAuto() -> void:
	if not chatEnabled or not _HasRealWs():
		return
	if not wsTransport.IsOpen() and wsTransport.State() != WsTransport.STATE_CONNECTING:
		var _tok: String = wsTransport.GetToken()
		if _tok.is_empty():
			_tok = ResolveAuthToken()
		if not _tok.is_empty():
			wsTransport.SetToken(_tok)
		if wsTransport.State() == WsTransport.STATE_CLOSED or wsTransport.State() == WsTransport.STATE_OFFLINE:
			wsTransport.ConnectSocket()
	wsTransport.Subscribe("auto", {"channel": "auto"})


func ResolveAuthToken() -> String:
	var _acc: Variant = _ResolveAccountService()
	if _acc is Object and (_acc as Object).has_method("Token"):
		var _aTok: String = str((_acc as Object).call("Token"))
		if not _aTok.is_empty():
			return _aTok
	if kernel != null:
		var _net: Variant = kernel.get("Net")
		if _net is Object:
			var _nTok: Variant = (_net as Object).get("token")
			if _nTok != null and not str(_nTok).is_empty():
				return str(_nTok)
	return ""


# 订阅频道并记下当前频道。聊天关着时跳过。
func ChatSubscribe(channelId: int) -> void:
	if not chatEnabled:
		return
	var _prev: int = channel
	channel = channelId
	if _HasRealWs():
		wsTransport.subscriptions.erase("auto")
		if _prev >= 0 and _prev != channelId:
			wsTransport.subscriptions.erase("chat:" + str(_prev))
		wsTransport.Subscribe("chat:" + str(channelId), {"channelId": channelId})


# 取消频道订阅（同时清除 auto 残留键，防断线重连后在后台悄悄重进公屏耗带宽）。
func ChatUnsubscribe() -> void:
	if not chatEnabled:
		return
	var _old: int = channel
	channel = -1
	if _HasRealWs():
		wsTransport.subscriptions.erase("auto")
		if _old >= 0:
			wsTransport.Unsubscribe("chat:" + str(_old))
		elif wsTransport.IsOpen():
			wsTransport.Unsubscribe("auto")


# 从本地缓存取频道最近 limit 条历史消息。
func ChatHistory(channelId: int, limit: int) -> Array:
	if not chatEnabled:
		return []
	var _raw: Variant = chatHistoryByChannel.get(str(channelId), null)
	if not (_raw is Array):
		return []
	var _list: Array = _raw
	if limit <= 0:
		return []
	var _start: int = maxi(0, _list.size() - limit)
	return _list.slice(_start)


# 提交排行榜分数。排行关着时返回 disabled。
func RankSubmit(score: int, board: String) -> Dictionary:
	if not rankEnabled:
		return Disabled()
	return NotImplemented()


# 拉排行榜前几名。现在是空列表。
func RankTop(board: String, limit: int) -> Array:
	if not rankEnabled:
		return []
	return []


# 拉邮件列表。现在是空列表。
func MailList() -> Array:
	if not mailEnabled:
		return []
	return []


# 领取邮件附件。邮箱关着时返回 disabled。
func MailClaim(mailId: String) -> Dictionary:
	if not mailEnabled:
		return Disabled()
	return NotImplemented()


# 从资源管理读 featureFlags.json 里的开关值。
func GatewayFlag(key: String) -> Variant:
	if kernel == null:
		return null
	# 宿主节点的资源管理对象。
	var _assets: Variant = kernel.get("Assets")
	if _assets == null or not (_assets as Object).has_method("LoadJson"):
		return null
	# 读到的开关配置。
	var _flags: Variant = (_assets as Object).call("LoadJson", "data/featureFlags.json", {})
	if _flags is Dictionary and (_flags as Dictionary).has(key):
		return (_flags as Dictionary)[key]
	return null


# 先看热更开关文件，读不到再读总配置。
func ResolveFlag(gameConfig: Dictionary, key: String) -> bool:
	# 从热更开关文件读到的值。
	var _gw: Variant = GatewayFlag(key)
	if _gw != null:
		return bool(_gw)
	return Flag(gameConfig, key)


# 从总配置顶层或 network 节点读布尔开关。
func Flag(gameConfig: Dictionary, key: String) -> bool:
	# 从总配置顶层取到的值。
	var _value: Variant = gameConfig.get(key, null)
	if _value == null:
		# 总配置里的 network 节点。
		var _network: Variant = gameConfig.get("network", null)
		if _network is Dictionary:
			_value = (_network as Dictionary).get(key, null)
	if _value == null:
		return false
	return bool(_value)


# 功能关闭时的返回。
func Disabled() -> Dictionary:
	return {"ok": false, "error": "disabled"}


# 功能还没做时的返回。
func NotImplemented() -> Dictionary:
	return {"ok": false, "error": "notImplemented"}
