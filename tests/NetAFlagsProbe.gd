extends Node

## A6 探针：功能开关已挪进可热更的 data/featureFlags.json；一期开公屏聊天，排行/邮箱/在线成就关闭。
## 真 Kernel（autoload，带真 config/Assets）验产品配置；桩 kernel/Assets 验 gateway 优先级与 game_config 回退。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetAFlagsProbe.tscn

const SOCIAL_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/SocialService.gd")
const FLAG_KEYS: Array = ["chatEnabled", "rankEnabled", "mailEnabled", "achievementOnline"]

var passCount := 0
var fail := 0


class FakeAssets extends RefCounted:
	var data: Variant = {}

	func LoadJson(_rel: String, _fallback: Variant = null) -> Variant:
		return data


class FakeKernel extends Node:
	var Assets: Variant = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestGameJsonUpdateOff()
	TestNetworkNodeFlagsRemoved()
	TestFeatureFlagsViaGateway()
	TestSocialReadsGateway()
	TestGatewayPriorityOverGameConfig()
	TestFallbackToGameConfig()
	print("[NETA_FLAGS] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestGameJsonUpdateOff() -> void:
	var _gameConfig: Dictionary = Kernel.Config.Config()
	var _updateCfg: Variant = _gameConfig.get("update", null)
	Check(_updateCfg is Dictionary, "game.json 有 update 节点")
	if not (_updateCfg is Dictionary):
		return
	var _updateDict := _updateCfg as Dictionary
	Check(not bool(_updateDict.get("enabled", true)), "update.enabled == false")
	Check(str(_updateDict.get("manifestUrl", "x")) == "", "update.manifest_url 已清空")
	Check(str(_gameConfig.get("cdnBaseUrl", "x")) == "", "顶层 cdn_base_url 已清空")
	Check(not bool(_updateDict.get("required", true)), "update.required 保持 false")
	Check(str(_updateDict.get("channel", "")) == "dev", "update.channel 保持 dev")


func TestNetworkNodeFlagsRemoved() -> void:
	var _gameConfig: Dictionary = Kernel.Config.Config()
	var _network: Variant = _gameConfig.get("network", null)
	Check(_network is Dictionary, "game.json 有 network 节点")
	if not (_network is Dictionary):
		return
	var _networkDict := _network as Dictionary
	for _key in FLAG_KEYS:
		Check(not _networkDict.has(_key), "network 节点已删除 " + str(_key))
	Check(str(_networkDict.get("baseUrl", "")) != "", "network.base_url 未被本批改动")


func TestFeatureFlagsViaGateway() -> void:
	var _flags: Variant = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	Check(_flags is Dictionary, "feature_flags.json 经 gateway 读到 Dictionary")
	if not (_flags is Dictionary):
		return
	var _flagsDict := _flags as Dictionary
	for _key in FLAG_KEYS:
		Check(_flagsDict.has(_key), "feature_flags 含 " + str(_key))
		# 一期开公屏聊天, 其余二期功能保持关闭 .
		var _expect: bool = str(_key) == "chatEnabled"
		Check(bool(_flagsDict.get(_key, not _expect)) == _expect, str(_key) + (" = true" if _expect else " = false"))


func TestSocialReadsGateway() -> void:
	var _service: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_service)
	_service.call("Setup", Kernel, {})
	Check(bool(_service.call("IsEnabled", "chat")) == true, "game_config 空，真 Kernel → chat 开")
	Check(bool(_service.call("IsEnabled", "rank")) == false, "game_config 空，真 Kernel → rank 关")
	Check(bool(_service.call("IsEnabled", "mail")) == false, "game_config 空，真 Kernel → mail 关")
	Check(bool(_service.call("IsEnabled", "achievementOnline")) == false, "game_config 空，真 Kernel → achievement_online 关")
	_service.queue_free()


func TestGatewayPriorityOverGameConfig() -> void:
	var _assets := FakeAssets.new()
	_assets.data = {"chatEnabled": false}
	var _kernel: Variant = FakeKernel.new()
	_kernel.Assets = _assets
	add_child(_kernel)
	var _service: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_service)
	_service.call("Setup", _kernel, {"chatEnabled": true})
	Check(bool(_service.call("IsEnabled", "chat")) == false, "gateway 有键时压过 game_config")
	_service.queue_free()
	_kernel.queue_free()


func TestFallbackToGameConfig() -> void:
	var _assets := FakeAssets.new()
	_assets.data = {}
	var _kernel: Variant = FakeKernel.new()
	_kernel.Assets = _assets
	add_child(_kernel)
	var _service: Node = SOCIAL_SERVICE_SCRIPT.new()
	add_child(_service)
	_service.call("Setup", _kernel, {"chatEnabled": true})
	Check(bool(_service.call("IsEnabled", "chat")) == true, "gateway 无该键时退回 game_config")
	Check(bool(_service.call("IsEnabled", "mail")) == false, "两边都没有时仍为 false")
	_service.queue_free()
	_kernel.queue_free()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
