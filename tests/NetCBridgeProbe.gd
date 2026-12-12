extends Node

## C 路 Web 平台后端探针：假 tt 节点验证 login/show_reward_ad 走信号收口。
## 真抖音环境用官方 /root/tt；这里替换成同名形状的假节点，隔离 Addons。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetCBridgeProbe.tscn

const BACKEND_SCRIPT = preload("res://Assets/Scripts/Core/platform/WebPlatformBackend.gd")

var passCount := 0
var fail := 0


class FakeLoginTask extends RefCounted:
	signal success(res)
	signal fail(res)
	var mode := "ok"

	func Invoke() -> void:
		EmitResult()

	func EmitResult() -> void:
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree != null:
			await _tree.process_frame
		if mode == "ok":
			success.emit({"code": "fakeCode", "anonymous_code": "fakeAnon"})
		else:
			fail.emit({"err_msg": "fakeFail"})


class FakeAd extends Node:
	signal onLoad
	signal onClose(input)
	signal onError(input)

	var mode := "ok"
	var loaded := false
	var shownAfterLoad := false

	func Load() -> void:
		EmitLoad()

	func EmitLoad() -> void:
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree != null:
			await _tree.process_frame
		loaded = true
		onLoad.emit()

	func Show() -> void:
		shownAfterLoad = loaded
		EmitClose()

	func EmitClose() -> void:
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree != null:
			await _tree.process_frame
		if mode == "error":
			onError.emit({"errMsg": "fakeAdFail"})
		elif mode == "notEnded":
			onClose.emit({"isEnded": false})
		else:
			onClose.emit({"isEnded": true})


class FakeTT extends Node:
	var loginMode := "ok"
	var adMode := "ok"
	var lastUnit := ""
	var lastAd: FakeAd = null

	func IsRunInTt() -> bool:
		return true

	func LoginAsync() -> Variant:
		var _task := FakeLoginTask.new()
		_task.mode = loginMode
		return _task

	func CreateRewardedVideoAd(params: Dictionary) -> Node:
		lastUnit = str(params.get("adUnitId", ""))
		lastAd = FakeAd.new()
		lastAd.mode = adMode
		add_child(lastAd)
		return lastAd


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _fake := FakeTT.new()
	add_child(_fake)
	var _backend: Variant = BACKEND_SCRIPT.new()
	_backend.ttNode = _fake
	_backend.Setup({"rewardAdUnitId": "unitReward"})

	Check(bool(_backend.IsAvailable()), "假 tt 节点下 is_available=true")

	var _loginOk: Dictionary = await _backend.Login()
	Check(bool(_loginOk.get("ok", false)), "login 成功回调触发")
	Check(str(_loginOk.get("code", "")) == "fakeCode", "code 透传")
	Check(str(_loginOk.get("anonymousCode", "")) == "fakeAnon", "anonymous_code 透传")
	Check(str(_loginOk.get("error", "")) != "loginTimeout", "不是超时兜底")

	_fake.loginMode = "fail"
	var _loginFail: Dictionary = await _backend.Login()
	Check(not bool(_loginFail.get("ok", true)) and str(_loginFail.get("error", "")) == "fakeFail", "login 失败回调触发")

	var _adOk: Dictionary = await _backend.ShowRewardAd()
	Check(bool(_adOk.get("ok", false)) and bool(_adOk.get("rewarded", false)), "广告 onClose 成功回调")
	Check(_fake.lastUnit == "unitReward", "广告位 ID 从 config 读")
	Check(_fake.lastAd != null and _fake.lastAd.shownAfterLoad, "先 load→onLoad 再 show")

	_fake.adMode = "notEnded"
	var _adEarly: Dictionary = await _backend.ShowRewardAd()
	Check(bool(_adEarly.get("ok", false)) and not bool(_adEarly.get("rewarded", true)), "未看完 isEnded=false 不透发奖励")

	_fake.adMode = "error"
	var _adError: Dictionary = await _backend.ShowRewardAd()
	Check(not bool(_adError.get("ok", true)) and str(_adError.get("error", "")) == "fakeAdFail", "广告 onError 失败回调")

	_fake.adMode = "ok"
	var _adOverride: Dictionary = await _backend.ShowRewardAd("unitOverride")
	Check(bool(_adOverride.get("ok", false)) and _fake.lastUnit == "unitOverride", "显式 ad_unit_id 覆盖 config")

	var _emptyBackend: Variant = BACKEND_SCRIPT.new()
	_emptyBackend.ttNode = _fake
	_emptyBackend.Setup({})
	var _missing: Dictionary = await _emptyBackend.ShowRewardAd()
	Check(not bool(_missing.get("ok", true)) and str(_missing.get("error", "")) == "missingAdUnit", "空广告位返回 missing_ad_unit")

	print("[NETC_BRIDGE] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
