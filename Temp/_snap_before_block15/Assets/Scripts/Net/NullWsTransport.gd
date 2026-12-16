class_name NullWsTransport
extends "res://Assets/Scripts/Net/WsTransport.gd"

## 长连接空执行块：聊天/组队关闭时用，从不建连、从不发消息。
## 继承基类的 NotImplemented 返回与 offline 状态；保留同名信号但从不发射。
