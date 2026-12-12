extends Node

## A3 路 WSS 插座探针：验证空实现口径与信号形状（不建真连接）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetAWsSocketProbe.tscn

const WS_TRANSPORT_SCRIPT = preload("res://Assets/Scripts/Net/WsTransport.gd")
const NULL_WS_TRANSPORT_SCRIPT = preload("res://Assets/Scripts/Net/NullWsTransport.gd")

var passCount := 0
var fail := 0


class FakeWs extends "res://Assets/Scripts/Net/WsTransport.gd":
	var sent: Array = []

	func ConnectSocket() -> Dictionary:
		state = "online"
		StateChanged.emit("online")
		return {"ok": true}

	func Send(payload: Variant) -> Dictionary:
		sent.append(payload)
		MessageReceived.emit({"echo": payload})
		return {"ok": true}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestBaseShape()
	TestNullShape()
	TestFakeSignalShape()
	print("[NETA_WS_SOCKET] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestBaseShape() -> void:
	var _sock = WS_TRANSPORT_SCRIPT.new()
	Check(str(_sock.State()) == "offline", "基类默认 offline")
	Check(_sock.IsOpen() == false, "基类 is_open=false")
	var _conn: Dictionary = _sock.ConnectSocket()
	Check(not bool(_conn.get("ok", true)) and str(_conn.get("error", "")) == "notImplemented", "基类 connect_socket not_implemented")
	var _sent: Dictionary = _sock.Send({})
	Check(not bool(_sent.get("ok", true)) and str(_sent.get("error", "")) == "notImplemented", "基类 send not_implemented")
	Check(_sock.has_signal("StateChanged") and _sock.has_signal("MessageReceived") and _sock.has_signal("Closed"), "基类信号三件套齐全")


func TestNullShape() -> void:
	var _sock = NULL_WS_TRANSPORT_SCRIPT.new()
	Check(str(_sock.State()) == "offline", "空插座初始 offline")
	Check(_sock.IsOpen() == false, "空插座 is_open=false")
	Check(_sock.has_method("IsOpen") and _sock.has_method("ConnectSocket") and _sock.has_method("Send"), "空实现继承插座方法")
	var _conn: Dictionary = _sock.ConnectSocket()
	Check(not bool(_conn.get("ok", true)) and str(_conn.get("error", "")) == "notImplemented", "空插座 connect_socket not_implemented")
	var _sent: Dictionary = _sock.Send({})
	Check(not bool(_sent.get("ok", true)) and str(_sent.get("error", "")) == "notImplemented", "空插座 send not_implemented")
	_sock.Configure("wss://x")
	Check(str(_sock.get("url")) == "wss://x", "configure 存下 ws_url")
	Check(str(_sock.State()) == "offline", "configure 不改状态")
	_sock.CloseSocket()
	Check(str(_sock.State()) == "offline", "close_socket 不报错且不改状态")


func TestFakeSignalShape() -> void:
	var _fake = FakeWs.new()
	var _states: Array = []
	var _messages: Array = []
	_fake.StateChanged.connect(func(state: String) -> void: _states.append(state))
	_fake.MessageReceived.connect(func(_payload: Variant) -> void: _messages.append(_payload))
	var _conn: Dictionary = _fake.ConnectSocket()
	Check(bool(_conn.get("ok", false)), "假插座 connect_socket ok")
	Check(str(_fake.State()) == "online", "假插座 state 变 online")
	Check(_states.size() == 1 and str(_states[0]) == "online", "收到 state_changed(online)")
	var _payload := {"hello": 1}
	var _result: Dictionary = _fake.Send(_payload)
	Check(bool(_result.get("ok", false)), "假插座 send ok")
	Check(_messages.size() == 1, "收到一条 message_received")
	if _messages.size() == 1:
		var _echoed: Variant = _messages[0]
		var _echoDict: Dictionary = _echoed if _echoed is Dictionary else {}
		var _inner: Variant = _echoDict.get("echo")
		var _innerDict: Dictionary = _inner if _inner is Dictionary else {}
		Check(int(_innerDict.get("hello", 0)) == 1, "echo 原样回显 payload")
	Check(_fake.sent.size() == 1, "假插座记录一次发送")
	var _closeReason: Array = []
	_fake.Closed.connect(func(reason: String) -> void: _closeReason.append(reason))
	_fake.CloseSocket()
	Check(str(_fake.State()) == "online" and _closeReason.is_empty(), "假插座 close_socket 不报错且不发 closed")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
