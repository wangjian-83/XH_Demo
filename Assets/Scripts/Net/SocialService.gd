extends Node

## 社交服务（聊天，排行，邮箱，广播）。
## 这几个功能现在默认全部关闭。关闭时接口直接返回 disabled，不连接服务器，也不发包。
## 长连接还没做，wsUrl 留空。广播只收服务器推来的消息，客户端没有发送入口。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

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


## 保存引用，读取功能开关。gameConfig 传整份 game.json。
## 开关先读 AssetGateway 的 data/featureFlags.json（可以热更），读不到再读 gameConfig
## （顶层或 network 节点都认，没有就按 false）。
func Setup(kernelRef: Node, gameConfig: Dictionary) -> void:
	kernel = kernelRef
	chatEnabled = ResolveFlag(gameConfig, "chatEnabled")
	rankEnabled = ResolveFlag(gameConfig, "rankEnabled")
	mailEnabled = ResolveFlag(gameConfig, "mailEnabled")
	achievementOnline = ResolveFlag(gameConfig, "achievementOnline")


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


# 发聊天消息。聊天关着时返回 disabled。
func ChatSend(text: String) -> Dictionary:
	if not chatEnabled:
		return Disabled()
	return NotImplemented()


# 订阅频道并记下当前频道。聊天关着时跳过。
func ChatSubscribe(channelId: int) -> void:
	if not chatEnabled:
		return
	channel = channelId


# 取消频道订阅。聊天关着时跳过。
func ChatUnsubscribe() -> void:
	if not chatEnabled:
		return
	channel = -1


# 拉频道历史消息。现在是空列表。
func ChatHistory(channelId: int, limit: int) -> Array:
	if not chatEnabled:
		return []
	return []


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
