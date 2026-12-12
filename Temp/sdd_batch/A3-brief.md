# 任务书 A3：WSS 长连接空插座

## 定位
项目 Godot 4.5 客户端。当前网络全是 HTTP"问一句答一句"（transport.gd）。二期公屏聊天、三期组队/PVP 需要"一直连着、服务器随时推消息"的长连接。本任务**只定义长连接插座的形状 + 一个空实现**，本轮不建连、不实现真 WebSocket。照现有 `Assets/Scripts/Battle/null_battle_service.gd` 的"空执行块"模式：接口留好，将来插电即用。

## 你独占的文件（全是新建，别碰其它）
- `Assets/Scripts/Net/ws_transport.gd`（接口基类）
- `Assets/Scripts/Net/null_ws_transport.gd`（空实现）
- 新探针 `tests/_netA_ws_socket_probe.gd` + `.tscn`

## 精确规格
ws_transport.gd：
```gdscript
class_name WsTransport
extends RefCounted

## 长连接插座形状（总纲 A3）：二期聊天/三期组队PVP 插电用。本轮空实现，不建连。
## 状态词与 HTTP 侧一致：offline/connecting/online/closed。
signal state_changed(state: String)
signal message_received(payload: Variant)
signal closed(reason: String)

var _url := ""
var _state := "offline"


func configure(ws_url: String) -> void:
	_url = ws_url


func state() -> String:
	return _state


func is_connected() -> bool:
	return false


func connect_socket() -> Dictionary:
	return {"ok": false, "error": "not_implemented"}


func send(_payload: Variant) -> Dictionary:
	return {"ok": false, "error": "not_implemented"}


func close_socket() -> void:
	pass
```
null_ws_transport.gd：
```gdscript
class_name NullWsTransport
extends "res://Assets/Scripts/Net/ws_transport.gd"

## 长连接空执行块：聊天/组队关闭时用，从不建连、从不发消息。
## 继承基类的 not_implemented 返回与 offline 状态；保留同名信号但从不发射。
```
要点：
- 不引入真 WebSocket（不要 WebSocketPeer）。本轮就是形状。
- 不改 social_service.gd（那是 A6 路）。不改 kernel.gd（装配主会话做）。

## 验收探针（写好不跑）
仿 `tests/_netC_account_probe.gd` 桩写法。断言至少：
1. NullWsTransport.new()：state()=="offline"，is_connected()==false。
2. connect_socket() → {ok:false,error:"not_implemented"}；send({}) → not_implemented。
3. configure("wss://x") 后 _url 存入（可加个 url()  getter 或直接读 _url）。
4. 信号形状可用：写一个 FakeWs extends WsTransport，override connect_socket 设 _state="online" 并 emit state_changed("online")；override send  emit message_received({"echo":payload})。探针订阅这两个信号，调 connect_socket/send，断言收到 online 状态与 echo payload。
5. close_socket 不报错。
探针 .tscn 仿现有。结尾 print RESULT，quit。

## 硬约束（违反即返工）
- 禁 git；禁跑 Godot/headless/编辑器；探针写好不跑。
- 只改你独占文件。禁碰 kernel/const_define/topics/boot/modules/catalog 及其它路文件。
- 不擅自加功能（不要真建连/不要心跳定时器实现，形状即可）。GDScript Tab 缩进。
- 不再派子 agent。

## 报告契约
完整报告写 `Temp/sdd_batch/A3-report.md`（文件路径+改动摘要+断言清单+自验思路+疑虑）。
最终消息只回：状态 + 一句话摘要 + 疑虑。