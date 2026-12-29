class_name NativeWsTransport
extends "res://Assets/Scripts/Net/WsTransport.gd"

## 原生 WebSocket 传输实现，把底层连接事件转给基类处理 .

#region 变量

## 底层 WebSocket 连接对象，为空表示当前没有连接 .
var peer: Variant = null
## 创建连接对象的工厂，未设置时使用 WebSocketPeer .
var peerFactory: Callable = Callable()

#endregion


#region 函数

## 标识当前是真实传输实现 .
func _IsRealTransport() -> bool:
	return true


## 创建底层连接对象 .
func _CreatePeer() -> Variant:
	if peerFactory.is_valid():
		return peerFactory.call()
	return WebSocketPeer.new()


## 建立原生 WebSocket 连接 .
func _OpenRawSocket(connectUrl: String) -> Dictionary:
	_CloseRawSocket("reconnect")
	peer = _CreatePeer()
	if peer == null:
		return {"ok": false, "error": "peerUnavailable"}
	if not str(token).is_empty() and "handshake_headers" in peer:
		peer.set("handshake_headers", PackedStringArray(["Authorization: Bearer " + str(token)]))
	var _err: int = peer.connect_to_url(connectUrl)
	if _err != OK:
		peer = null
		return {"ok": false, "error": "connectFailed", "code": _err}
	return {"ok": true}


## 驱动底层连接轮询并分发连接事件 .
func _PollRawSocket() -> void:
	if peer == null:
		return
	peer.poll()
	var _readyState: int = peer.get_ready_state()
	if _readyState == WebSocketPeer.STATE_OPEN:
		if state == STATE_CONNECTING:
			_HandleRawOpen()
		while peer != null and int(peer.get_available_packet_count()) > 0:
			var _packet: PackedByteArray = peer.get_packet()
			_HandleRawMessage(_packet.get_string_from_utf8())
	elif _readyState == WebSocketPeer.STATE_CLOSED:
		var _closeCode: int = peer.get_close_code()
		var _closeReason: String = peer.get_close_reason()
		if _closeReason.is_empty():
			_closeReason = "closed"
		peer = null
		_HandleRawClose(_closeReason, _closeCode)


## 发送一条文本消息 .
func _SendRawText(text: String) -> Dictionary:
	if peer == null:
		return {"ok": false, "error": "notOpen"}
	var _err: int = peer.send_text(text)
	if _err == OK:
		return {"ok": true}
	return {"ok": false, "error": "sendFailed", "code": _err}


## 关闭底层连接 .
func _CloseRawSocket(reason: String) -> void:
	if peer == null:
		return
	peer.close(1000, reason)
	peer = null

#endregion
