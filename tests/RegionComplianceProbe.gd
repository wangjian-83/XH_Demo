extends Node

## 区域与合规探针：验证 ConfigDB.ApplyRegionAndCompliance / PlatformBridge 合规查询 / Login 实名闸门与真实平台覆盖文件 .
## 网络地址仅用探针内注入的 .test 保留域模拟值，不修改 game.json 开发态字段，也不发起真实网络请求 .

const CONFIG_SCRIPT := preload("res://Assets/Scripts/Core/data/ConfigDB.gd")
const BRIDGE_SCRIPT := preload("res://Assets/Scripts/Core/platform/PlatformBridge.gd")
const LOGIN_SCENE := preload("res://Assets/Scene/Login/login.tscn")

const GAME_JSON_PATH := "res://Assets/Config/game.json"
const TIKTOK_JSON_PATH := "res://Assets/Config/platform/tiktok.json"
const TAPTAP_JSON_PATH := "res://Assets/Config/platform/taptap.json"

# 通过项数 .
var passCount := 0
# 失败项数 .
var failCount := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	# 备份平台桥原始配置 , 结束前恢复 .
	var _prevPlatformConfig: Dictionary = (Kernel.Platform.gameConfig as Dictionary).duplicate(true)
	var _cnCfg := TestApplyRegionAndCompliance()
	TestPlatformBridgeCompliance(_cnCfg)
	await TestLoginRealnameGate(_cnCfg)
	TestRealPlatformOverlays()

	# 恢复平台桥并释放登录节点 .
	if is_instance_valid(Kernel) and Kernel.Platform != null:
		Kernel.Platform.call("Setup", _prevPlatformConfig)
	await get_tree().process_frame
	print("[REGION_COMPLIANCE] RESULT pass=%d fail=%d" % [passCount, failCount])
	get_tree().quit(0 if failCount == 0 else 1)


# 构造带模拟节点的区域表 , 键名与 game.json 的 regions 结构一致 .
func BuildSimRegions() -> Dictionary:
	return {
		"cn": {
			"zoneId": "main",
			"requireRealname": true,
			"requireContentAudit": true,
			"baseUrl": "http://cn-sim.test:18080",
			"wsUrl": "ws://cn-sim.test:18080/ws",
			"cdnBaseUrl": "http://cn-cdn.test:18080",
		},
		"global": {
			"zoneId": "global",
			"requireRealname": false,
			"requireContentAudit": false,
			"baseUrl": "http://global-sim.test:18081",
			"wsUrl": "ws://global-sim.test:18081/ws",
			"cdnBaseUrl": "http://global-cdn.test:18081",
		},
	}


# 测试 ConfigDB.ApplyRegionAndCompliance 的国内/海外/优先级规则 , 返回国内生效配置供后续用例复用 .
func TestApplyRegionAndCompliance() -> Dictionary:
	# 读取真实 game.json 作为底包 .
	var _db: RefCounted = CONFIG_SCRIPT.new()
	var _rawBase: Dictionary = (_db.call("LoadJson", GAME_JSON_PATH, {}) as Dictionary).duplicate(true)
	Check(not _rawBase.is_empty(), "真实 game.json 读取成功")

	# 国内基础配置 : region=cn , regions.cn 带模拟地址 .
	var _cnBase: Dictionary = _rawBase.duplicate(true)
	_cnBase["region"] = "cn"
	_cnBase["regions"] = BuildSimRegions()
	var _cnCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_cnBase)
	# 合规段与网络段 .
	var _cnCompliance: Dictionary = _cnCfg.get("compliance", {}) as Dictionary
	var _cnNetwork: Dictionary = _cnCfg.get("network", {}) as Dictionary
	var _cnRegion: Dictionary = (BuildSimRegions()["cn"] as Dictionary)
	Check(str(_cnCfg.get("region", "")) == "cn", "国内配置 region == cn")
	Check(bool(_cnCompliance.get("requireRealname", false)) == true, "国内配置 requireRealname == true")
	Check(bool(_cnCompliance.get("requireContentAudit", false)) == true, "国内配置 requireContentAudit == true")
	Check(str(_cnNetwork.get("baseUrl", "")) == str(_cnRegion.get("baseUrl", "")), "国内 network.baseUrl 命中 regions.cn.baseUrl")
	Check(str(_cnNetwork.get("wsUrl", "")) == str(_cnRegion.get("wsUrl", "")), "国内 network.wsUrl 命中 regions.cn.wsUrl")
	Check(str(_cnNetwork.get("zoneId", "")) == "main", "国内 network.zoneId == main")
	Check(str(_cnCfg.get("cdnBaseUrl", "")) == str(_cnRegion.get("cdnBaseUrl", "")), "国内顶层 cdnBaseUrl 命中 regions.cn.cdnBaseUrl")

	# 海外覆盖 : base 仍为 cn , overlay 指定 region=global 切到海外节点 .
	var _globalCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_cnBase, {"region": "global"})
	var _globalCompliance: Dictionary = _globalCfg.get("compliance", {}) as Dictionary
	var _globalNetwork: Dictionary = _globalCfg.get("network", {}) as Dictionary
	var _globalRegion: Dictionary = (BuildSimRegions()["global"] as Dictionary)
	Check(str(_globalCfg.get("region", "")) == "global", "海外 overlay 生效后 region == global")
	Check(bool(_globalCompliance.get("requireRealname", true)) == false, "海外配置 requireRealname == false")
	Check(bool(_globalCompliance.get("requireContentAudit", true)) == false, "海外配置 requireContentAudit == false")
	Check(str(_globalNetwork.get("baseUrl", "")) == str(_globalRegion.get("baseUrl", "")), "海外 network.baseUrl 命中 regions.global.baseUrl 模拟节点")
	Check(str(_globalNetwork.get("wsUrl", "")) == str(_globalRegion.get("wsUrl", "")), "海外 network.wsUrl 命中 regions.global.wsUrl")
	Check(str(_globalNetwork.get("zoneId", "")) == "global", "海外 network.zoneId == global")

	# 归一与回退 : 大小写空白归一 , platform.region 优先于顶层 region , 空值回退 cn .
	var _normCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_cnBase, {"region": "  GLOBAL  "})
	Check(str(_normCfg.get("region", "")) == "global", "overlay.region 大小写与空白归一")
	var _platRegionBase: Dictionary = _cnBase.duplicate(true)
	_platRegionBase["platform"] = (_platRegionBase.get("platform", {}) as Dictionary).duplicate(true)
	(_platRegionBase["platform"] as Dictionary)["region"] = "global"
	var _platRegionCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_platRegionBase)
	Check(str(_platRegionCfg.get("region", "")) == "global", "platform.region 优先于顶层 region")
	_platRegionCfg = CONFIG_SCRIPT.ApplyRegionAndCompliance(_platRegionBase, {"region": "cn"})
	Check(str(_platRegionCfg.get("region", "")) == "cn", "overlay.region 优先于 platform.region")
	var _emptyRegionBase: Dictionary = _cnBase.duplicate(true)
	_emptyRegionBase["region"] = "   "
	_emptyRegionBase["platform"] = {}
	var _fallbackCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_emptyRegionBase, {"region": ""})
	Check(str(_fallbackCfg.get("region", "")) == "cn", "区域全空时回退 cn")

	# overlay.network 与 overlay.compliance 最高优先级覆盖 .
	var _overrideCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_cnBase, {
		"region": "global",
		"network": {"baseUrl": "http://override-sim.test:18090", "wsUrl": "", "zoneId": "customZone"},
		"compliance": {"requireRealname": true, "requireContentAudit": false},
	})
	var _overrideNetwork: Dictionary = _overrideCfg.get("network", {}) as Dictionary
	var _overrideCompliance: Dictionary = _overrideCfg.get("compliance", {}) as Dictionary
	Check(str(_overrideNetwork.get("baseUrl", "")) == "http://override-sim.test:18090", "overlay.network.baseUrl 覆盖区域地址")
	Check(str(_overrideNetwork.get("zoneId", "")) == "customZone", "overlay.network.zoneId 覆盖区域分区")
	Check(str(_overrideNetwork.get("wsUrl", "")) == str(_globalRegion.get("wsUrl", "")), "overlay.network.wsUrl 为空串时不覆盖区域 wsUrl")
	Check(bool(_overrideCompliance.get("requireRealname", false)) == true and bool(_overrideCompliance.get("requireContentAudit", true)) == false, "overlay.compliance 布尔值最高优先级生效")

	# 真实 game.json 新增字段存在且 regions 地址为空串（不硬编码真实节点） .
	var _realRegions: Dictionary = _rawBase.get("regions", {}) as Dictionary
	Check(str(_rawBase.get("region", "")) == "cn", "真实 game.json 顶层 region 为 cn")
	Check(_realRegions.has("cn") and _realRegions.has("global"), "真实 game.json regions 含 cn 与 global")
	Check(str((_realRegions.get("cn", {}) as Dictionary).get("baseUrl", "x")) == "" and str((_realRegions.get("global", {}) as Dictionary).get("baseUrl", "x")) == "", "真实 game.json regions 的 baseUrl 均为空串")
	return _cnCfg


# 测试 PlatformBridge 的 Region / RequireRealname / RequireContentAudit 只读查询 .
func TestPlatformBridgeCompliance(cnCfg: Dictionary) -> void:
	var _bridge: RefCounted = BRIDGE_SCRIPT.new()
	_bridge.call("Setup", cnCfg)
	Check(str(_bridge.call("Region")) == "cn", "PlatformBridge 国内 Region() == cn")
	Check(bool(_bridge.call("RequireRealname")) == true, "PlatformBridge 国内 RequireRealname() == true")
	Check(bool(_bridge.call("RequireContentAudit")) == true, "PlatformBridge 国内 RequireContentAudit() == true")

	var _globalCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(
		{"region": "cn", "compliance": {"requireRealname": true, "requireContentAudit": true}, "platform": {}, "network": {}},
		{"region": "global"}
	)
	_bridge.call("Setup", _globalCfg)
	Check(str(_bridge.call("Region")) == "global", "PlatformBridge 海外 Region() == global")
	Check(bool(_bridge.call("RequireRealname")) == false, "PlatformBridge 海外 RequireRealname() == false")
	Check(bool(_bridge.call("RequireContentAudit")) == false, "PlatformBridge 海外 RequireContentAudit() == false")

	# 缺省回退 : 无 compliance 段时按 Region() 推导 , 空 region 回退 cn .
	_bridge.call("Setup", {"region": "global", "platform": {}})
	Check(bool(_bridge.call("RequireRealname")) == false and bool(_bridge.call("RequireContentAudit")) == false, "PlatformBridge 缺 compliance 时海外默认 false/false")
	_bridge.call("Setup", {"region": "  ", "platform": {}})
	Check(str(_bridge.call("Region")) == "cn" and bool(_bridge.call("RequireRealname")) == true and bool(_bridge.call("RequireContentAudit")) == true, "PlatformBridge region 空回退 cn 且合规默认 true/true")


# 实例化真实 login.tscn , 切换 Kernel.Platform 验证 RequiresRealname() .
func TestLoginRealnameGate(cnCfg: Dictionary) -> void:
	var _globalCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(
		{"region": "cn", "compliance": {"requireRealname": true, "requireContentAudit": true}, "platform": {}, "network": {}},
		{"region": "global"}
	)
	var _login: Node = LOGIN_SCENE.instantiate()
	Check(_login != null, "真实 login.tscn 实例化成功")
	if _login == null:
		return
	add_child(_login)
	await get_tree().process_frame
	Check(_login.has_method("RequiresRealname"), "Login 提供 RequiresRealname 方法")

	Kernel.Platform.call("Setup", cnCfg)
	Check(bool(_login.call("RequiresRealname")) == true, "国内配置下 login.RequiresRealname() == true")

	Kernel.Platform.call("Setup", _globalCfg)
	Check(bool(_login.call("RequiresRealname")) == false, "海外配置下 login.RequiresRealname() == false")

	_login.queue_free()
	await get_tree().process_frame


# 验证真实 tiktok.json / taptap.json 经 ApplyRegionAndCompliance 合并后的平台段与合规开关 .
func TestRealPlatformOverlays() -> void:
	# 读取真实配置文件 .
	var _db: RefCounted = CONFIG_SCRIPT.new()
	var _base: Dictionary = _db.call("LoadJson", GAME_JSON_PATH, {}) as Dictionary
	var _tiktokOverlay: Dictionary = _db.call("LoadJson", TIKTOK_JSON_PATH, {}) as Dictionary
	var _taptapOverlay: Dictionary = _db.call("LoadJson", TAPTAP_JSON_PATH, {}) as Dictionary
	Check(not _tiktokOverlay.is_empty() and not _taptapOverlay.is_empty(), "tiktok.json 与 taptap.json 均存在且非空")

	# tiktok 覆盖 : 平铺合并进 platform , region=global , 合规全 false , mock 关闭 .
	var _tiktokCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_base, _tiktokOverlay)
	var _tiktokPlatform: Dictionary = _tiktokCfg.get("platform", {}) as Dictionary
	var _tiktokCompliance: Dictionary = _tiktokCfg.get("compliance", {}) as Dictionary
	Check(str(_tiktokPlatform.get("backend", "")) == "tiktok" and str(_tiktokPlatform.get("region", "")) == "global", "tiktok 覆盖后 backend=tiktok 且 platform.region=global")
	Check(str(_tiktokCfg.get("region", "")) == "global", "tiktok 覆盖后最终 region == global")
	Check(bool(_tiktokCompliance.get("requireRealname", true)) == false and bool(_tiktokCompliance.get("requireContentAudit", true)) == false, "tiktok 合并后合规开关均为 false")
	Check(bool(_tiktokPlatform.get("mockLogin", true)) == false and bool(_tiktokPlatform.get("forceMockLogin", true)) == false, "tiktok 覆盖 mockLogin / forceMockLogin 均为 false")

	# taptap 覆盖 : region=cn , 合规全 true , mock 关闭 .
	var _taptapCfg: Dictionary = CONFIG_SCRIPT.ApplyRegionAndCompliance(_base, _taptapOverlay)
	var _taptapPlatform: Dictionary = _taptapCfg.get("platform", {}) as Dictionary
	var _taptapCompliance: Dictionary = _taptapCfg.get("compliance", {}) as Dictionary
	Check(str(_taptapPlatform.get("backend", "")) == "taptap" and str(_taptapPlatform.get("region", "")) == "cn", "taptap 覆盖后 backend=taptap 且 platform.region=cn")
	Check(str(_taptapCfg.get("region", "")) == "cn", "taptap 覆盖后最终 region == cn")
	Check(bool(_taptapCompliance.get("requireRealname", false)) == true and bool(_taptapCompliance.get("requireContentAudit", false)) == true, "taptap 合并后合规开关均为 true")
	Check(bool(_taptapPlatform.get("mockLogin", true)) == false and bool(_taptapPlatform.get("forceMockLogin", true)) == false, "taptap 覆盖 mockLogin / forceMockLogin 均为 false")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		failCount += 1
		print("  FAIL " + label)
