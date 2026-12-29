extends Node

## 主管衔接总审探针：跑**真实装配链**（Kernel.Account.Login → Kernel.Saves.LoadRemote →
## flush_async → 真服务器），不用任何桩。前置条件：XunHuanServer 已在 127.0.0.1:8791 起 mock 模式。
##   cd E:/GodotProject/WebGameGD/XunHuanServer && node src/server.js
##   Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetZFullChainProbe.tscn
## 判据只看调用结果与服务器回读，不看墙钟（限频窗口 5 秒是服务器护栏，必须真等）。

const MARKER_PREFIX := "e2e_"

var passCount := 0
var fail := 0
var states: Array = []
var errors: Array = []


func _ready() -> void:
	await Run()


func Run() -> void:
	var _filesBefore := SaveFiles()
	CaseAssembly()
	SubscribeNetwork()
	var _loginOk := await CaseLogin()
	if not _loginOk:
		Finish(_filesBefore)
		return
	await CaseLoadRemote()
	await CaseUploadAndWhitelist()
	await CaseServerGuardrails()
	await CaseRateLimitedNoLoss()
	await CaseConflictLastWriterWins()
	CaseSocialDisabled()
	CaseAdsAndQuit()
	await CaseBootOrder()
	Finish(_filesBefore)


## 底座级：boot 之前四个服务就必须在表里，且模块零装载。
func CaseAssembly() -> void:
	print("---- 底座级装配 ----")
	Check("boot前模块零装载", Kernel.ActiveModules().is_empty())
	Check("net已注册", Kernel.Services.Has(ConstDefine.SERVICE_NET))
	Check("social已注册", Kernel.Services.Has(ConstDefine.SERVICE_SOCIAL))
	Check("account已注册", Kernel.Services.Has(ConstDefine.SERVICE_ACCOUNT))
	Check("ads已注册", Kernel.Services.Has(ConstDefine.SERVICE_ADS))
	var _net: Node = Kernel.Net
	for _method in ["Login", "GetSave", "PutSave", "ClearAuth", "IsAuthed", "AuthUid"]:
		Check("net六方法_" + _method, _net.has_method(_method))
	var _social: Node = Kernel.Social
	for _method in ["ChatSend", "ChatSubscribe", "ChatUnsubscribe", "ChatHistory", "RankSubmit", "RankTop", "MailList", "MailClaim"]:
		Check("social八接口_" + _method, _social.has_method(_method))
	var _network: Dictionary = Kernel.Config.Config().get("network", {})
	Check("offline_queue已删", not _network.has("offlineQueue"))
	Check("base_url已填", str(_network.get("baseUrl", "")) != "")
	Check("存档路径是remote", Kernel.Saves.SavePath() == "remote://save")


func SubscribeNetwork() -> void:
	Kernel.Events.Subscribe(Topics.NETWORK_STATE, OnNetState, 0, false, self)
	Kernel.Events.Subscribe(Topics.NETWORK_ERROR, OnNetError, 0, false, self)


func OnNetState(payload: Variant) -> void:
	if payload is Dictionary:
		states.append(str((payload as Dictionary).get("state", "")))


func OnNetError(payload: Variant) -> void:
	if payload is Dictionary:
		errors.append(str((payload as Dictionary).get("error", "")))


func CaseLogin() -> bool:
	print("---- 登录链 C→A→D ----")
	var _beforeStates := states.size()
	var _beforeErrors := errors.size()
	var _result: Dictionary = await Kernel.Account.Login()
	var _ok := bool(_result.get("ok", false))
	Check("loginOk", _ok)
	if not _ok:
		print("  login error=", str(_result.get("error", "")), "（服务器起了吗？MOCK_LOGIN=1 吗？）")
		return false
	Check("mock_uid逐字", int(_result.get("uid", 0)) == 1000000000001)
	Check("token非空", str(_result.get("token", "")).length() > 0)
	Check("壳含save_rev", _result.has("saveRev"))
	Check("壳含has_save", _result.has("hasSave"))
	Check("account已登录", Kernel.Account.IsLoggedIn())
	Check("account_uid一致", Kernel.Account.Uid() == int(_result.get("uid", 0)))
	Check("net已鉴权", Kernel.Net.IsAuthed())
	Check("net_auth_uid一致", Kernel.Net.AuthUid() == Kernel.Account.Uid())
	var _newStates: Array = states.slice(_beforeStates)
	Check("authed恰好派发一次", _newStates.count("authed") == 1)
	Check("登录期零NETWORK_ERROR", errors.size() == _beforeErrors)
	return true


func CaseLoadRemote() -> void:
	print("---- 拉档链 B→A→D ----")
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("loadRemoteOk", bool(_result.get("ok", false)))
	Check("壳含created", _result.has("created"))
	Check("壳含save_rev", _result.has("saveRev"))
	Check("rev与壳一致", Kernel.Saves.SaveRev == int(_result.get("saveRev", -1)))
	Check("拉档后不dirty", not Kernel.Saves.Dirty)
	for _key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "settings", "version"]:
		Check("内存有白名单键_" + str(_key), Kernel.Saves.Data.has(_key))
	Check("battlefield只在内存", Kernel.Saves.Data.has("battlefield"))


func CaseUploadAndWhitelist() -> void:
	print("---- 上传链 + 白名单 + 迁移号 ----")
	var _marker := MARKER_PREFIX + str(Time.get_ticks_msec())
	var _revBefore := Kernel.Saves.SaveRev
	Kernel.Saves.SetValue("profile/name", _marker)
	Check("改后dirty", Kernel.Saves.Dirty)
	var _result: Dictionary = await Kernel.Saves.FlushAsync()
	Check("flushAsyncOk", bool(_result.get("ok", false)))
	Check("真上传了", bool(_result.get("uploaded", false)))
	Check("rev递增", Kernel.Saves.SaveRev > _revBefore)
	Check("上传后不dirty", not Kernel.Saves.Dirty)
	var _pulled: Dictionary = await Kernel.Net.GetSave()
	Check("服务器回读ok", bool(_pulled.get("ok", false)))
	var _cloud: Dictionary = _pulled.get("data", {})
	Check("服务器rev一致", int(_pulled.get("saveRev", -1)) == Kernel.Saves.SaveRev)
	Check("服务器收到marker", str((_cloud.get("profile", {}) as Dictionary).get("name", "")) == _marker)
	Check("服务器无battlefield", not _cloud.has("battlefield"))
	Check("服务器带version", int(_cloud.get("version", 0)) == SaveStore.SAVE_VERSION)
	for _key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "settings"]:
		Check("服务器有白名单键_" + str(_key), _cloud.has(_key))
	var _idle: Dictionary = await Kernel.Saves.FlushAsync()
	Check("无改动不重复上传", bool(_idle.get("ok", false)) and not bool(_idle.get("uploaded", true)))


## 真服务器护栏：429 限频与 409 rev 冲突都必须原样透传到调用方。
## 服务器先判 rev 再判限频，所以 409 不受 5 秒窗口影响；429 必须紧跟一次成功 PUT。
func CaseServerGuardrails() -> void:
	print("---- 服务器护栏 429 / 409 ----")
	var _body: Dictionary = Kernel.Saves.UploadBody()
	var _limited: Dictionary = await Kernel.Net.PutSave(Kernel.Saves.SaveRev, _body)
	Check("紧接PUT吃429", not bool(_limited.get("ok", true)) and str(_limited.get("error", "")) == "rateLimited")
	var _stale: Dictionary = await Kernel.Net.PutSave(0, _body)
	Check("旧rev吃409", not bool(_stale.get("ok", true)) and str(_stale.get("error", "")) == "revConflict")
	Check("409带服务器rev", int(_stale.get("saveRev", -1)) == Kernel.Saves.SaveRev)
	var _pulled: Dictionary = await Kernel.Net.GetSave()
	Check("护栏未改服务器rev", int(_pulled.get("saveRev", -1)) == Kernel.Saves.SaveRev)


## docs/网络模块设计.md「排队不丢」：429 之后客户端必须自己续传到成功，不能等玩家再操作。
func CaseRateLimitedNoLoss() -> void:
	print("---- 429 排队不丢（真等限频窗口）----")
	var _marker := MARKER_PREFIX + "rate_" + str(Time.get_ticks_msec())
	Kernel.Saves.SetValue("flags/e2e_rate", _marker)
	var _result: Dictionary = await Kernel.Saves.FlushAsync()
	Check("限频后仍传成功", bool(_result.get("ok", false)))
	Check("限频后不dirty", not Kernel.Saves.Dirty)
	var _pulled: Dictionary = await Kernel.Net.GetSave()
	var _cloud: Dictionary = _pulled.get("data", {})
	Check("服务器收到限频后的改动", str((_cloud.get("flags", {}) as Dictionary).get("e2eRate", "")) == _marker)


## docs/网络模块设计.md「最后写入者胜」：409 后 GET 覆盖本地，不合并。
## 这里如实断言本地那次改动被丢掉——这是定案语义，不是 bug，别改成"保留本地"。
func CaseConflictLastWriterWins() -> void:
	print("---- 409 最后写入者胜 ----")
	var _cloudName := str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", ""))
	var _serverRev := Kernel.Saves.SaveRev
	Kernel.Saves.SaveRev = 0
	Kernel.Saves.SetValue("profile/name", "本地必输")
	var _result: Dictionary = await Kernel.Saves.FlushAsync()
	Check("冲突后仍ok", bool(_result.get("ok", false)))
	Check("冲突标记", bool(_result.get("conflict", false)))
	Check("rev跟服务器", Kernel.Saves.SaveRev == _serverRev)
	Check("本地改动被覆盖", str((Kernel.Saves.Data.get("profile", {}) as Dictionary).get("name", "")) == _cloudName)
	Check("覆盖后不dirty", not Kernel.Saves.Dirty)


func CaseSocialDisabled() -> void:
	print("---- 功能开关（一期：公屏聊天开，其余关） ----")
	Check("chat开", Kernel.Social.IsEnabled("chat"))
	for _feature in ["rank", "mail", "achievementOnline"]:
		Check("默认关_" + _feature, not Kernel.Social.IsEnabled(_feature))
	var _sent: Dictionary = Kernel.Social.ChatSend("你好")
	Check("chatSend不再disabled", str(_sent.get("error", "")) != "disabled")
	Kernel.Social.ChatSubscribe(7)
	Check("订阅记录频道7", Kernel.Social.ActiveChannel() == 7)
	Kernel.Social.ChatUnsubscribe()
	Check("退订清频道", Kernel.Social.ActiveChannel() == -1)
	var _submitted: Dictionary = Kernel.Social.RankSubmit(100, "level")
	Check("rankSubmitDisabled", str(_submitted.get("error", "")) == "disabled")
	var _claimed: Dictionary = Kernel.Social.MailClaim("m1")
	Check("mailClaimDisabled", str(_claimed.get("error", "")) == "disabled")
	Check("chat_history空", Kernel.Social.ChatHistory(0, 10).is_empty())
	Check("rank_top空", Kernel.Social.RankTop("level", 10).is_empty())
	Check("mail_list空", Kernel.Social.MailList().is_empty())
	var _channel := Kernel.Social.ChannelIdFor(Kernel.Account.Uid())
	Check("频道在0..63", _channel >= 0 and _channel < 64)
	Check("频道可复算", _channel == Kernel.Social.ChannelIdFor(Kernel.Account.Uid()))


func CaseAdsAndQuit() -> void:
	print("---- 广告底座 + 关窗上传 ----")
	Check("ads非空", Kernel.Ads != null)
	Check("ads未暂停", not Kernel.Ads.IsPaused())
	Check("ads不忙", not Kernel.Ads.IsBusy())
	Check("关窗自己接管", get_tree().auto_accept_quit == false)
	Check("关窗有超时兜底", Kernel.QUIT_FLUSH_TIMEOUT > 0.0)
	var _tt: Node = get_node_or_null("/root/tt")
	Check("tt单例在", _tt != null)


## 登录/拉档已移到登录页（账号密码/手机验证码/抖音一键任选后拉档）；boot 只装底座。
## 本探针在 boot 前自行走 account.login → load_remote，等于登录页做完后的状态；
## 校验点不变：boot 装载模块后底座服务不许被覆盖，已鉴权态必须原样保留。
func CaseBootOrder() -> void:
	print("---- boot 次序 ----")
	var _bootOk: bool = await Kernel.Boot()
	Check("boot返回true", _bootOk)
	Check("boot后模块非空", not Kernel.ActiveModules().is_empty())
	Check("boot后net仍在表", Kernel.Services.Has(ConstDefine.SERVICE_NET))
	Check("boot后net仍是同一个", Kernel.Services.Require(ConstDefine.SERVICE_NET) == Kernel.Net)
	Check("boot后仍鉴权", Kernel.Net.IsAuthed())


func Finish(filesBefore: Array) -> void:
	var _filesAfter := SaveFiles()
	Check("不产生本地存档文件", _filesAfter == filesBefore)
	Check("没有slot_0.json", not _filesAfter.has("slot_0.json") or filesBefore.has("slot_0.json"))
	print("NETZ_FULLCHAIN_PASS=%d FAIL=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func SaveFiles() -> Array:
	var _names: Array = []
	var _dir := DirAccess.open("user://saves")
	if _dir == null:
		return _names
	_dir.list_dir_begin()
	var _entry := _dir.get_next()
	while _entry != "":
		if not _dir.current_is_dir():
			_names.append(_entry)
		_entry = _dir.get_next()
	_dir.list_dir_end()
	_names.sort()
	return _names


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1