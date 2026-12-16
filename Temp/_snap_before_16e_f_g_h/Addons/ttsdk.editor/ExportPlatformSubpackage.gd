extends EditorExportPlatformExtension


func _get_name() -> String:
	return "tt-minigame-subpackage"
	
func _get_logo() -> Texture2D:
	return load("res://addons/ttsdk.editor/platform-logo.png")
func _get_platform_features() -> PackedStringArray:
	return PackedStringArray(["web", "Web", "tt"])
func _get_binary_extensions(preset: EditorExportPreset) -> PackedStringArray:
	return PackedStringArray([])
func _is_executable(path: String) -> bool:
	return false
func _get_export_options() -> Array[Dictionary]:
	return [
		{ "name": "douyin/project_config_file", "type": Variant.Type.TYPE_STRING, "default_value": "", "hint": PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "hint_string": "*.config.json"},
		{ "name": "douyin/subpackage_name", "type": Variant.Type.TYPE_STRING, "default_value": ""},
		{ "name": "douyin_optimize/brotli_on", "type":Variant.Type.TYPE_BOOL, "default_value": false },
		{ "name": "douyin_optimize/brotli_policy", "type": Variant.Type.TYPE_INT, "default_value": 0, "hint": PropertyHint.PROPERTY_HINT_ENUM, "hint_string": "Auto,Fast,Size"},
	]
func _has_valid_export_configuration(preset: EditorExportPreset, debug: bool) -> bool:
	var _projectConfigFile = preset.get_or_env("douyin/project_config_file", "")
	if !FileAccess.file_exists(_projectConfigFile):
		set_config_error("project_config_file not exist: " + _projectConfigFile)
		return false
	if !preset.get_or_env("douyin/subpackage_name", ""):
		set_config_error("subpackage_name is empty")
		return false
	return true

func _has_valid_project_configuration(preset: EditorExportPreset) -> bool:
	if !ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"):
		return false
	return true
func _export_pack_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	printerr("export pack patch not available.")
	return Error.ERR_UNAVAILABLE
func _export_zip_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	printerr("export zip patch not available.")
	return Error.ERR_UNAVAILABLE
func _export_zip(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	printerr("export zip not available.")
	return Error.ERR_UNAVAILABLE
func _export_project(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	printerr("export project not available.")
	return Error.ERR_UNAVAILABLE
	
func _export_pack(preset: EditorExportPreset, debug: bool, exportPckPath: String, flags: int) -> Error:
	if !exportPckPath.ends_with(".pck"):
		printerr("please use .pck as file extension.")
		return Error.ERR_FILE_BAD_PATH
	
	var _projectConfigFile :String= preset.get_or_env("douyin/project_config_file", "")
	if !FileAccess.file_exists(_projectConfigFile):
		printerr("project.config.json file not exists at: " + _projectConfigFile)
		return Error.ERR_FILE_NOT_FOUND
	var _gameJsonFile :String= _projectConfigFile.get_base_dir().path_join("game.json")
	if !FileAccess.file_exists(_gameJsonFile):
		printerr("game.json file not exists at: " + _gameJsonFile)
		return Error.ERR_FILE_NOT_FOUND
	
	var _projectDir = ProjectSettings.globalize_path(_projectConfigFile.get_base_dir()).simplify_path()
	var _exportDir = ProjectSettings.globalize_path(exportPckPath.get_base_dir()).simplify_path()
	if !_exportDir.begins_with(_projectDir) || _projectDir == _exportDir:
		printerr("export path should be inside a sub directory of " + _projectDir + ", current is " + _exportDir)
		return Error.ERR_FILE_BAD_PATH
	
	var _exportDirAccess = DirAccess.open(_exportDir)
	
	var _res = save_pack(preset, debug, exportPckPath);
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)
	if _res.result != Error.OK:
		return _res.result
	
	var _fileName = exportPckPath.get_file()
	
	var _brotliOn = preset.get_or_env("douyin_optimize/brotli_on", "")
	var _brotliPolicy = preset.get_or_env("douyin_optimize/brotli_policy", "")
	ExportHelper.ExportPack(self, preset, debug, exportPckPath, _brotliOn, _brotliPolicy)
	
	var _subpackageRoot = ResolveSubpackageRoot(_projectConfigFile, exportPckPath)
	var _err = WriteGameJson(_gameJsonFile, preset.get_or_env("douyin/subpackage_name", ""), _subpackageRoot)

	if !FileAccess.file_exists(_exportDir.path_join("game.js")):
		var _fa = FileAccess.open(_exportDir.path_join("game.js"), FileAccess.WRITE)
		_fa.close() # empty file

	return Error.OK
	
func ResolveSubpackageRoot(projectConfigFile: String, exportPackPath: String)-> String:
	var _projectDir = ProjectSettings.globalize_path(projectConfigFile.get_base_dir()).simplify_path()
	var _packageDir = ProjectSettings.globalize_path(exportPackPath.get_base_dir()).simplify_path()
	return _packageDir.replace(_projectDir + "/", "")

func WriteGameJson(filePath: String, name: String, root: String) -> Error:
	var _json = JSON.new()
	var _err = _json.parse(FileAccess.get_file_as_string(filePath))
	if _err != Error.OK:
		return _err
	var _data = _json.data
	if typeof(_data) != TYPE_DICTIONARY:
		printerr("invalid game json file, please re-export project. " + filePath)
		return Error.ERR_INVALID_DATA
	var _subpackages = _data.get_or_add("subpackages", [])
	for _x in _subpackages:
		if _x.get("name") == name && _x.get("root") == root:
			return Error.OK
	_subpackages.push_back({ "name": name, "root": root })
	var _fa = FileAccess.open(filePath, FileAccess.WRITE)
	if _fa == null:
		return FileAccess.get_open_error()
	_fa.store_string(JSON.stringify(_data, "    "))
	_fa.close()
	return Error.OK
	
