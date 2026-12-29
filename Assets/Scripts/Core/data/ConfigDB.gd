# 配置库 , 负责读 JSON 配置并做内存缓存 .
class_name ConfigDB
extends RefCounted

# 已读配置缓存 , 键为路径 .
var cache: Dictionary = {}


# 读一个 JSON 配置文件 , 失败返回回退值 .
func LoadJson(path: String, fallback: Variant = null) -> Variant:
	if cache.has(path):
		return cache[path]
	if not FileAccess.file_exists(path):
		return fallback
	# 配置文本 .
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return fallback
	# JSON 解析器 .
	var _parser := JSON.new()
	# 解析返回码 .
	var _err := _parser.parse(_text)
	if _err != OK:
		push_error("JSON 解析失败 %s:%d %s" % [path, _parser.get_error_line(), _parser.get_error_message()])
		return fallback
	cache[path] = _parser.data
	return _parser.data


# 读游戏主配置 , 并按平台覆盖对应段 .
func Config() -> Dictionary:
	# 基础配置副本 .
	var _base: Dictionary = (LoadJson("res://Assets/Config/game.json", {}) as Dictionary).duplicate(true)
	# 平台标识 .
	var _platformId := str(_base.get("platformId", "desktop")).strip_edges()
	if _platformId.is_empty():
		_platformId = "desktop"
	# 平台覆盖配置 .
	var _overlay: Variant = LoadJson("res://Assets/Config/platform/%s.json" % _platformId, {})
	# 覆盖配置字典 , 非字典时为空表 .
	var _overlayDict: Dictionary = _overlay as Dictionary if _overlay is Dictionary else {}
	return ApplyRegionAndCompliance(_base, _overlayDict)


# 合并平台覆盖并应用区域网络与合规开关 , 纯静态不依赖实例状态 .
static func ApplyRegionAndCompliance(baseConfig: Dictionary, overlay: Dictionary = {}) -> Dictionary:
	# 结果配置深拷贝 .
	var _cfg: Dictionary = baseConfig.duplicate(true)
	# 平台段配置 , 保持平台平铺覆盖的既有行为 .
	var _platformCfg: Dictionary = {}
	if _cfg.get("platform") is Dictionary:
		_platformCfg = (_cfg["platform"] as Dictionary).duplicate(true)
	_platformCfg.merge(overlay, true)
	_cfg["platform"] = _platformCfg

	# 最终区域名 : overlay.region > platform.region > 顶层 region , 空值回退 cn .
	var _region := str(overlay.get("region", "")).strip_edges().to_lower()
	if _region.is_empty():
		_region = str(_platformCfg.get("region", "")).strip_edges().to_lower()
	if _region.is_empty():
		_region = str(_cfg.get("region", "cn")).strip_edges().to_lower()
	if _region.is_empty():
		_region = "cn"
	_cfg["region"] = _region

	# 区域节点表与当前区域条目 .
	var _regions: Dictionary = {}
	if _cfg.get("regions") is Dictionary:
		_regions = _cfg["regions"]
	# 当前区域配置条目 .
	var _regionCfg: Dictionary = {}
	if _regions.get(_region) is Dictionary:
		_regionCfg = _regions[_region]

	# 网络段配置 , 应用区域节点与 overlay.network 中的非空地址和分区 .
	var _network: Dictionary = {}
	if _cfg.get("network") is Dictionary:
		_network = (_cfg["network"] as Dictionary).duplicate(true)
	ApplyNonEmptyNetwork(_network, _regionCfg)
	if overlay.get("network") is Dictionary:
		ApplyNonEmptyNetwork(_network, overlay["network"])
	_cfg["network"] = _network
	# 区域 CDN 地址非空时覆盖顶层 CDN 地址 .
	if not str(_regionCfg.get("cdnBaseUrl", "")).strip_edges().is_empty():
		_cfg["cdnBaseUrl"] = _regionCfg["cdnBaseUrl"]

	# 合规开关 : 区域默认值 -> 同区域 baseConfig.compliance -> regions[_region] -> overlay.compliance .
	var _requireRealname := _region == "cn"
	var _requireContentAudit := _region == "cn"
	# baseConfig 原始区域名 , 与最终区域一致时才采用顶层默认合规表 .
	var _baseRegion := str(baseConfig.get("region", "cn")).strip_edges().to_lower()
	if _baseRegion.is_empty():
		_baseRegion = "cn"
	if _baseRegion == _region and baseConfig.get("compliance") is Dictionary:
		var _baseCompliance: Dictionary = baseConfig["compliance"]
		if _baseCompliance.has("requireRealname"):
			_requireRealname = bool(_baseCompliance["requireRealname"])
		if _baseCompliance.has("requireContentAudit"):
			_requireContentAudit = bool(_baseCompliance["requireContentAudit"])
	if _regionCfg.has("requireRealname"):
		_requireRealname = bool(_regionCfg["requireRealname"])
	if _regionCfg.has("requireContentAudit"):
		_requireContentAudit = bool(_regionCfg["requireContentAudit"])
	if overlay.get("compliance") is Dictionary:
		var _overlayCompliance: Dictionary = overlay["compliance"]
		if _overlayCompliance.has("requireRealname"):
			_requireRealname = bool(_overlayCompliance["requireRealname"])
		if _overlayCompliance.has("requireContentAudit"):
			_requireContentAudit = bool(_overlayCompliance["requireContentAudit"])
	_cfg["compliance"] = {
		"requireRealname": _requireRealname,
		"requireContentAudit": _requireContentAudit,
	}
	return _cfg


# 把来源字典里非空的 baseUrl / wsUrl / zoneId 覆盖进网络段 .
static func ApplyNonEmptyNetwork(networkCfg: Dictionary, sourceCfg: Dictionary) -> void:
	for _key in ["baseUrl", "wsUrl", "zoneId"]:
		if sourceCfg.has(_key) and not str(sourceCfg[_key]).strip_edges().is_empty():
			networkCfg[_key] = sourceCfg[_key]


# 读模块开关配置 .
func ModulesConfig() -> Dictionary:
	return LoadJson("res://Assets/Config/modules.json", {"enabled": [], "disabled": []}) as Dictionary


# 手动写入一份配置缓存 .
func CacheJson(path: String, value: Variant) -> void:
	cache[path] = value


# 清空配置缓存 .
func Clear() -> void:
	cache.clear()
