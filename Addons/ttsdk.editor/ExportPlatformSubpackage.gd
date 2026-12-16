extends EditorExportPlatformExtension


# 返回分包导出平台名称 对应 tt 小游戏分包导出
func _get_name() -> String:
	return "tt-minigame-subpackage"
	
# 返回分包导出平台的编辑器图标
func _get_logo() -> Texture2D:
	return load("res://addons/ttsdk.editor/platform-logo.png")
# 返回平台特性标签 web 与 tt
func _get_platform_features() -> PackedStringArray:
	return PackedStringArray(["web", "Web", "tt"])
# 分包导出不产生独立二进制文件 返回空列表
func _get_binary_extensions(preset: EditorExportPreset) -> PackedStringArray:
	return PackedStringArray([])
# 分包导出产物不是可执行文件
func _is_executable(path: String) -> bool:
	return false
# 声明分包导出面板的四个选项
func _get_export_options() -> Array[Dictionary]:
	return [
		{ "name": "douyin/project_config_file", "type": Variant.Type.TYPE_STRING, "default_value": "", "hint": PropertyHint.PROPERTY_HINT_GLOBAL_FILE, "hint_string": "*.config.json"},
		{ "name": "douyin/subpackage_name", "type": Variant.Type.TYPE_STRING, "default_value": ""},
		{ "name": "douyin_optimize/brotli_on", "type":Variant.Type.TYPE_BOOL, "default_value": false },
		{ "name": "douyin_optimize/brotli_policy", "type": Variant.Type.TYPE_INT, "default_value": 0, "hint": PropertyHint.PROPERTY_HINT_ENUM, "hint_string": "Auto,Fast,Size"},
	]
# 校验 project.config.json 路径与分包名称是否有效
func _has_valid_export_configuration(preset: EditorExportPreset, debug: bool) -> bool:
	# 读取预设中的 project.config.json 文件路径
	var _projectConfigFile = preset.get_or_env("douyin/project_config_file", "")
	if !FileAccess.file_exists(_projectConfigFile):
		set_config_error("project_config_file not exist: " + _projectConfigFile)
		return false
	if !preset.get_or_env("douyin/subpackage_name", ""):
		set_config_error("subpackage_name is empty")
		return false
	return true

# 检查项目是否开启 ETC2 与 ASTC 纹理压缩导入
func _has_valid_project_configuration(preset: EditorExportPreset) -> bool:
	if !ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"):
		return false
	return true
# 不支持 pck 补丁导出并给出提示
func _export_pack_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	printerr("export pack patch not available.")
	return Error.ERR_UNAVAILABLE
# 不支持 zip 补丁导出并给出提示
func _export_zip_patch(preset: EditorExportPreset, debug: bool, path: String, patches: PackedStringArray, flags: int) -> Error:
	printerr("export zip patch not available.")
	return Error.ERR_UNAVAILABLE
# 不支持 zip 导出并给出提示
func _export_zip(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	printerr("export zip not available.")
	return Error.ERR_UNAVAILABLE
# 不支持整项目导出并给出提示
func _export_project(preset: EditorExportPreset, debug: bool, path: String, flags: int) -> Error:
	printerr("export project not available.")
	return Error.ERR_UNAVAILABLE
	
# 导出分包 pck 压缩并写入父工程的 game.json
func _export_pack(preset: EditorExportPreset, debug: bool, exportPckPath: String, flags: int) -> Error:
	if !exportPckPath.ends_with(".pck"):
		printerr("please use .pck as file extension.")
		return Error.ERR_FILE_BAD_PATH
	
	# 读取父工程 project.config.json 路径
	var _projectConfigFile :String= preset.get_or_env("douyin/project_config_file", "")
	if !FileAccess.file_exists(_projectConfigFile):
		printerr("project.config.json file not exists at: " + _projectConfigFile)
		return Error.ERR_FILE_NOT_FOUND
	# 定位同目录下的 game.json 文件
	var _gameJsonFile :String= _projectConfigFile.get_base_dir().path_join("game.json")
	if !FileAccess.file_exists(_gameJsonFile):
		printerr("game.json file not exists at: " + _gameJsonFile)
		return Error.ERR_FILE_NOT_FOUND
	
	# 规范化父工程根目录路径
	var _projectDir = ProjectSettings.globalize_path(_projectConfigFile.get_base_dir()).simplify_path()
	# 规范化本次分包导出目录路径
	var _exportDir = ProjectSettings.globalize_path(exportPckPath.get_base_dir()).simplify_path()
	if !_exportDir.begins_with(_projectDir) || _projectDir == _exportDir:
		printerr("export path should be inside a sub directory of " + _projectDir + ", current is " + _exportDir)
		return Error.ERR_FILE_BAD_PATH
	
	# 打开分包导出目录句柄
	var _exportDirAccess = DirAccess.open(_exportDir)
	
	# 调用引擎保存分包主包
	var _res = save_pack(preset, debug, exportPckPath);
	# 遍历需要随包导出的动态库文件并打印信息
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)
	if _res.result != Error.OK:
		return _res.result
	
	# 取分包主包文件名
	var _fileName = exportPckPath.get_file()
	
	# 读取是否开启 brotli 压缩
	var _brotliOn = preset.get_or_env("douyin_optimize/brotli_on", "")
	# 读取 brotli 压缩策略
	var _brotliPolicy = preset.get_or_env("douyin_optimize/brotli_policy", "")
	ExportHelper.ExportPack(self, preset, debug, exportPckPath, _brotliOn, _brotliPolicy)
	
	# 计算分包相对父工程的根目录名
	var _subpackageRoot = ResolveSubpackageRoot(_projectConfigFile, exportPckPath)
	# 把分包名称与根目录写入 game.json
	var _err = WriteGameJson(_gameJsonFile, preset.get_or_env("douyin/subpackage_name", ""), _subpackageRoot)

	if !FileAccess.file_exists(_exportDir.path_join("game.js")):
		# 打开分包目录下的 game.js
		var _fa = FileAccess.open(_exportDir.path_join("game.js"), FileAccess.WRITE)
		_fa.close() # empty file

	return Error.OK
	
# 计算分包目录相对父工程根目录的相对路径
func ResolveSubpackageRoot(projectConfigFile: String, exportPackPath: String)-> String:
	# 规范化父工程根目录路径
	var _projectDir = ProjectSettings.globalize_path(projectConfigFile.get_base_dir()).simplify_path()
	# 规范化分包导出目录路径
	var _packageDir = ProjectSettings.globalize_path(exportPackPath.get_base_dir()).simplify_path()
	return _packageDir.replace(_projectDir + "/", "")

# 向 game.json 追加分包记录 已存在则直接成功
func WriteGameJson(filePath: String, name: String, root: String) -> Error:
	# 新建 JSON 解析器
	var _json = JSON.new()
	# 解析 game.json 文件内容
	var _err = _json.parse(FileAccess.get_file_as_string(filePath))
	if _err != Error.OK:
		return _err
	# 取出解析后的字典数据
	var _data = _json.data
	if typeof(_data) != TYPE_DICTIONARY:
		printerr("invalid game json file, please re-export project. " + filePath)
		return Error.ERR_INVALID_DATA
	# 取出或初始化 subpackages 数组
	var _subpackages = _data.get_or_add("subpackages", [])
	# 遍历已有分包查找同名同根目录项
	for _x in _subpackages:
		if _x.get("name") == name && _x.get("root") == root:
			return Error.OK
	_subpackages.push_back({ "name": name, "root": root })
	# 打开 game.json 准备写回
	var _fa = FileAccess.open(filePath, FileAccess.WRITE)
	if _fa == null:
		return FileAccess.get_open_error()
	_fa.store_string(JSON.stringify(_data, "    "))
	_fa.close()
	return Error.OK
	
