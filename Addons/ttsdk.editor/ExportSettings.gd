extends Object
class_name ExportSettings
class RemoteConfig extends RefCounted:
	var pluginDownloadEnabled := false
	var pluginDownloadUrl := ""
	var pluginVersion := ""
	var engineTemplates := {}
	
	func GetEngineTemplateNames() -> Array[String]:
		var _arr : Array[String] = []
		for _key in engineTemplates.keys():
			if typeof(_key) != TYPE_STRING:
				continue
			if !engineTemplates.get(_key).has("release"):
				continue
			if !engineTemplates.get(_key).has("debug"):
				continue
			_arr.push_back(_key)
		return _arr
	func GetTemplateConfig(name: String) -> Dictionary:
		var _item = engineTemplates.get(name)
		var _ret = {
			"release": {
				"md5": _item.get("release", {}).get("md5", ""),
				"url": _item.get("release", {}).get("url", ""),
			},
			"debug": {
				"md5": _item.get("debug", {}).get("md5", ""),
				"url": _item.get("debug", {}).get("url", ""),
			}
		}
		
		return _ret

static var remoteConfig: RemoteConfig

static func GetRemoteConfig() -> RemoteConfig:
	return remoteConfig

# for internal build
static func TryGetConfigFromEnvironment() -> RemoteConfig:
	var _localSettingsFile = OS.get_environment("BUILD_SETTINGS_LOCAL_FILE")
	if _localSettingsFile.is_empty() or !FileAccess.file_exists(_localSettingsFile):
		return null
	var _f := FileAccess.open(_localSettingsFile,FileAccess.READ);
	if FileAccess.get_open_error() != OK:
		printerr("failed to open file: %s", _localSettingsFile)
		return null
	var _json := _f.get_as_text();
	var _data = JSON.parse_string(_json) as Dictionary;
	
	return ParseRemoteConfig(_data);

static func FetchRemoteConfig(debugId: String) -> Error:
	var _configFromEnv = TryGetConfigFromEnvironment()
	if _configFromEnv != null:
		remoteConfig = _configFromEnv;
		return Error.OK
	var _recv = PackedByteArray()
	var _err = ExportHelper.TlsGetSync("is.snssdk.com", "/service/settings/v3/", {
		"aid": "247",
		"caller_name": "gameplus_uge",
		"device_id": debugId
	}, _recv)
	if _err != OK:
		printerr(ExportHelper.GetHttpError())
		return _err
	
	var _text = _recv.get_string_from_utf8()
	var _json = JSON.new()
	if _json.parse(_text) != OK || typeof(_json.data) != TYPE_DICTIONARY:
		printerr('body failed to parse')
		return Error.FAILED
	#config.pluginDownloadEnabled = true
	#config.pluginDownloadUrl = "https://lf3-static.bytednsdoc.com/obj/eden-cn/ubqupevhn/index.js"
	var _dict = _json.data as Dictionary
	if !_dict.has("data") || !_dict["data"].has("settings") || !_dict["data"]["settings"].has("godot_sdk_config"):
		printerr('body error')
		return Error.FAILED
	var _godotSdkConfig = _dict["data"]["settings"]["godot_sdk_config"] as Dictionary

	remoteConfig = ParseRemoteConfig(_godotSdkConfig)
	return OK

static func ParseRemoteConfig(settings: Dictionary) -> RemoteConfig:
	var _remoteConfig = RemoteConfig.new()
	_remoteConfig.pluginDownloadEnabled = settings.get("plugin_download_enabled", false)
	_remoteConfig.pluginDownloadUrl = settings.get("plugin_download_url", "")
	_remoteConfig.pluginVersion = settings.get("plugin_version", "")
	
	var _versionInfo = Engine.get_version_info()
	var _version2 = "%d.%d" % [_versionInfo.major, _versionInfo.minor]
	
	if settings.has("engine_templates") and settings.get("engine_templates").has(_version2):
		var _engineTemplates = settings.get("engine_templates").get(_version2)
		if typeof(_engineTemplates) == TYPE_DICTIONARY:
			_remoteConfig.engineTemplates = _engineTemplates
	return _remoteConfig
