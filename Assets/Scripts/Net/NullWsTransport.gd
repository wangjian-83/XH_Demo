class_name NullWsTransport
extends "res://Assets/Scripts/Net/WsTransport.gd"

## 长连接的空实现。聊天和组队关着时用它，不连接也不发消息。
## 状态一直是 offline；信号保留但不触发。
