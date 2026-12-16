extends EditorExportPlatformExtension

const OPTIONS_APP_ID := "douyin/app_id"
const OPTIONS_CANVAS_RESIZE_POLICY := "douyin/canvas_resize_policy"
const OPTIONS_DEVICE_ORIENTATION := "douyin/device_device_orientation"
const OPTIONS_SUBPACKAGE_ON := "douyin/subpackage_on"
const OPTIONS_CUSTOM_GAME_JS := "douyin/custom_game_js"
const OPTIONS_ENABLE_IOS_HPP := "douyin/enable_ios_hpp"

const OPTIONS_DEVELOPER_TOOL := "douyin/douyin_developer_tool"
const OPTIONS_EXTENSIONS_SUPPORT := "douyin/extensions_support"

const OPTIONS_DEBUG_REMOTE_DEBUGGER_ON := "douyin_debug/remote_debugger_on"
const OPTIONS_DEBUG_REMOTE_DEBUGGER_URL := "douyin_debug/remote_debugger_url"
const OPTIONS_DEBUG_SETTINGS_DEBUG_ID := "douyin_debug/settings_debug_id"

const OPTIONS_OPTIMIZE_BROTLI_ON := "douyin_optimize/brotli_on"
const OPTIONS_OPTIMIZE_BROTLI_POLICY := "douyin_optimize/brotli_policy"
const OPTIONS_OPTIMIZE_EXPORT_TEMPLATE := "douyin_optimize/export_template"

const OPTIONS_CUSTOM_TEMPLATE_DEBUG := "douyin_custom_template/debug"
const OPTIONS_CUSTOM_TEMPLATE_RELEASE := "douyin_custom_template/release"

const OPTIONS_EXPRIMENTAL_AUDIO_CONTEXT := "douyin_exeprimental/audio_context"


func _get_name() -> String:
	return "tt-minigame"

func _get_logo() -> Texture2D:
	return load("res://addons/ttsdk.editor/platform-logo.png")

func _get_binary_extensions(preset: EditorExportPreset) -> PackedStringArray:
	return PackedStringArray(["config.json"])

func _has_valid_export_configuration(preset: EditorExportPreset, debug: bool) -> bool:
	if (!preset.get_or_env(OPTIONS_APP_ID, "")):
		set_config_error("app_id is missing.")
		return false;
	return true

func _has_valid_project_configuration(preset: EditorExportPreset) -> bool:
	if !ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"):
		return false
	return true


func _get_export_option_visibility(preset: EditorExportPreset, option: String) -> bool:
	var _advanceOptionsEnabled = preset.are_advanced_options_enabled()
	var _advanceOptions := [
		OPTIONS_CUSTOM_TEMPLATE_DEBUG, 
		OPTIONS_CUSTOM_TEMPLATE_RELEASE, 
		OPTIONS_DEBUG_SETTINGS_DEBUG_ID
	]
	if _advanceOptions.has(option):
		return _advanceOptionsEnabled
	var _unavailable := [OPTIONS_DEVELOPER_TOOL, OPTIONS_EXTENSIONS_SUPPORT]
	if _unavailable.has(option):
		return false
	return true
	
func _get_platform_features() -> PackedStringArray:
	return PackedStringArray(["web", "Web", "tt"])
	
func _get_preset_features(preset: EditorExportPreset) -> PackedStringArray:
	var _features = ["astc", "etc2", "nothreads", "wasm32"]
	if preset.get_or_env(OPTIONS_EXTENSIONS_SUPPORT, ""):
		_features.push_back("web_extensions")
	else:
		_features.push_back("web_noextensions")
	return PackedStringArray(_features)
	
func _get_debug_protocol() -> String:
	return "ws://"
	
func _get_export_options() -> Array[Dictionary]:
	return [
		MakeExportOption(OPTIONS_APP_ID, Variant.Type.TYPE_STRING, ""),
		MakeExportOption(OPTIONS_CANVAS_RESIZE_POLICY, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, "None,Project,Adaptive"),
		MakeExportOption(OPTIONS_DEVICE_ORIENTATION, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, "Portrait,Landscape"),
		MakeExportOption(OPTIONS_SUBPACKAGE_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_CUSTOM_GAME_JS, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_ENABLE_IOS_HPP, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_DEVELOPER_TOOL, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.exe"),
		MakeExportOption(OPTIONS_EXTENSIONS_SUPPORT, Variant.Type.TYPE_BOOL, false),
		# --- debug ---
		MakeExportOption(OPTIONS_DEBUG_REMOTE_DEBUGGER_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_DEBUG_REMOTE_DEBUGGER_URL, Variant.Type.TYPE_STRING, GetDebuggerUrl()),
		MakeExportOption(OPTIONS_DEBUG_SETTINGS_DEBUG_ID, Variant.Type.TYPE_STRING, ""),
		# --- optimize ---
		MakeExportOption(OPTIONS_OPTIMIZE_EXPORT_TEMPLATE, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_NONE, ""),
		MakeExportOption(OPTIONS_OPTIMIZE_BROTLI_ON, Variant.Type.TYPE_BOOL, false),
		MakeExportOption(OPTIONS_OPTIMIZE_BROTLI_POLICY, Variant.Type.TYPE_INT, 0, PropertyHint.PROPERTY_HINT_ENUM, ExportHelper.BROTLI_POLICY_HIT_STRING),
		# --- custom template ---
		MakeExportOption(OPTIONS_CUSTOM_TEMPLATE_DEBUG, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.zip"),
		MakeExportOption(OPTIONS_CUSTOM_TEMPLATE_RELEASE, Variant.Type.TYPE_STRING, "", PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "*.zip"),
		
		# --- experimental ---
		MakeExportOption(OPTIONS_EXPRIMENTAL_AUDIO_CONTEXT, Variant.Type.TYPE_BOOL, true),

	]

func MakeExportOption(name: String, type: Variant.Type, defaultValue: Variant, hint: PropertyHint = PropertyHint.PROPERTY_HINT_NONE, hintString: String = "") -> Dictionary:
	var _dict = {
		"name": name,
		"type": type,
		"default_value": defaultValue
	}
	if hint:
		_dict["hint"] = hint
	if hintString:
		_dict["hint_string"] = hintString
	return _dict

func GetDebuggerUrl() -> String:
	var _editorSettings = EditorInterface.get_editor_settings()
	var _host = _editorSettings.get_setting("network/debug/remote_host")
	var _port = _editorSettings.get_setting("network/debug/remote_port")
	return _get_debug_protocol() + _host + ":" + str(_port)
	
func ExtractConfigFromPreset(preset: EditorExportPreset, debug: bool)-> ExportConfig:
	var _config := ExportConfig.new();
	_config.appId = preset.get_or_env(OPTIONS_APP_ID, "")
	_config.debugOn = debug
	_config.canvasResizePolicy = preset.get_or_env(OPTIONS_CANVAS_RESIZE_POLICY, "")
	_config.deviceOrientation = preset.get_or_env(OPTIONS_DEVICE_ORIENTATION, "") as int
	_config.subpackageOn = preset.get_or_env(OPTIONS_SUBPACKAGE_ON, "")
	_config.enableIosHpp = preset.get_or_env(OPTIONS_ENABLE_IOS_HPP, "")
	_config.customGameJs = preset.get_or_env(OPTIONS_CUSTOM_GAME_JS, "")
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
		var _settingsDebugId = preset.get_or_env(OPTIONS_DEBUG_SETTINGS_DEBUG_ID, "")
		if _settingsDebugId:
			_config.settingsDebugId = _settingsDebugId
	#_config.ideExe = preset.get_or_env("douyin/douyin_developer_tool", "")
	return _config;
func _export_pack_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
func _export_zip_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
func _export_zip(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	return Error.ERR_UNAVAILABLE
func _export_pack(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	print("export pack: " + path)
	if !path.ends_with(".pck"):
		return Error.ERR_FILE_BAD_PATH
	
	var _baseDir = path.get_base_dir()
	var _baseDirAccess = DirAccess.open(_baseDir)
	
	var _res = save_pack(preset, debug, path);
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)
	if _res.result != Error.OK:
		return _res.result
	
	_baseDirAccess.rename(path, path.substr(0, path.length() - 4) + ".bin"); # TT IDE 不支持 .pck 文件 	

	return Error.OK


func GetExportDirSafe(path: String) -> String:
	var _exportDir = ProjectSettings.globalize_path(path).get_base_dir().simplify_path()
	if _exportDir == "." || _exportDir == ProjectSettings.globalize_path("res://"):
		_exportDir = "tt-minigame"
		if !DirAccess.dir_exists_absolute(_exportDir):
			DirAccess.make_dir_absolute(_exportDir)
	return _exportDir
	

func _export_project(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	var _baseDir = GetExportDirSafe(path)
	print("export project to: " + _baseDir)
	
	var _baseDirAccess = DirAccess.open(_baseDir)
	if !_baseDirAccess.dir_exists("godot"):
		_baseDirAccess.make_dir("godot")
	
	var _config := ExtractConfigFromPreset(preset, debug);
	var _report := ExportReport.new()
	_report.projectDir = _baseDir
	
	var _err = ExportSettings.FetchRemoteConfig(_config.settingsDebugId)
	if _err != OK:
		printerr("check network and try again.")
		return _err
	var _remoteConfig = ExportSettings.GetRemoteConfig()
	if _remoteConfig.pluginDownloadEnabled:
		_err = ExportHelper.DownloadFileText(_remoteConfig.pluginDownloadUrl, _baseDir.path_join("godot.launcher.js"))
		if _err != OK:
			printerr("failed to download godot launcher, url = " + str(_remoteConfig.pluginDownloadUrl))
			return _err
		_config.embedGodotPlugin = true
	else:
		_config.embedGodotPlugin = false
		if _baseDirAccess.file_exists("godot.launcher.js"):
			_baseDirAccess.remove("godot.launcher.js")
	if !_remoteConfig.pluginVersion.is_empty():
		_config.godotPluginInfo.version = _remoteConfig.pluginVersion
		
	for _template in _remoteConfig.GetEngineTemplateNames():
		var _templateConfig = _remoteConfig.GetTemplateConfig(_template)
		var _releaseVariant = ExportTemplates.TemplateVariant.MakeRemote(_templateConfig.release.url, _templateConfig.release.md5)
		var _debugVariant = ExportTemplates.TemplateVariant.MakeRemote(_templateConfig.debug.url, _templateConfig.debug.md5)
		ExportTemplates.GetInstance().AddTemplate(_template, _releaseVariant, _debugVariant)
	
	_err = ExportHelper.ExportPack(self, preset, debug, _baseDir.path_join("godot/main.pck"), _config.brotliOn, _config.brotliPolicy, _report)
	if _err != Error.OK:
		printerr('failed to export pack.')
		return _err
		
	var _templateFilePath = GetTemplateFilePath(preset, debug, _config.exportTemplate)
	if !_templateFilePath || !FileAccess.file_exists(_templateFilePath):
		printerr('template file not found')
		return Error.ERR_FILE_NOT_FOUND
	print('using template: ' + _templateFilePath)
	var _zipReader = ZIPReader.new()
	_zipReader.open(_templateFilePath)
	for _fileName in ["godot.js", "godot.wasm.br"]:
		if !_zipReader.file_exists(_fileName):
			printerr("file not found in template: " + _fileName)
			return Error.ERR_DOES_NOT_EXIST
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
			
	var _files :Array[ExportFile]= [
		ExportFile.TTGameJsFile.new(), 
		ExportFile.TTGameJsonFile.new(), 
		ExportFile.TTProjectConfigFile.new(), 
		ExportFile.GameConfigFile.new()
	]
	for _file in _files:
		var _filePath = _baseDir.path_join(_file.GetFileName());
		if FileAccess.file_exists(_filePath) && !_file.IsIgnoreExist():
			var _fileAccessRead = FileAccess.open(_filePath, FileAccess.READ)
			_file.ReadExist(_fileAccessRead)
			_fileAccessRead.close()
		if _file as ExportFile.TTGameJsFile != null:
			if FileAccess.file_exists(_filePath) && _config.customGameJs:
				continue
		var _fileAccessWrite = FileAccess.open(_filePath, FileAccess.WRITE)
		_file.Write(_fileAccessWrite, _config, _report)
		_fileAccessWrite.close()
		
	FileAccess.open(_baseDir.path_join('.gdignore'), FileAccess.WRITE).close();
	
	return Error.OK

func GetTemplateFilePath(preset: EditorExportPreset, debug: bool, templateName: String) -> String:
	var _templates := ExportTemplates.GetInstance()
	if preset.are_advanced_options_enabled():
		var _customFilePath = preset.get_or_env(OPTIONS_CUSTOM_TEMPLATE_DEBUG, "") if debug else preset.get_or_env(OPTIONS_CUSTOM_TEMPLATE_RELEASE, "")
		if _customFilePath:
			return _customFilePath
	var _filePath = ""
	
	if templateName.is_empty():
		templateName = _templates.GetDefaultTemplate()
	_filePath = _templates.ResolveTemplateLocalPath(templateName, debug)
	if _filePath.is_empty():
		_templates.DownloadTemplate(templateName, debug)
		_filePath = _templates.ResolveTemplateLocalPath(templateName, debug)
	return _filePath
