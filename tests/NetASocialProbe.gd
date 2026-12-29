extends Node

## A 路五服务插座探针：八个接口逐个调用，断言默认全关时返回 disabled / 空，零建连零发包。
## 底座级服务：探针自行 new + setup(kernel, game_config) + 注册 &"social"，不依赖 Kernel.Boot()。
## 另用一份假 game 配置把开关全开，断言执行块占位返回 not_implemented，订阅频道本地可记。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetASocialProbe.tscn

const SOCIAL_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/SocialService.gd")
const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var passCount := 0
var fail := 0


class StubKernel extends Node:
	var Services := ServiceRegistry.new()
	var Events := EventBus.new()
	var Config := ConfigDB.new()


class FakeChatWs extends "res://Assets/Scripts/Net/WsTransport.gd":
	var sentTexts: Array = []

	func _IsRealTransport() -> bool:
		return true

	func _OpenRawSocket(_connectUrl: String) -> Dictionary:
		return {"ok": true}

	func _SendRawText(text: String) -> Dictionary:
		sentTexts.append(text)
		return {"ok": true}

	func _CloseRawSocket(_reason: String) -> void:
		pass

	func SimulateOpen() -> void:
		_HandleRawOpen()

	func SimulateMessage(text: String) -> void:
		_HandleRawMessage(text)

	func SimulateClose(reason: String, code: int = 1000) -> void:
		_HandleRawClose(reason, code)


class FakeAccount extends Node:
	var calls := 0
	var nextResult: Dictionary = {"ok": true, "token": "refreshed-tok"}

	func Login() -> Dictionary:
		calls += 1
		await Engine.get_main_loop().process_frame
		return nextResult.duplicate(true)


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func IsDisabled(value: Dictionary) -> bool:
	return value.size() == 2 and bool(value.get("ok", true)) == false and str(value.get("error")) == "disabled"


func RecordTopic(events: Dictionary, topic: Variant, bus: EventBus) -> void:
	events[topic] = []
	var _handler: Callable = func(_payload: Variant) -> void:
		var _list: Array = events[topic]
		_list.append(_payload)
	bus.Subscribe(topic, _handler)


func EventCount(events: Dictionary, topic: Variant) -> int:
	var _list: Array = events.get(topic, [])
	return _list.size()


func LastSentDict(fakeWs: FakeChatWs) -> Dictionary:
	if fakeWs.sentTexts.is_empty():
		return {}
	var _parsed: Variant = JSON.parse_string(str(fakeWs.sentTexts[fakeWs.sentTexts.size() - 1]))
	if _parsed is Dictionary:
		return _parsed
	return {}


func EnvelopeTargetsChannel(envelope: Dictionary, channelId: int) -> bool:
	var _chatTarget: String = "chat:%d" % channelId
	var _plainTarget: String = str(channelId)
	for _key in ["channel", "topic", "channelId"]:
		var _value: Variant = envelope.get(_key)
		if _value != null and (str(_value) == _chatTarget or str(_value) == _plainTarget):
			return true
	return false


func HistoryHasText(history: Array, text: String) -> bool:
	for _item in history:
		if _item is Dictionary and str(_item.get("text", "")) == text:
			return true
		if str(_item) == text:
			return true
	return false


func ReadChatState(service: Object) -> String:
	for _method in ["ChatState", "ChatStatus", "GetChatState", "GetChatStatus"]:
		if service.has_method(_method):
			return str(service.call(_method))
	for _key in ["ChatState", "chatState", "_chatState", "ChatStatus", "chatStatus", "_chatStatus", "State", "state", "_state"]:
		var _value: Variant = service.get(_key)
		if _value != null:
			return str(_value)
	return ""


func ReadChatToken(service: Object, fakeWs: Object, token: String) -> String:
	for _method in ["ChatToken", "GetChatToken"]:
		if service.has_method(_method):
			return str(service.call(_method))
	var _keys: Array = ["token", "Token", "_token", "accessToken", "AccessToken", "_accessToken", "authToken", "AuthToken", "_authToken", "chatToken", "ChatToken", "_chatToken", "sessionToken", "SessionToken"]
	var _targets: Array = [service, fakeWs]
	for _target in _targets:
		for _key in _keys:
			var _value: Variant = _target.get(_key)
			if _value != null and str(_value) == token:
				return str(_value)
	for _key in ["url", "Url", "_url", "wsUrl", "WsUrl", "_wsUrl"]:
		var _value: Variant = fakeWs.get(_key)
		if _value != null and str(_value).contains(token):
			return token
	return ""


func SendChatEvent(fakeWs: FakeChatWs, eventType: String, payload: Dictionary) -> void:
	fakeWs.SimulateMessage(JSON.stringify({"type": eventType, "seq": 1, "reqId": "", "payload": payload}))


func SentHasType(fakeWs: FakeChatWs, eventType: String) -> bool:
	for _text in fakeWs.sentTexts:
		var _parsed: Variant = JSON.parse_string(str(_text))
		if _parsed is Dictionary and str(_parsed.get("type", "")) == eventType:
			return true
	return false


func TestChatEndToEnd(kernel: StubKernel) -> void:
	print("---- 聊天端到端：FakeChatWs 全链路 ----")
	var _fakeWs: FakeChatWs = FakeChatWs.new()
	_fakeWs.Configure("wss://mock.invalid/ws")
	var _social: Variant = SOCIAL_SERVICE_SCRIPT.new()
	_social.name = "ChatSocialService"
	add_child(_social)
	_social.call("Setup", kernel, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _fakeWs)
	var _events: Dictionary = {}
	for _topic in [Topics.CHAT_STATE_CHANGED, Topics.CHAT_CHANNEL_CHANGED, Topics.CHAT_MESSAGE_RECEIVED, Topics.CHAT_SEND_ACK, Topics.CHAT_CHANNELS_UPDATED, Topics.CHAT_HISTORY_UPDATED, Topics.CHAT_SYSTEM_NOTICE]:
		RecordTopic(_events, _topic, kernel.Events)

	_social.call("ConnectChat", "tok-1")
	_fakeWs.SimulateOpen()
	Check(ReadChatToken(_social, _fakeWs, "tok-1") == "tok-1", "ConnectChat 记录 token")
	Check(_fakeWs.State() == "online", "SimulateOpen 后状态 online")
	Check(EventCount(_events, Topics.CHAT_STATE_CHANGED) >= 1, "CHAT_STATE_CHANGED 已触发")

	SendChatEvent(_fakeWs, "ws.welcome", {"channelId": 1})
	Check(int(_social.call("ActiveChannel")) == 1, "ws.welcome 后 ActiveChannel=1")
	Check(EventCount(_events, Topics.CHAT_CHANNEL_CHANGED) >= 1, "CHAT_CHANNEL_CHANGED 已触发")

	_social.call("ChatSubscribe", 2)
	SendChatEvent(_fakeWs, "chat.subscribed", {"ok": true, "channelId": 2, "history": [{"id": 1, "text": "old"}]})
	Check(int(_social.call("ActiveChannel")) == 2, "chat.subscribed 后 ActiveChannel=2")
	var _historyOld: Array = _social.call("ChatHistory", 2, 10)
	Check(HistoryHasText(_historyOld, "old"), "ChatHistory 含 old")
	Check(EventCount(_events, Topics.CHAT_HISTORY_UPDATED) >= 1, "CHAT_HISTORY_UPDATED 已触发")

	_social.call("ChatSend", "大家好", "小明")
	SendChatEvent(_fakeWs, "chat.sendAck", {"ok": true})
	_social.call("ChatSend", "大家好", "小明")
	SendChatEvent(_fakeWs, "chat.sendAck", {"ok": false, "error": "sensitiveWord", "blocked": true})
	Check(EventCount(_events, Topics.CHAT_SEND_ACK) == 2, "两次 CHAT_SEND_ACK")

	SendChatEvent(_fakeWs, "chat.batch", {"channelId": 2, "messages": [{"id": 2, "text": "大家好"}]})
	Check(EventCount(_events, Topics.CHAT_MESSAGE_RECEIVED) >= 1, "CHAT_MESSAGE_RECEIVED 已触发")
	var _historyTwo: Array = _social.call("ChatHistory", 2, 10)
	Check(_historyTwo.size() == 2, "ChatHistory 含 2 条")

	var _channelsBefore: int = EventCount(_events, Topics.CHAT_CHANNELS_UPDATED)
	_social.call("ChatRequestChannels")
	SendChatEvent(_fakeWs, "chat.channels", {"channels": [{"channelId": 2}]})
	Check(EventCount(_events, Topics.CHAT_CHANNELS_UPDATED) > _channelsBefore, "CHAT_CHANNELS_UPDATED 已触发")

	var _historyBefore: int = EventCount(_events, Topics.CHAT_HISTORY_UPDATED)
	_social.call("ChatRequestHistory", 2, 20)
	SendChatEvent(_fakeWs, "chat.history", {"channelId": 2, "messages": [{"id": 1, "text": "old"}, {"id": 2, "text": "大家好"}]})
	Check(EventCount(_events, Topics.CHAT_HISTORY_UPDATED) > _historyBefore, "CHAT_HISTORY_UPDATED 请求后已触发")

	_social.call("ChatUnsubscribe")
	Check(int(_social.call("ActiveChannel")) == -1, "ChatUnsubscribe 清空频道")
	Check(SentHasType(_fakeWs, "chat.send"), "sentTexts 含 chat.send 信封")
	Check(SentHasType(_fakeWs, "subscribe"), "sentTexts 含 subscribe 信封")
	Check(SentHasType(_fakeWs, "chat.channels"), "sentTexts 含 chat.channels 信封")
	Check(SentHasType(_fakeWs, "chat.history"), "sentTexts 含 chat.history 信封")
	Check(SentHasType(_fakeWs, "unsubscribe"), "sentTexts 含 unsubscribe 信封")
	SendChatEvent(_fakeWs, "system.kicked", {"reason": "replaced"})
	Check(EventCount(_events, Topics.CHAT_SYSTEM_NOTICE) >= 1, "CHAT_SYSTEM_NOTICE 已触发")
	_social.call("DisconnectChat")
	Check(_fakeWs.State() != "online", "DisconnectChat 后不再 online")


func TestCloseCodeAndResume() -> void:
	print("---- P0-3：4001 踢出 / 4401 刷新 token / 前台恢复重连 ----")
	# 1) 4001 replaced：不重连，只发一次 CHAT_SYSTEM_NOTICE
	var _k1 := StubKernel.new()
	add_child(_k1)
	var _events1: Dictionary = {}
	RecordTopic(_events1, Topics.CHAT_SYSTEM_NOTICE, _k1.Events)
	var _ws1 := FakeChatWs.new()
	_ws1.Configure("wss://mock.invalid/ws")
	var _s1: Variant = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_s1)
	_s1.call("Setup", _k1, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _ws1)
	_s1.call("ConnectChat", "tok-a")
	_ws1.SimulateOpen()
	SendChatEvent(_ws1, "system.kicked", {"reason": "replaced"})
	_ws1.SimulateClose("replaced", 4001)
	Check(EventCount(_events1, Topics.CHAT_SYSTEM_NOTICE) == 1, "4001 envelope+close emits single CHAT_SYSTEM_NOTICE")
	Check(_ws1.State() == WsTransport.STATE_CLOSED and not _ws1.reconnectPending, "4001 stops without reconnect")
	_k1.Events.Dispatch(Topics.APP_RESUMED, {})
	Check(_ws1.State() == WsTransport.STATE_CLOSED, "APP_RESUMED does not resurrect kicked connection")

	# 2) 4401 authExpired：刷新成功则 SetToken 重连一次
	var _k2 := StubKernel.new()
	add_child(_k2)
	var _acc2 := FakeAccount.new()
	_k2.add_child(_acc2)
	_k2.Services.Register(ConstDefine.SERVICE_ACCOUNT, _acc2)
	var _ws2 := FakeChatWs.new()
	_ws2.Configure("wss://mock.invalid/ws")
	var _s2: Variant = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_s2)
	_s2.call("Setup", _k2, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _ws2)
	_s2.call("ConnectChat", "expired-tok")
	_ws2.SimulateOpen()
	_ws2.SimulateClose("authExpired", 4401)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_acc2.calls == 1, "4401 calls Account.Login()")
	Check(_ws2.GetToken() == "refreshed-tok", "4401 updates ws token via SetToken")
	Check(_ws2.State() == WsTransport.STATE_CONNECTING, "4401 reconnects once after token refresh")

	# 3) 4401 authExpired：刷新失败则停止并通知
	var _k3 := StubKernel.new()
	add_child(_k3)
	var _acc3 := FakeAccount.new()
	_acc3.nextResult = {"ok": false, "error": "loginFailed"}
	_k3.add_child(_acc3)
	_k3.Services.Register(ConstDefine.SERVICE_ACCOUNT, _acc3)
	var _events3: Dictionary = {}
	RecordTopic(_events3, Topics.CHAT_SYSTEM_NOTICE, _k3.Events)
	var _ws3 := FakeChatWs.new()
	_ws3.Configure("wss://mock.invalid/ws")
	var _s3: Variant = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_s3)
	_s3.call("Setup", _k3, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _ws3)
	_s3.call("ConnectChat", "expired-tok-2")
	_ws3.SimulateOpen()
	_ws3.SimulateClose("authExpired", 4401)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_acc3.calls == 1 and _ws3.State() == WsTransport.STATE_CLOSED, "4401 refresh failure closes transport")
	Check(EventCount(_events3, Topics.CHAT_SYSTEM_NOTICE) == 1, "4401 refresh failure emits CHAT_SYSTEM_NOTICE")

	# 4) 普通断线退避中收到 APP_RESUMED：立即重连
	var _k4 := StubKernel.new()
	add_child(_k4)
	var _ws4 := FakeChatWs.new()
	_ws4.Configure("wss://mock.invalid/ws", {"jitterSource": func() -> float: return 1.0})
	var _s4: Variant = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_s4)
	_s4.call("Setup", _k4, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _ws4)
	_s4.call("ConnectChat", "tok-r")
	_ws4.SimulateOpen()
	_ws4.SimulateClose("networkDown", 1006)
	Check(_ws4.State() == WsTransport.STATE_OFFLINE and _ws4.reconnectPending, "1006 enters backoff")
	_k4.Events.Dispatch(Topics.APP_RESUMED, {})
	Check(_ws4.State() == WsTransport.STATE_CONNECTING and not _ws4.reconnectPending, "APP_RESUMED resets backoff and reconnects")


func TestUiTopicLoop() -> void:
	print("---- UI 主题闭环（开面板订阅 auto / 发送标记 handled / 收消息 / 关面板退订） ----")
	var _k := StubKernel.new()
	add_child(_k)
	var _ws := FakeChatWs.new()
	_ws.Configure("wss://mock.invalid/ws")
	var _s: Variant = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_s)
	_s.call("Setup", _k, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _ws)
	var _gotMsgs: Array = []
	_k.Events.Subscribe(Topics.CHAT_MESSAGE_RECEIVED, func(p: Variant) -> void: _gotMsgs.append(p))
	# 1) 打开面板 -> 自动建连并发送 subscribe auto
	_k.Events.Dispatch(Topics.CHAT_UI_PANEL_TOGGLED, {"open": true})
	_ws.SimulateOpen()
	var _hasSub := false
	for _raw in _ws.sentTexts:
		var _env: Variant = JSON.parse_string(str(_raw))
		if _env is Dictionary and str((_env as Dictionary).get("type", "")) == "subscribe":
			_hasSub = true
	Check(_hasSub, "UI open panel triggers subscribe auto")
	# 2) 发送世界消息 -> 标记 handled=true 并经 ws 发 chat.send
	var _req := {"text": "大家好", "channel": "world", "subchannel": "综合", "handled": false}
	_k.Events.Dispatch(Topics.CHAT_UI_SEND_REQUEST, _req)
	Check(bool(_req.get("handled", false)), "UI world send handled by SocialService")
	var _hasSend := false
	for _raw in _ws.sentTexts:
		var _env: Variant = JSON.parse_string(str(_raw))
		if _env is Dictionary and str((_env as Dictionary).get("type", "")) == "chat.send":
			_hasSend = true
	Check(_hasSend, "UI world send forwards chat.send envelope")
	# 3) 收到 chat.batch -> 派发 CHAT_MESSAGE_RECEIVED
	SendChatEvent(_ws, "chat.batch", {"channelId": 1, "messages": [{"id": 101, "nickname": "阿明", "text": "组队"}]})
	Check(_gotMsgs.size() == 1, "chat.batch emits CHAT_MESSAGE_RECEIVED")
	# 4) 关闭面板 -> 退订
	_s.set("channel", 1)
	_k.Events.Dispatch(Topics.CHAT_UI_PANEL_TOGGLED, {"open": false})
	Check(int(_s.call("ActiveChannel")) == -1, "UI close panel unsubscribes channel")


func Run() -> void:
	print("---- 装配：SocialService（底座级）+ 真实 game.json（开关未写 ⇒ 默认全关） ----")
	var _kernel := StubKernel.new()
	add_child(_kernel)
	var _social: Variant = SOCIAL_SERVICE_SCRIPT.new()
	_social.name = "SocialService"
	_kernel.add_child(_social)
	_social.call("Setup", _kernel, _kernel.Config.Config())
	_kernel.Services.Register(&"social", _social)
	Check(_kernel.Services.Require(&"social") == _social, "服务 &\"social\" 已注册")
	Check(_social.call("IsEnabled", "chat") == false, "chat 默认关")
	Check(_social.call("IsEnabled", "rank") == false, "rank 默认关")
	Check(_social.call("IsEnabled", "mail") == false, "mail 默认关")
	Check(_social.call("IsEnabled", "achievementOnline") == false, "achievement_online 默认关")

	print("---- 八个接口逐个调用（关闭态） ----")
	for _method in ["ChatSend", "ChatSubscribe", "ChatUnsubscribe", "ChatHistory", "RankSubmit", "RankTop", "MailList", "MailClaim"]:
		Check(_social.has_method(_method), "接口存在: " + _method)
	var _chatSend: Dictionary = _social.call("ChatSend", "你好")
	Check(IsDisabled(_chatSend), "chat_send → disabled")
	var _history: Array = _social.call("ChatHistory", 3, 20)
	Check(_history is Array and _history.is_empty(), "chat_history → []")
	_social.call("ChatSubscribe", 5)
	Check(int(_social.call("ActiveChannel")) == -1, "chat_subscribe disabled 不订阅")
	_social.call("ChatUnsubscribe")
	Check(int(_social.call("ActiveChannel")) == -1, "chat_unsubscribe disabled 无副作用")
	var _rankSubmit: Dictionary = _social.call("RankSubmit", 100, "score")
	Check(IsDisabled(_rankSubmit), "rank_submit → disabled")
	var _rankTop: Array = _social.call("RankTop", "score", 10)
	Check(_rankTop is Array and _rankTop.is_empty(), "rank_top → []")
	var _mails: Array = _social.call("MailList")
	Check(_mails is Array and _mails.is_empty(), "mail_list → []")
	var _claim: Dictionary = _social.call("MailClaim", "mail1")
	Check(IsDisabled(_claim), "mail_claim → disabled")
	Check(_social.get_child_count() == 0, "关闭态零子节点（不建连）")

	print("---- 常量与频道号 ----")
	Check(int(NET_MODEL.CHANNEL_COUNT) == 64, "CHANNEL_COUNT=64")
	var _channel: int = _social.call("ChannelIdFor", 1000000000001)
	Check(_channel >= 0 and _channel < 64, "channel_id_for 落在 0..63")
	Check(int(_social.call("ChannelIdFor", 1000000000001)) == _channel, "channel_id_for 同 uid 稳定")

	print("---- 开关全开：占位执行块 ----")
	var _openService: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_openService)
	_openService.call("Setup", _kernel, {"network": {"chatEnabled": true, "rankEnabled": true, "mailEnabled": true, "achievementOnline": true}})
	Check(bool(_openService.call("IsEnabled", "chat")) and bool(_openService.call("IsEnabled", "rank")) and bool(_openService.call("IsEnabled", "mail")) and bool(_openService.call("IsEnabled", "achievementOnline")), "开关全开可读")
	var _openSend: Dictionary = _openService.call("ChatSend", "hi")
	Check(str(_openSend.get("error")) == "notImplemented", "开关开但无执行块 → not_implemented")
	_openService.call("ChatSubscribe", 9)
	Check(int(_openService.call("ActiveChannel")) == 9, "开关开时订阅记录频道")
	_openService.call("ChatUnsubscribe")
	Check(int(_openService.call("ActiveChannel")) == -1, "退订清频道")
	var _openRank: Array = _openService.call("RankTop", "score", 10)
	Check(_openRank is Array and _openRank.is_empty(), "rank_top 占位 → []")
	var _openMails: Array = _openService.call("MailList")
	Check(_openMails is Array and _openMails.is_empty(), "mail_list 占位 → []")

	print("---- 顶层开关也认 ----")
	var _topService: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_topService)
	_topService.call("Setup", _kernel, {"chatEnabled": true, "rankEnabled": false, "mailEnabled": false, "achievementOnline": false})
	Check(bool(_topService.call("IsEnabled", "chat")) and not bool(_topService.call("IsEnabled", "mail")), "顶层 chat_enabled 生效")

	TestChatEndToEnd(_kernel)
	await TestCloseCodeAndResume()
	TestUiTopicLoop()
	# 回归：ChatSubscribeAuto 后 ChatUnsubscribe 必须清掉 auto 订阅键，防止重连后台重进公屏 .
	var _autoWs := FakeChatWs.new()
	var _autoSvc: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_autoSvc)
	_autoSvc.call("Setup", _kernel, {"network": {"chatEnabled": true, "wsUrl": "wss://mock.invalid/ws"}}, _autoWs)
	_autoWs.SimulateOpen()
	_autoSvc.call("ChatSubscribeAuto")
	Check(_autoWs.subscriptions.has("auto"), "ChatSubscribeAuto 写入 auto 订阅")
	_autoSvc.call("ChatUnsubscribe")
	Check(not _autoWs.subscriptions.has("auto") and _autoWs.subscriptions.is_empty(), "ChatUnsubscribe 清除 auto 订阅防重连幽灵进线")

	print("RESULT: %d passed, %d failed" % [passCount, fail])
	print("PROBE_DONE")
	get_tree().quit(0 if fail == 0 else 1)