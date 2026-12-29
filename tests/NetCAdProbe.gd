extends Node

## C 路广告探针：mock 路径验预加载/show/重试/前后 flush/发奖幂等/缺 ID/暂停。
## 真机展示与 ttsdk 回调不在 headless 验证范围（留给用户实机）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetCAdProbe.tscn

const AD_SERVICE_SCRIPT = preload("res://Assets/Scripts/Core/platform/AdService.gd")
const DATA_SERVICE_SCRIPT = preload("res://Assets/Scripts/Data/DataService.gd")
const TACTICS_VIEW_SCENE = preload("res://Assets/Resources/UI/Battle/TacticsView.tscn")
const WORLD_LOADER_SCRIPT = preload("res://Assets/Scripts/Adventure/WorldLoader.gd")
const REVIVE_AD_STUB = preload("res://tests/ReviveAdStub.gd")

const AD_CONFIG := {
	"platform": {
		"rewardAdUnitId": "unitReward",
		"interstitialAdUnitId": "unitInter",
		"bannerAdUnitId": "unitBanner",
	},
}

var passCount := 0
var fail := 0


class FakeSave extends RefCounted:
	var flushes := 0

	func Flush() -> bool:
		flushes += 1
		return true


class FakeKernel extends Node:
	var Saves: Variant = null


class FakeData extends DataService:
	var added := 0

	func AddItem(_defId: String, qty: int = 1, _targetSlot: int = -1) -> Dictionary:
		added += qty
		return {"ok": true}

	func CountItem(_defId: String) -> int:
		return 0

	func IsFeatherRemote() -> bool:
		return false

	func ClaimFeatherAdRewardAsync(_requestId: String = "") -> Dictionary:
		await DataAuthority.YieldAsync()
		AddItem("羽毛", 1)
		return {"ok": true, "granted": 1, "balance": added}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	await TestRewardedSuccess()
	await TestAsyncRewardBeforeFlush()
	await TestDuplicateClose()
	await TestMissingUnit()
	await TestMockFallback()
	await TestRetryThenSuccess()
	await TestRetryExhausted()
	await TestInterstitial()
	await TestBanner()
	await TestPauseResume()
	await TestPreload()
	await TestReviveAdRewardGate()
	print("[NETC_AD] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestRewardedSuccess() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _granted: Array = []
	var _signalIds: Array = []
	_service.SetRewardHandler(func(rid): _granted.append(rid))
	_service.RewardGranted.connect(func(rid): _signalIds.append(rid))
	var _result: Dictionary = await _service.ShowRewarded("r1")
	Check(bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false)), "激励视频 mock 成功并发奖")
	Check(int(_result.get("attempts", 0)) == 1, "成功路径 attempts=1")
	Check(str(_result.get("mode", "")) == "mock", "桌面走 mock 路径")
	Check(_save.flushes == 2, "展示前后各 flush 一次")
	Check(_granted.size() == 1 and str(_granted[0]) == "r1", "奖励回调恰好一次")
	Check(_signalIds.size() == 1 and str(_signalIds[0]) == "r1", "reward_granted 信号一次")
	Check(not _service.IsBusy(), "完成后 is_busy=false")


func TestAsyncRewardBeforeFlush() -> void:
	var _events: Array = []
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _onFlush := func() -> void:
		_events.append("flush")
	var _saveObj := RecordingSave.new(_events)
	_service.kernel.Saves = _saveObj
	_service.SetRewardHandler(func(_rid: String) -> void:
		_events.append("rewardStart")
		await get_tree().process_frame
		await get_tree().process_frame
		_events.append("rewardDone")
	)
	var _result: Dictionary = await _service.ShowRewarded("asyncR1")
	Check(bool(_result.get("ok", false)) and bool(_result.get("granted", false)), "异步发奖回调激励成功")
	var _doneIdx := _events.find("rewardDone")
	var _lastFlushIdx := _events.rfind("flush")
	Check(_doneIdx >= 0 and _lastFlushIdx > _doneIdx, "异步发奖完成后才执行最终 FlushSave")
	Check(not _service.IsBusy(), "异步发奖完成后才释放 busy")


class RecordingSave extends RefCounted:
	var logRef: Array
	var flushes := 0

	func _init(eventsRef: Array) -> void:
		logRef = eventsRef

	func Flush() -> bool:
		flushes += 1
		logRef.append("flush")
		return true


func TestDuplicateClose() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _granted: Array = []
	_service.SetRewardHandler(func(rid): _granted.append(rid))
	_service.SetMockResponses(["duplicateOk"])
	var _result: Dictionary = await _service.ShowRewarded("dup")
	Check(bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false)), "重复 onClose 仍成功一次")
	Check(_granted.size() == 1, "重复 onClose 只发一次奖")
	var _again: Dictionary = _service.GrantReward("dup")
	Check(bool(_again.get("ok", false)) and not bool(_again.get("granted", true)) and bool(_again.get("duplicate", false)), "重复 grant_reward 返回 duplicate")
	Check(_granted.size() == 1, "重复 grant 不再回调")


func TestMissingUnit() -> void:
	var _save := FakeSave.new()
	var _service := NewService({"platform": {}}, _save)
	var _rewarded: Dictionary = await _service.ShowRewarded("m1")
	var _inter: Dictionary = await _service.ShowInterstitial("m2")
	var _banner: Dictionary = _service.ShowBanner()
	var _preloadResult: Dictionary = _service.PreloadRewarded()
	Check(str(_rewarded.get("error", "")) == "missingAdUnit", "激励视频缺 ID 返回 missing_ad_unit")
	Check(str(_inter.get("error", "")) == "missingAdUnit", "插屏缺 ID 返回 missing_ad_unit")
	Check(str(_banner.get("error", "")) == "missingAdUnit", "banner 缺 ID 返回 missing_ad_unit")
	Check(str(_preloadResult.get("error", "")) == "missingAdUnit", "预加载缺 ID 返回 missing_ad_unit")
	Check(_save.flushes == 0, "缺 ID 不展示不 flush")


## 开发/桌面联调：空广告位 + ad_mock_fallback=true 时，mock 路径照样成功并发奖。
func TestMockFallback() -> void:
	var _save := FakeSave.new()
	var _service := NewService({"platform": {"adMockFallback": true}}, _save)
	var _result: Dictionary = await _service.ShowRewarded("mf1")
	Check(bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false)), "空ID+mock兜底：激励成功并发奖")
	Check(str(_result.get("mode", "")) == "mock", "空ID+mock兜底走 mock")


func TestRetryThenSuccess() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _granted: Array = []
	_service.SetRewardHandler(func(rid): _granted.append(rid))
	_service.SetMockResponses(["error", "error", "ok"])
	var _result: Dictionary = await _service.ShowRewarded("retry1")
	Check(bool(_result.get("ok", false)) and bool(_result.get("granted", false)), "失败重试后成功")
	Check(int(_result.get("attempts", 0)) == 3, "重试到第 3 次成功")
	Check(_save.flushes == 2, "重试链只前后各 flush 一次")
	Check(_granted.size() == 1, "重试成功只发一次奖")


func TestRetryExhausted() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _granted: Array = []
	var _failed: Array = []
	_service.SetRewardHandler(func(rid): _granted.append(rid))
	_service.AdFailed.connect(func(kind, error): _failed.append({"kind": kind, "error": error}))
	_service.SetMockResponses(["error", "error", "error", "ok"])
	var _result: Dictionary = await _service.ShowRewarded("retry2")
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "mockAdError", "三次失败返回 mock_ad_error")
	Check(int(_result.get("attempts", 0)) == 3, "最多尝试 3 次")
	Check(_granted.is_empty(), "失败不发奖")
	Check(_save.flushes == 2, "失败也只前后各 flush 一次")
	Check(_failed.size() == 1 and str(_failed[0].get("kind", "")) == "rewarded", "ad_failed 信号一次")


func TestInterstitial() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _result: Dictionary = await _service.ShowInterstitial("i1")
	Check(bool(_result.get("ok", false)) and bool(_result.get("closed", false)), "插屏 mock 成功")
	Check(int(_result.get("attempts", 0)) == 1, "插屏 attempts=1")
	Check(_save.flushes == 2, "插屏前后各 flush 一次")


func TestBanner() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _result: Dictionary = _service.ShowBanner()
	Check(bool(_result.get("ok", false)) and str(_result.get("mode", "")) == "mock", "banner mock 成功")
	Check(_save.flushes == 2, "banner 展示前后各 flush 一次")
	_service.HideBanner()
	Check(true, "hide_banner 不报错")


func TestPauseResume() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	_service.Pause()
	Check(_service.IsPaused(), "pause 后 is_paused=true")
	var _blocked: Dictionary = await _service.ShowRewarded("p1")
	Check(str(_blocked.get("error", "")) == "adPaused", "暂停时展示返回 ad_paused")
	Check(_save.flushes == 0, "暂停时不 flush")
	_service.Resume()
	Check(not _service.IsPaused(), "resume 后 is_paused=false")
	var _allowed: Dictionary = await _service.ShowRewarded("p1")
	Check(bool(_allowed.get("ok", false)) and bool(_allowed.get("granted", false)), "恢复后正常展示发奖")
	Check(_save.flushes == 2, "恢复后前后各 flush 一次")


func TestPreload() -> void:
	var _save := FakeSave.new()
	var _service := NewService(AD_CONFIG, _save)
	var _rewarded: Dictionary = await _service.PreloadRewarded()
	var _inter: Dictionary = await _service.PreloadInterstitial()
	Check(bool(_rewarded.get("ok", false)) and bool(_rewarded.get("loaded", false)), "激励视频预加载（mock）")
	Check(bool(_inter.get("ok", false)) and bool(_inter.get("loaded", false)), "插屏预加载（mock）")


func TestReviveAdRewardGate() -> void:
	var _originalAds: Object = Kernel.Ads
	var _hadData: bool = Kernel.Services.Has(ConstDefine.SERVICE_DATA)
	var _originalData: Variant = Kernel.Services.GetService(ConstDefine.SERVICE_DATA)
	var _ads := REVIVE_AD_STUB.new()
	add_child(_ads)
	Kernel.Ads = _ads
	var _data := FakeData.new()
	Kernel.Services.Register(ConstDefine.SERVICE_DATA, _data)
	var _tactics := TACTICS_VIEW_SCENE.instantiate()
	var _world := WORLD_LOADER_SCRIPT.new()
	add_child(_tactics)
	add_child(_world)

	_ads.Responses = [
		{"ok": true, "rewarded": false, "granted": false},
		{"ok": true, "rewarded": false, "granted": false},
	]
	await _tactics.OnFeatherAdConfirmed()
	await _world.OnPendingFeatherAd(null)
	Check(_data.added == 0, "广告未看完时两个复活入口都不发羽毛")

	_data.added = 0
	_ads.Responses = [
		{"ok": true, "rewarded": true, "granted": false, "duplicate": true},
		{"ok": true, "rewarded": true, "granted": false, "duplicate": true},
	]
	await _tactics.OnFeatherAdConfirmed()
	await _world.OnPendingFeatherAd(null)
	Check(_data.added == 0, "重复发奖结果不再次增加羽毛")

	_data.added = 0
	_ads.Responses = [
		{"ok": true, "rewarded": true, "granted": true},
		{"ok": true, "rewarded": true, "granted": true},
	]
	await _tactics.OnFeatherAdConfirmed()
	await _world.OnPendingFeatherAd(null)
	Check(_data.added == 2, "完整成功结果每个入口只发一个羽毛")
	Check(_ads.resolvedRequestIds.size() == 6 and _ads.resolvedRequestIds[0] != _ads.resolvedRequestIds[1] and _ads.resolvedRequestIds[2] != _ads.resolvedRequestIds[3] and _ads.resolvedRequestIds[4] != _ads.resolvedRequestIds[5],
		"复活广告不复用固定 request_id")

	_tactics.queue_free()
	_world.queue_free()
	_ads.queue_free()
	Kernel.Ads = _originalAds
	if _hadData:
		Kernel.Services.Register(ConstDefine.SERVICE_DATA, _originalData)
	else:
		Kernel.Services.Unregister(ConstDefine.SERVICE_DATA)


func NewService(config: Dictionary, save: Object) -> Object:
	var _kernel: Variant = FakeKernel.new()
	_kernel.Saves = save
	var _service: Object = AD_SERVICE_SCRIPT.new()
	add_child(_service as Node)
	_service.Setup(_kernel, config)
	return _service


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
