class_name WsTransport
extends RefCounted

## 长连接接口，留给以后聊天和组队 PVP 用。现在是空实现，不建立连接。
## 状态和 HTTP 那边一致：offline，connecting，online，closed。
signal StateChanged(state: String)
# 收到服务器消息时发出，内容是消息本身。
signal MessageReceived(payload: Variant)
# 连接关闭时发出，参数是关闭原因。
signal Closed(reason: String)

# 长连接地址，现在是空的。
var url := ""
# 当前连接状态，初始为 offline。
var state := "offline"


# 保存长连接地址，不建立连接。
func Configure(wsUrl: String) -> void:
	url = wsUrl


# 返回当前连接状态。
func State() -> String:
	return state


# 连接是否已打开。现在一直返回 false。
func IsOpen() -> bool:
	return false


# 建立连接。现在返回未实现。
func ConnectSocket() -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 发消息。现在返回未实现。
func Send(_payload: Variant) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 关闭连接。现在什么都不做。
func CloseSocket() -> void:
	pass
