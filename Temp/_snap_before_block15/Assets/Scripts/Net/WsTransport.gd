class_name WsTransport
extends RefCounted

## 长连接插座形状（总纲 A3）：二期聊天/三期组队PVP 插电用。本轮空实现，不建连。
## 状态词与 HTTP 侧一致：offline/connecting/online/closed。
signal StateChanged(state: String)
signal MessageReceived(payload: Variant)
signal Closed(reason: String)

var url := ""
var state := "offline"


func Configure(wsUrl: String) -> void:
	url = wsUrl


func State() -> String:
	return state


func IsOpen() -> bool:
	return false


func ConnectSocket() -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


func Send(_payload: Variant) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


func CloseSocket() -> void:
	pass
