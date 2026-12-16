extends Object
class_name ExportSettings
# 远程下发的 SDK 配置 .
class RemoteConfig extends RefCounted:
	# 是否启用下载内嵌启动器插件
	var pluginDownloadEnabled := false
	# 启动器插件的下载地址
	var pluginDownloadUrl := ""
	# 远程下发的 Godot 插件版本号
	var pluginVersion := ""
	# 按引擎版本分组的模板配置字典
	var engineTemplates := {}
	
	# 返回同时具备发布与调试配置的模板名称列表
	func GetEngineTemplateNames() -> Array[String]:
		# 存放合法模板名称的结果数组
		var _arr : Array[String] = []
		# 遍历模板字典的键
		for _key in engineTemplates.keys():
			if typeof(_key) != TYPE_STRING:
				continue
			if !engineTemplates.get(_key).has("release"):
				continue
			if !engineTemplates.get(_key).has("debug"):
				continue
			_arr.push_back(_key)
		return _arr
	# 取出指定模板的发布与调试配置并补齐默认值
	func GetTemplateConfig(name: String) -> Dictionary:
		# 读取模板原始配置项
		var _item = engineTemplates.get(name)
		# 组装带默认值的模板配置结果
		var _ret = {
			"release": {
				"md5": _item.get("release", {}).get("md5", ""),
				"url": _item.get("release", {}).get("url", ""),
			},
			# 调试版模板的 md5 与下载地址
			"debug": {
				"md5": _item.get("debug", {}).get("md5", ""),
				"url": _item.get("debug", {}).get("url", ""),
			}
		}
		
		return _ret

# 全局缓存的远程配置对象
static var remoteConfig: RemoteConfig

# 返回已拉取的远程配置对象
static func GetRemoteConfig() -> RemoteConfig:
	return remoteConfig

# 仅供内部构建使用 从环境变量读取配置
static func TryGetConfigFromEnvironment() -> RemoteConfig:
	# 读取内部构建环境变量指定的本地设置文件
	var _localSettingsFile = OS.get_environment("BUILD_SETTINGS_LOCAL_FILE")
	if _localSettingsFile.is_empty() or !FileAccess.file_exists(_localSettingsFile):
		return null
	# 打开本地设置文件
	var _f := FileAccess.open(_localSettingsFile,FileAccess.READ);
	if FileAccess.get_open_error() != OK:
		printerr("failed to open file: %s", _localSettingsFile)
		return null
	# 读取文件全部文本
	var _json := _f.get_as_text();
	# 解析 JSON 文本为字典
	var _data = JSON.parse_string(_json) as Dictionary;
	
	return ParseRemoteConfig(_data);

# 拉取远程配置 优先使用本地环境配置
static func FetchRemoteConfig(debugId: String) -> Error:
	# 尝试从环境变量读取内部构建配置
	var _configFromEnv = TryGetConfigFromEnvironment()
	if _configFromEnv != null:
		remoteConfig = _configFromEnv;
		return Error.OK
	# 接收配置接口响应的字节缓冲
	var _recv = PackedByteArray()
	# 请求字节远程配置接口获取 Godot SDK 配置
	var _err = ExportHelper.TlsGetSync("is.snssdk.com", "/service/settings/v3/", {
		"aid": "247",
		"caller_name": "gameplus_uge",
		"device_id": debugId
	}, _recv)
	if _err != OK:
		printerr(ExportHelper.GetHttpError())
		return _err
	
	# 把响应字节按 UTF8 解码成文本
	var _text = _recv.get_string_from_utf8()
	# 新建 JSON 解析器
	var _json = JSON.new()
	if _json.parse(_text) != OK || typeof(_json.data) != TYPE_DICTIONARY:
		printerr('body failed to parse')
		return Error.FAILED
	# 注释掉的原配置 -- 强制开启插件下载
	# 注释掉的原配置 -- 插件下载地址指向字节 CDN 的 index.js
	var _dict = _json.data as Dictionary
	if !_dict.has("data") || !_dict["data"].has("settings") || !_dict["data"]["settings"].has("godot_sdk_config"):
		printerr('body error')
		return Error.FAILED
	# 取出 godot sdk 配置字段内容
	var _godotSdkConfig = _dict["data"]["settings"]["godot_sdk_config"] as Dictionary

	remoteConfig = ParseRemoteConfig(_godotSdkConfig)
	return OK

# 把远程设置字典转换为 RemoteConfig 对象
static func ParseRemoteConfig(settings: Dictionary) -> RemoteConfig:
	# 创建远程配置对象
	var _remoteConfig = RemoteConfig.new()
	_remoteConfig.pluginDownloadEnabled = settings.get("plugin_download_enabled", false)
	_remoteConfig.pluginDownloadUrl = settings.get("plugin_download_url", "")
	_remoteConfig.pluginVersion = settings.get("plugin_version", "")
	
	# 读取当前引擎版本信息
	var _versionInfo = Engine.get_version_info()
	# 拼出主次版本号字符串用于匹配模板分组
	var _version2 = "%d.%d" % [_versionInfo.major, _versionInfo.minor]
	
	if settings.has("engine_templates") and settings.get("engine_templates").has(_version2):
		# 取出当前引擎版本对应的模板配置
		var _engineTemplates = settings.get("engine_templates").get(_version2)
		if typeof(_engineTemplates) == TYPE_DICTIONARY:
			_remoteConfig.engineTemplates = _engineTemplates
	return _remoteConfig
