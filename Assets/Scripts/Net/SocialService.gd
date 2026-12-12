extends Node

## 五服务插座（聊天/排行/邮箱/广播）——底座级，由主管在 kernel.gd:_ready() 里装配。
## 本轮（docs/网络模块设计.md D3）：默认全关；关闭时八接口立即返回 disabled，**不建连、不发包**。
## WSS 本轮不实现（wsUrl 留空）；广播只收服务端推送，客户端没有发送接口。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var kernel: Node = null
var chatEnabled := false
var rankEnabled := false
var mailEnabled := false
var achievementOnline := false
var channel := -1


## 底座样板同 HotUpdateService.Setup；gameConfig 传整份 game.json。
## 开关优先读 AssetGateway 的 data/featureFlags.json（可热更），读不到再退回 gameConfig
##（顶层或 network 节点，两处都认，缺省 false）。
func Setup(kernelRef: Node, gameConfig: Dictionary) -> void:
	kernel = kernelRef
	chatEnabled = ResolveFlag(gameConfig, "chatEnabled")
	rankEnabled = ResolveFlag(gameConfig, "rankEnabled")
	mailEnabled = ResolveFlag(gameConfig, "mailEnabled")
	achievementOnline = ResolveFlag(gameConfig, "achievementOnline")


func IsEnabled(feature: String) -> bool:
	match feature:
		"chat":
			return chatEnabled
		"rank":
			return rankEnabled
		"mail":
			return mailEnabled
		"achievementOnline":
			return achievementOnline
	return false


## 当前订阅的频道；-1 = 未订阅。关闭时 ChatSubscribe 不改它。
func ActiveChannel() -> int:
	return channel


## docs/网络模块设计.md：channelId = hash(uid) % 64。
func ChannelIdFor(uid: int) -> int:
	return absi(hash(uid)) % NET_MODEL.CHANNEL_COUNT


func ChatSend(text: String) -> Dictionary:
	if not chatEnabled:
		return Disabled()
	return NotImplemented()


func ChatSubscribe(channelId: int) -> void:
	if not chatEnabled:
		return
	channel = channelId


func ChatUnsubscribe() -> void:
	if not chatEnabled:
		return
	channel = -1


func ChatHistory(channelId: int, limit: int) -> Array:
	if not chatEnabled:
		return []
	return []


func RankSubmit(score: int, board: String) -> Dictionary:
	if not rankEnabled:
		return Disabled()
	return NotImplemented()


func RankTop(board: String, limit: int) -> Array:
	if not rankEnabled:
		return []
	return []


func MailList() -> Array:
	if not mailEnabled:
		return []
	return []


func MailClaim(mailId: String) -> Dictionary:
	if not mailEnabled:
		return Disabled()
	return NotImplemented()


func GatewayFlag(key: String) -> Variant:
	if kernel == null:
		return null
	var _assets: Variant = kernel.get("Assets")
	if _assets == null or not (_assets as Object).has_method("LoadJson"):
		return null
	var _flags: Variant = (_assets as Object).call("LoadJson", "data/featureFlags.json", {})
	if _flags is Dictionary and (_flags as Dictionary).has(key):
		return (_flags as Dictionary)[key]
	return null


func ResolveFlag(gameConfig: Dictionary, key: String) -> bool:
	var _gw: Variant = GatewayFlag(key)
	if _gw != null:
		return bool(_gw)
	return Flag(gameConfig, key)


func Flag(gameConfig: Dictionary, key: String) -> bool:
	var _value: Variant = gameConfig.get(key, null)
	if _value == null:
		var _network: Variant = gameConfig.get("network", null)
		if _network is Dictionary:
			_value = (_network as Dictionary).get(key, null)
	if _value == null:
		return false
	return bool(_value)


func Disabled() -> Dictionary:
	return {"ok": false, "error": "disabled"}


func NotImplemented() -> Dictionary:
	return {"ok": false, "error": "notImplemented"}
