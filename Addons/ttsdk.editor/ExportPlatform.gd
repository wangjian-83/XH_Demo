extends EditorExportPlatformExtension

# 导出选项键 抖音小游戏 appId
const OPTIONS_APP_ID := "douyin/app_id"
# 导出选项键 画布尺寸适配策略
const OPTIONS_CANVAS_RESIZE_POLICY := "douyin/canvas_resize_policy"
# 导出选项键 屏幕方向 竖屏或横屏
const OPTIONS_DEVICE_ORIENTATION := "douyin/device_device_orientation"
# 导出选项键 是否启用分包
const OPTIONS_SUBPACKAGE_ON := "douyin/subpackage_on"
# 导出选项键 是否使用自定义 game.js
const OPTIONS_CUSTOM_GAME_JS := "douyin/custom_game_js"
# 导出选项键 是否开启 iOS 高性能模式 Plus
const OPTIONS_ENABLE_IOS_HPP := "douyin/enable_ios_hpp"

# 导出选项键 抖音开发者工具路径 当前禁用
const OPTIONS_DEVELOPER_TOOL := "douyin/douyin_developer_tool"
# 导出选项键 是否支持 Web 扩展 当前禁用
const OPTIONS_EXTENSIONS_SUPPORT := "douyin/extensions_support"

# 导出选项键 调试版是否开启远程调试
const OPTIONS_DEBUG_REMOTE_DEBUGGER_ON := "douyin_debug/remote_debugger_on"
# 导出选项键 远程调试器地址
const OPTIONS_DEBUG_REMOTE_DEBUGGER_URL := "douyin_debug/remote_debugger_url"
# 导出选项键 远程配置调试 ID
const OPTIONS_DEBUG_SETTINGS_DEBUG_ID := "douyin_debug/settings_debug_id"

# 导出选项键 是否开启 brotli 压缩
const OPTIONS_OPTIMIZE_BROTLI_ON := "douyin_optimize/brotli_on"
# 导出选项键 brotli 压缩策略
const OPTIONS_OPTIMIZE_BROTLI_POLICY := "douyin_optimize/brotli_policy"
# 导出选项键 使用的导出模板名称
const OPTIONS_OPTIMIZE_EXPORT_TEMPLATE := "douyin_optimize/export_template"

# 导出选项键 调试版自定义模板 zip 路径
const OPTIONS_CUSTOM_TEMPLATE_DEBUG := "douyin_custom_template/debug"
# 导出选项键 发布版自定义模板 zip 路径
const OPTIONS_CUSTOM_TEMPLATE_RELEASE := "douyin_custom_template/release"

# 导出选项键 实验性选项 是否强制抖音音频上下文
const OPTIONS_EXPRIMENTAL_AUDIO_CONTEXT := "douyin_exeprimental/audio_context"


# 返回导出平台名称 tt 小游戏
func _get_name() -> String:
	return "tt-minigame"

# 返回导出平台在编辑器中的图标
func _get_logo() -> Texture2D:
	return load("res://addons/ttsdk.editor/platform-logo.png")

# 返回导出平台可识别的二进制扩展名
func _get_binary_extensions(preset: EditorExportPreset) -> PackedStringArray:
	return PackedStringArray(["config.json"])

# 检查导出预设是否填写了 app id
func _has_valid_export_configuration(preset: EditorExportPreset, debug: bool) -> bool:
	if (!preset.get_or_env(OPTIONS_APP_ID, "")):
		set_config_error("app_id is missing.")
		return false;
	return true

# 检查项目是否开启 ETC2 与 ASTC 纹理压缩导入
func _has_valid_project_configuration(preset: EditorExportPreset) -> bool:
	if !ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"):
		return false
	return true


# 控制各导出选项在面板中的显示与隐藏
func _get_export_option_visibility(preset: EditorExportPreset, option: String) -> bool:
	# 是否开启高级选项模式
	var _advanceOptionsEnabled = preset.are_advanced_options_enabled()
	# 仅高级选项模式下才显示的选项列表
	var _advanceOptions := [
		OPTIONS_CUSTOM_TEMPLATE_DEBUG, 
		OPTIONS_CUSTOM_TEMPLATE_RELEASE, 
		OPTIONS_DEBUG_SETTINGS_DEBUG_ID
	]
	if _advanceOptions.has(option):
		return _advanceOptionsEnabled
	# 当前版本不提供的选项列表
	var _unavailable := [OPTIONS_DEVELOPER_TOOL, OPTIONS_EXTENSIONS_SUPPORT]
	if _unavailable.has(option):
		return false
	return true
	
# 返回平台特性标签 web 与 tt
func _get_platform_features() -> PackedStringArray:
	return PackedStringArray(["web", "Web", "tt"])
	
# 返回预设特性标签 依据扩展支持追加对应标记
func _get_preset_features(preset: EditorExportPreset) -> PackedStringArray:
	# 基础特性列表 astc 与 etc2 等
	var _features = ["astc", "etc2", "nothreads", "wasm32"]
	if preset.get_or_env(OPTIONS_EXTENSIONS_SUPPORT, ""):
		_features.push_back("web_extensions")
	else:
		_features.push_back("web_noextensions")
	return PackedStringArray(_features)
	
# 返回远程调试使用的 WebSocket 协议前缀
func _get_debug_protocol() -> String:
	return "ws://"
	
# 构建导出面板的全部选项定义列表
func _get_export_options() -> Array[Dictionary]:
	return [
		# 基础选项 应用 ID 画布策略 屏幕方向 分包与自定义入口等
		MakeExportOption(OPTIONS_APP_ID, Variant.Type.TYPE_STRING, ""),
		MakeExportOption(OPTIONS_CANVAS_RESIZE_POLICY, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, "None,Project,Adaptive"),
		MakeExportOption(OPTIONS_DEVICE_ORIENTATION, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, "Portrait,Landscape"),
		MakeExportOption(OPTIONS_SUBPACKAGE_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_CUSTOM_GAME_JS, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_ENABLE_IOS_HPP, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_DEVELOPER_TOOL, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.exe"),
		MakeExportOption(OPTIONS_EXTENSIONS_SUPPORT, Variant.Type.TYPE_BOOL, false),
		# 调试相关选项组
		MakeExportOption(OPTIONS_DEBUG_REMOTE_DEBUGGER_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_DEBUG_REMOTE_DEBUGGER_URL, Variant.Type.TYPE_STRING, GetDebuggerUrl()),
		MakeExportOption(OPTIONS_DEBUG_SETTINGS_DEBUG_ID, Variant.Type.TYPE_STRING, ""),
		# 优化相关选项组
		MakeExportOption(OPTIONS_OPTIMIZE_EXPORT_TEMPLATE, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_NONE, ""),
		MakeExportOption(OPTIONS_OPTIMIZE_BROTLI_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_OPTIMIZE_BROTLI_POLICY, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, ExportHelper.BROTLI_POLICY_HIT_STRING),
		# 自定义模板选项组
		MakeExportOption(OPTIONS_CUSTOM_TEMPLATE_DEBUG, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.zip"),
		MakeExportOption(OPTIONS_CUSTOM_TEMPLATE_RELEASE, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.zip"),
		
		# 实验性选项组
		MakeExportOption(OPTIONS_EXPRIMENTAL_AUDIO_CONTEXT, Variant.Type.TYPE_BOOL, true),

	]

# 构造单个导出选项字典 按需附加提示类型与提示文本
func MakeExportOption(name: String, type: Variant.Type, defaultValue: Variant, hint: PropertyHint = PropertyHint.PROPERTY_HINT_NONE, hintString: String = "") -> Dictionary:
	# 选项基础字段 名称 类型与默认值
	var _dict = {
		"name": name,
		"type": type,
		"default_value": defaultValue
	}
	# 有提示类型或提示文本时再写入对应字段
	if hint:
		_dict["hint"] = hint
	if hintString:
		_dict["hint_string"] = hintString
	return _dict

# 从编辑器设置拼出默认远程调试器地址
func GetDebuggerUrl() -> String:
	# 读取编辑器设置对象
	var _editorSettings = EditorInterface.get_editor_settings()
	# 读取编辑器设置中的远程调试主机
	var _host = _editorSettings.get_setting("network/debug/remote_host")
	# 读取编辑器设置中的远程调试端口
	var _port = _editorSettings.get_setting("network/debug/remote_port")
	return _get_debug_protocol() + _host + ":" + str(_port)
	
# 从导出预设提取字段组装 ExportConfig 配置对象
func ExtractConfigFromPreset(preset: EditorExportPreset, debug: bool)-> ExportConfig:
	# 创建导出配置对象
	var _config := ExportConfig.new();
	_config.appId = preset.get_or_env(OPTIONS_APP_ID, "")
	_config.debugOn = debug
	_config.canvasResizePolicy = preset.get_or_env(OPTIONS_CANVAS_RESIZE_POLICY, "")
	_config.deviceOrientation = preset.get_or_env(OPTIONS_DEVICE_ORIENTATION, "") as int
	_config.subpackageOn = preset.get_or_env(OPTIONS_SUBPACKAGE_ON, "")
	_config.enableIosHpp = preset.get_or_env(OPTIONS_ENABLE_IOS_HPP, "")
	_config.customGameJs = preset.get_or_env(OPTIONS_CUSTOM_GAME_JS, "")
	# 读取预设中的导出模板名称
	var _exportTemplate = preset.get_or_env(OPTIONS_OPTIMIZE_EXPORT_TEMPLATE, "")
	if _exportTemplate != null:
		_config.exportTemplate = _exportTemplate
		
	if debug:
		_config.remoteDebuggerOn = preset.get_or_env(OPTIONS_DEBUG_REMOTE_DEBUGGER_ON, "") as bool
		if _config.remoteDebuggerOn:
			_config.remoteDebuggerUrl = preset.get_or_env(OPTIONS_DEBUG_REMOTE_DEBUGGER_URL, "")
			if !_config.remoteDebuggerUrl:
				_config.remoteDebuggerUrl = GetDebuggerUrl()
	
	_config.brotliOn = preset.get_or_env(OPTIONS_OPTIMIZE_BROTLI_ON, "") as bool
	_config.brotliPolicy = preset.get_or_env(OPTIONS_OPTIMIZE_BROTLI_POLICY, "") as int
	_config.forceTtAudioContext = preset.get_or_env(OPTIONS_EXPRIMENTAL_AUDIO_CONTEXT, "") as bool
	if preset.are_advanced_options_enabled():
		# 高级选项下读取远程配置调试 ID
		var _settingsDebugId = preset.get_or_env(OPTIONS_DEBUG_SETTINGS_DEBUG_ID, "")
		if _settingsDebugId:
			_config.settingsDebugId = _settingsDebugId
	# 暂未启用 开发者工具路径赋值逻辑
	return _config;
# 不支持 pck 补丁导出
func _export_pack_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
# 不支持 zip 补丁导出
func _export_zip_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
# 不支持 zip 形式导出
func _export_zip(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
# 仅导出 pck 主包并重命名为 bin 供抖音 IDE 使用
func _export_pack(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	print("export pack: " + path)
	if !path.ends_with(".pck"):
		return Error.ERR_FILE_BAD_PATH
	
	# 取导出目录路径
	var _baseDir = path.get_base_dir()
	# 打开导出目录句柄用于后续重命名
	var _baseDirAccess = DirAccess.open(_baseDir)
	
	# 调用引擎保存 pck 主包
	var _res = save_pack(preset, debug, path);
	# 遍历需要随包导出的动态库文件并打印信息
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)
	if _res.result != Error.OK:
		return _res.result
	
	_baseDirAccess.rename(path, path.substr(0, path.length() - 4) + ".bin"); # TT IDE 不支持 .pck 文件 	

	return Error.OK


# 计算安全的导出目录 项目根目录下回退到 tt minigame
func GetExportDirSafe(path: String) -> String:
	# 规范化导出路径并取所在目录
	var _exportDir = ProjectSettings.globalize_path(path).get_base_dir().simplify_path()
	if _exportDir == "." || _exportDir == ProjectSettings.globalize_path("res://"):
		_exportDir = "tt-minigame"
		if !DirAccess.dir_exists_absolute(_exportDir):
			DirAccess.make_dir_absolute(_exportDir)
	return _exportDir
	

# 执行完整项目导出 生成主包 模板和配置文件
func _export_project(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	# 计算导出根目录
	var _baseDir = GetExportDirSafe(path)
	print("export project to: " + _baseDir)
	
	# 打开导出根目录句柄
	var _baseDirAccess = DirAccess.open(_baseDir)
	if !_baseDirAccess.dir_exists("godot"):
		_baseDirAccess.make_dir("godot")
	
	# 从预设提取导出配置
	var _config := ExtractConfigFromPreset(preset, debug);
	# 创建导出报告对象
	var _report := ExportReport.new()
	_report.projectDir = _baseDir
	
	# 拉取远程配置 获取插件版本与模板列表
	var _err = ExportSettings.FetchRemoteConfig(_config.settingsDebugId)
	if _err != OK:
		printerr("check network and try again.")
		return _err
	# 取出刚拉取到的远程配置
	var _remoteConfig = ExportSettings.GetRemoteConfig()
	if _remoteConfig.pluginDownloadEnabled:
		_err = ExportHelper.DownloadFileText(_remoteConfig.pluginDownloadUrl, _baseDir.path_join("godot.launcher.js"))
		if _err != OK:
			printerr("failed to download godot launcher, url = " + str(_remoteConfig.pluginDownloadUrl))
			return _err
		_config.embedGodotPlugin = true
	# 未启用插件下载时清理旧的启动器文件
	else:
		_config.embedGodotPlugin = false
		if _baseDirAccess.file_exists("godot.launcher.js"):
			_baseDirAccess.remove("godot.launcher.js")
	if !_remoteConfig.pluginVersion.is_empty():
		_config.godotPluginInfo.version = _remoteConfig.pluginVersion
		
	# 遍历远程配置里的引擎模板并注册到模板表
	for _template in _remoteConfig.GetEngineTemplateNames():
		# 取出该模板的发布与调试配置
		var _templateConfig = _remoteConfig.GetTemplateConfig(_template)
		# 用远程地址与 md5 构造发布模板变体
		var _releaseVariant = ExportTemplates.TemplateVariant.MakeRemote(_templateConfig.release.url, _templateConfig.release.md5)
		# 用远程地址与 md5 构造调试模板变体
		var _debugVariant = ExportTemplates.TemplateVariant.MakeRemote(_templateConfig.debug.url, _templateConfig.debug.md5)
		ExportTemplates.GetInstance().AddTemplate(_template, _releaseVariant, _debugVariant)
	
	_err = ExportHelper.ExportPack(self, preset, debug, _baseDir.path_join("godot/main.pck"), _config.brotliOn, _config.brotliPolicy, _report)
	if _err != Error.OK:
		printerr('failed to export pack.')
		return _err
		
	# 解析本次导出应使用的模板压缩包路径
	var _templateFilePath = GetTemplateFilePath(preset, debug, _config.exportTemplate)
	if !_templateFilePath || !FileAccess.file_exists(_templateFilePath):
		printerr('template file not found')
		return Error.ERR_FILE_NOT_FOUND
	print('using template: ' + _templateFilePath)
	# 创建 zip 读取器
	var _zipReader = ZIPReader.new()
	_zipReader.open(_templateFilePath)
	# 遍历需要从模板解出的核心文件
	for _fileName in ["godot.js", "godot.wasm.br"]:
		if !_zipReader.file_exists(_fileName):
			printerr("file not found in template: " + _fileName)
			return Error.ERR_DOES_NOT_EXIST
		# 打开导出目录下 godot 子目录中的目标文件
		var _fa = FileAccess.open(_baseDir.path_join("godot").path_join(_fileName), FileAccess.WRITE)
		_fa.store_buffer(_zipReader.read_file(_fileName))
		_fa.close()

	_zipReader.close();
	_report.wasmFile = _baseDir.path_join("godot/godot.wasm.br")
	
	if _config.subpackageOn:
		if !_baseDirAccess.file_exists("godot/game.js"):
			FileAccess.open(_baseDir.path_join("godot/game.js"), FileAccess.WRITE).close()
	else:
		if _baseDirAccess.file_exists("godot/game.js"):
			_baseDirAccess.remove("godot/game.js")
			
	# 列出需要生成的四个配置文件处理器
	var _files :Array[ExportFile]= [
		ExportFile.TTGameJsFile.new(), 
		ExportFile.TTGameJsonFile.new(), 
		ExportFile.TTProjectConfigFile.new(), 
		ExportFile.GameConfigFile.new()
	]
	# 逐个生成或合并配置文件
	for _file in _files:
		# 拼接目标配置文件完整路径
		var _filePath = _baseDir.path_join(_file.GetFileName());
		if FileAccess.file_exists(_filePath) && !_file.IsIgnoreExist():
			# 打开已有配置文件读取旧内容
			var _fileAccessRead = FileAccess.open(_filePath, FileAccess.READ)
			_file.ReadExist(_fileAccessRead)
			_fileAccessRead.close()
		if _file as ExportFile.TTGameJsFile != null:
			if FileAccess.file_exists(_filePath) && _config.customGameJs:
				continue
		# 打开目标配置文件写入新内容
		var _fileAccessWrite = FileAccess.open(_filePath, FileAccess.WRITE)
		_file.Write(_fileAccessWrite, _config, _report)
		_fileAccessWrite.close()
		
	FileAccess.open(_baseDir.path_join('.gdignore'), FileAccess.WRITE).close();
	
	return Error.OK

# 确定模板文件路径 支持高级自定义模板与默认模板下载
func GetTemplateFilePath(preset: EditorExportPreset, debug: bool, templateName: String) -> String:
	# 获取模板管理器单例
	var _templates := ExportTemplates.GetInstance()
	if preset.are_advanced_options_enabled():
		# 高级选项下优先使用预设指定的自定义模板路径
		var _customFilePath = preset.get_or_env(OPTIONS_CUSTOM_TEMPLATE_DEBUG, "") if debug else preset.get_or_env(OPTIONS_CUSTOM_TEMPLATE_RELEASE, "")
		if _customFilePath:
			return _customFilePath
	# 模板解析结果路径
	var _filePath = ""
	
	if templateName.is_empty():
		templateName = _templates.GetDefaultTemplate()
	_filePath = _templates.ResolveTemplateLocalPath(templateName, debug)
	if _filePath.is_empty():
		_templates.DownloadTemplate(templateName, debug)
		_filePath = _templates.ResolveTemplateLocalPath(templateName, debug)
	return _filePath
