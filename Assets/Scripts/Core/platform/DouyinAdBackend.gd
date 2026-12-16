# 抖音广告后端 , 直连 ttsdk 的广告节点 .
extends "AdBackend.gd"

# 广告超时秒数 .
const DEFAULT_TIMEOUT_SECONDS := 60.0

# tt 节点 .
var tt: Node = null
# 激励视频节点 .
var rewardedAd: Node = null
# 插屏节点 .
var interstitialAd: Node = null
# 横幅节点 .
var bannerAd: Node = null
# 是否等展示结束信号。
var pending := false
# 展示序号 .
var seq := 0
# 各类广告的加载状态 .
var loaded := {"rewarded": false, "interstitial": false, "banner": false}
# 展示超时秒数 .
var timeoutSeconds := DEFAULT_TIMEOUT_SECONDS


# 当前环境能否走 tt 广告 .
func IsAvailable() -> bool:
	if tt == null:
		tt = ResolveTt()
	if tt == null:
		return false
	if not tt.has_method("is_run_in_tt"):
		return false
	return bool(tt.call("is_run_in_tt"))


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 展示激励视频 .
func ShowRewarded(unit: String) -> void:
	ShowAd("rewarded", unit)


# 展示插屏 .
func ShowInterstitial(unit: String) -> void:
	ShowAd("interstitial", unit)


# 预加载激励视频 .
func PreloadRewarded(unit: String) -> void:
	PreloadAd("rewarded", unit)


# 预加载插屏 .
func PreloadInterstitial(unit: String) -> void:
	PreloadAd("interstitial", unit)


# 展示横幅 .
func ShowBanner(unit: String) -> Dictionary:
	# 横幅广告对象 .
	var _ad := EnsureAd("banner", unit)
	if _ad == null:
		return {"ok": false, "error": "adCreateFailed"}
	if not _ad.has_method("show"):
		return {"ok": false, "error": "adMethodMissing"}
	_ad.call("show")
	return {"ok": true, "mode": "native"}


# 隐藏横幅 .
func HideBanner() -> void:
	if bannerAd != null and is_instance_valid(bannerAd) and bannerAd.has_method("hide"):
		bannerAd.call("hide")


# 展示一个广告并等结束信号。
func ShowAd(kind: String, unit: String) -> void:
	if pending:
		Shown.emit({"ok": false, "error": "adBusy"})
		return
	# 激励视频广告对象 .
	var _ad := EnsureAd(kind, unit)
	if _ad == null:
		Shown.emit({"ok": false, "error": "adCreateFailed"})
		return
	if not _ad.has_method("show"):
		Shown.emit({"ok": false, "error": "adMethodMissing"})
		return
	pending = true
	seq += 1
	# 回调序号 .
	var _seq := seq
	# 主场景树 .
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree != null:
		_tree.create_timer(timeoutSeconds).timeout.connect(OnTimeout.bind(_seq), CONNECT_ONE_SHOT)
	_ad.call("show")


# 预加载一个广告 .
func PreloadAd(kind: String, unit: String) -> void:
	# 插屏广告对象 .
	var _ad := EnsureAd(kind, unit)
	if _ad == null:
		LoadState.emit({"ok": false, "error": "adCreateFailed"})
		return
	# 已经加载过就不再重复加载 .
	if loaded.get(kind, false):
		LoadState.emit({"ok": true, "loaded": true})
		return
	if not _ad.has_method("load"):
		LoadState.emit({"ok": false, "error": "adMethodMissing"})
		return
	_ad.call("load")


# 统一处理一次展示结果。
func Finish(outcome: Dictionary) -> void:
	if not pending:
		return
	pending = false
	Shown.emit(outcome)


# 展示超时回调 .
func OnTimeout(timeoutSeq: int) -> void:
	if not pending or timeoutSeq != seq:
		return
	print("[AD] show timeout seq=%s" % [timeoutSeq])
	Finish({"ok": false, "error": "adTimeout"})


# 广告关闭回调 .
func OnClose(kind: String, input: Variant) -> void:
	if kind == "rewarded":
		loaded["rewarded"] = false
		print("[AD] rewarded close ended=%s" % [ReadBool(input, ["is_ended", "isEnded"])])
		Finish({"ok": true, "rewarded": ReadBool(input, ["is_ended", "isEnded"]), "closed": true})
	else:
		loaded[kind] = false
		Finish({"ok": true, "closed": true})


# 广告错误回调 .
func OnError(kind: String, input: Variant) -> void:
	loaded[kind] = false
	if kind == "rewarded":
		if rewardedAd != null and is_instance_valid(rewardedAd) and rewardedAd.has_method("load"):
			rewardedAd.call("load")
		# 错误文本 .
		var _errText := ErrorText(input)
		print("[AD] rewarded error=%s raw=%s" % [_errText, str(input)])
		Finish({"ok": false, "error": _errText})
		return
	if kind == "banner":
		return
	Finish({"ok": false, "error": ReadString(input, ["err_msg", "errMsg"], "adError")})


# 广告加载完成回调 .
func OnLoad(kind: String) -> void:
	loaded[kind] = true
	LoadState.emit({"ok": true, "loaded": true})


# 按类型取或创建广告节点 .
func EnsureAd(kind: String, unit: String) -> Node:
	# 先准备 tt 节点 .
	if tt == null:
		tt = ResolveTt()
	if tt == null:
		return null
	# 按广告类型分别创建或复用广告节点 .
	match kind:
		"rewarded":
			# 激励视频已有可用节点时直接复用 .
			if rewardedAd != null and is_instance_valid(rewardedAd):
				return rewardedAd
			if not tt.has_method("create_rewarded_video_ad"):
				return null
			rewardedAd = tt.call("create_rewarded_video_ad", {"adUnitId": unit}) as Node
			if rewardedAd == null:
				return null
			# 绑定激励视频的关闭，错误和加载事件 .
			if rewardedAd.has_signal("on_close"):
				rewardedAd.connect("on_close", OnClose.bind("rewarded"))
			if rewardedAd.has_signal("on_error"):
				rewardedAd.connect("on_error", OnError.bind("rewarded"))
			if rewardedAd.has_signal("on_load"):
				rewardedAd.connect("on_load", OnLoad.bind("rewarded"))
			return rewardedAd
		"interstitial":
			# 插屏已有可用节点时直接复用 .
			if interstitialAd != null and is_instance_valid(interstitialAd):
				return interstitialAd
			if not tt.has_method("create_interstitial_ad"):
				return null
			interstitialAd = tt.call("create_interstitial_ad", {"adUnitId": unit}) as Node
			if interstitialAd == null:
				return null
			# 绑定插屏的关闭，错误和加载事件 .
			if interstitialAd.has_signal("on_close"):
				interstitialAd.connect("on_close", OnClose.bind("interstitial"))
			if interstitialAd.has_signal("on_error"):
				interstitialAd.connect("on_error", OnError.bind("interstitial"))
			if interstitialAd.has_signal("on_load"):
				interstitialAd.connect("on_load", OnLoad.bind("interstitial"))
			return interstitialAd
		"banner":
			# 横幅已有可用节点时直接复用 .
			if bannerAd != null and is_instance_valid(bannerAd):
				return bannerAd
			if not tt.has_method("create_banner_ad"):
				return null
			bannerAd = tt.call("create_banner_ad", {"adUnitId": unit}) as Node
			if bannerAd == null:
				return null
			# 绑定横幅的错误和加载事件 .
			if bannerAd.has_signal("on_error"):
				bannerAd.connect("on_error", OnError.bind("banner"))
			if bannerAd.has_signal("on_load"):
				bannerAd.connect("on_load", OnLoad.bind("banner"))
			return bannerAd
	return null


# 把平台错误整理成错误码 .
func ErrorText(input: Variant) -> String:
	if input is String:
		# 去空白后的文本 .
		var _text := (input as String).strip_edges()
		return _text if not _text.is_empty() else "adError"
	if input is int or input is float:
		return "code_%s" % str(input)
	# 错误码字段 .
	var _code: Variant = ReadValue(input, ["err_code", "errCode", "code"])
	# 错误消息字段 .
	var _msg: Variant = ReadValue(input, ["err_msg", "errMsg", "message", "msg"])
	# 错误码文本 .
	var _codeText := "" if _code == null else str(_code).strip_edges()
	# 错误消息文本 .
	var _msgText := "" if _msg == null else str(_msg).strip_edges()
	if _codeText != "" and _msgText != "":
		return "%s: %s" % [_codeText, _msgText]
	if _codeText != "":
		return "code_%s" % _codeText
	if _msgText != "":
		return _msgText
	return "raw:" + str(input)


# 从回调数据里读布尔 .
func ReadBool(source: Variant, keys: Array) -> bool:
	# 读到的字段值 .
	var _value: Variant = ReadValue(source, keys)
	return false if _value == null else bool(_value)


# 从回调数据里读字符串 .
func ReadString(source: Variant, keys: Array, fallback: String) -> String:
	# 读到的字段值 .
	var _value: Variant = ReadValue(source, keys)
	return fallback if _value == null else str(_value)


# 从字典或对象里按候选键取值 .
func ReadValue(source: Variant, keys: Array) -> Variant:
	if source is Dictionary:
		# 逐个候选键查找 .
		for _key in keys:
			if (source as Dictionary).has(_key):
				return (source as Dictionary)[_key]
		return null
	if source is Object:
		# 逐个候选键查找 .
		for _key in keys:
			# 字段值 .
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return _value
	return null


# 取 autoload 的 tt 节点 .
func ResolveTt() -> Node:
	# 主循环对象 .
	var _main := Engine.get_main_loop()
	if _main is SceneTree:
		return (_main as SceneTree).root.get_node_or_null("tt") as Node
	return null
