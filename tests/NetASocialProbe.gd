extends Node

## A 路五服务插座探针：八个接口逐个调用，断言默认全关时返回 disabled / 空、零建连零发包。
## 底座级服务：探针自行 new + setup(kernel, game_config) + 注册 &"social"，不依赖 Kernel.Boot()。
## 另用一份假 game 配置把开关全开，断言执行块占位返回 not_implemented、订阅频道本地可记。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetASocialProbe.tscn

const SOCIAL_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/SocialService.gd")
const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var passCount := 0
var fail := 0


class StubKernel extends Node:
	var Services := ServiceRegistry.new()
	var Events := EventBus.new()
	var Config := ConfigDB.new()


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

	print("RESULT: %d passed, %d failed" % [passCount, fail])
	print("PROBE_DONE")
	get_tree().quit(0 if fail == 0 else 1)