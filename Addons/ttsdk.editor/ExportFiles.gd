@abstract
extends RefCounted
class_name ExportFile

@abstract
# 抽象方法 返回目标文件已存在时是否跳过写入
func IsIgnoreExist() -> bool;

@abstract
# 抽象方法 返回导出目录下的目标文件名
func GetFileName() -> String;

# 默认不提示已存在文件错误 子类可按需覆盖
func GetExistFileError() -> String:
	return ""
	
# 默认读取已存在文件返回成功 子类可覆盖以合并旧配置
func ReadExist(fa: FileAccess) -> Error:
	return Error.OK
	
@abstract
# 抽象方法 把配置内容写入目标文件
func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void;

# project.config.json 文件 .
class TTProjectConfigFile extends ExportFile:
	# 缓存 project.config.json 解析后的字典数据
	var data := {}
	# project.config.json 已存在时也要重写 因此不跳过
	func IsIgnoreExist()->bool:
		return false;
	# 读取已有 project.config.json 解析并合并到 data
	func ReadExist(fa: FileAccess) -> Error:
		# 读取文件全文文本
		var _text := fa.get_as_text()
		# 新建 JSON 解析器
		var _json := JSON.new()
		# 解析文本并检查错误码
		var _err := _json.parse(_text)
		if _err != Error.OK:
			printerr(_json.get_error_message())
			return _err
		if typeof(_json.data) != TYPE_DICTIONARY:
			return Error.ERR_INVALID_DATA
		# 解析结果转为字典
		var _dict : Dictionary = _json.data
		# 遍历字典键值 合并进当前缓存
		for _key in _dict.keys():
			data.set(_key, _dict.get(_key))
		return Error.OK
		
	# 组装 project.config.json 内容并写回文件
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		data.set("appid", config.appId)
		if !data.has("projectname"):
			data.set("projectname", ProjectSettings.get_setting("application/config/name"))
		# 取出或初始化 packOptions 段
		var _packOptions = data.get_or_add("packOptions", {})
		# 取出或初始化打包包含列表
		var _packOptionsInclude = _packOptions.get_or_add("include", [])
		# 取出或初始化打包忽略列表
		var _packOptionsIgnore = _packOptions.get_or_add("ignore", [])
		
		# 定义局部辅助函数 仅在缺失时向列表追加一条忽略规则
		var _addPackOptionIfMissing = func(arr: Array, type: String, value: String):
			# 遍历已有规则查找重复项
			for _x in arr:
				if _x.get("type") == type && _x.get("value") == value:
					return
			arr.push_back({"type": type, "value": value})
		_addPackOptionIfMissing.call(_packOptionsIgnore, "folder", "__MACOSX")
		_addPackOptionIfMissing.call(_packOptionsIgnore, "file", ".gdignore")
		
		# 取出或初始化 setting 段
		var _setting = data.get_or_add("setting", {})
		_setting.set("urlCheck", false if config.debugOn else true)
		
		# 取出或初始化 engineInfos 段
		var _engineInfo = data.get_or_add("engineInfos", [])
		# 定义局部辅助函数 写入或更新引擎版本记录
		var _addEngineInfoIfMissing = func(arr: Array, name: String, version: String):
			# 遍历已有引擎记录按名称匹配
			for _x in arr:
				if _x.get("name") == name:
					_x.set("version", version)
					return
			arr.push_back({"name": name, "version": version})
		# 读取当前 Godot 引擎版本信息
		var _vi = Engine.get_version_info()
		_addEngineInfoIfMissing.call(_engineInfo, "godot", "%d.%d.%d" % [_vi.major, _vi.minor, _vi.patch])
		fa.store_string(JSON.stringify(data, "  "))
		
	# 返回该配置类对应的文件名 project.config.json
	func GetFileName() -> String:
		return "project.config.json"

# game.json 文件 .
class TTGameJsonFile extends ExportFile:
	# 缓存 game.json 中的 subpackages 列表
	var subpackages: Array
	# game.json 每次都要重写 因此不跳过
	func IsIgnoreExist() -> bool:
		return false
		
	# 读取旧 game.json 并合并其中已有的分包列表
	func ReadExist(fa: FileAccess) -> Error:
		# 读取文件全文文本
		var _text := fa.get_as_text()
		# 新建 JSON 解析器
		var _json := JSON.new()
		# 解析文本并检查错误码
		var _err := _json.parse(_text)
		if _err != Error.OK:
			printerr(_json.get_error_message())
			return _err
		if typeof(_json.data) != TYPE_DICTIONARY:
			return Error.ERR_INVALID_DATA
		if typeof(_json.data.get("subpackages")) == TYPE_ARRAY:
			# 当前尚无分包列表时直接复制旧数据 否则逐项合并
			if subpackages == null:
				subpackages = _json.data["subpackages"].duplicate()
			else:
				# 遍历旧分包列表 补齐 name 与 root 后合并
				for _x in _json.data["subpackages"]:
					if _x.has('name') && _x.has('root'):
						AddSubpackageIfMissing(_x['name'], _x['root'])
		return Error.OK
	# 向分包列表追加一项 已存在同名同根目录则跳过
	func AddSubpackageIfMissing(name: String, root: String) -> void:
		if subpackages == null:
			subpackages = [{"name": name, "root": root}]
		else:
			# 遍历现有分包查找重复项
			for _x in subpackages:
				if _x.get("name") == name && _x.get("root") == root:
					return
			subpackages.push_back({"name": name, "root": root})
	# 从分包列表移除匹配的分包项
	func RemoveSubpackageIfExists(name: String, root: String) -> void:
		if subpackages == null:
			return
		# 按索引遍历分包列表
		for _i in subpackages.size():
			if subpackages[_i].get("name") == name && subpackages[_i].get("root") == root:
				subpackages.remove_at(_i)
				_i = _i - 1;
	# 根据导出配置生成 game.json 内容并写入
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		if config.subpackageOn:
			AddSubpackageIfMissing(config.subpackageInfo.name, config.subpackageInfo.root)
		else:
			RemoveSubpackageIfExists(config.subpackageInfo.name, config.subpackageInfo.root)
		# 组装 game.json 的完整字典内容
		var _dict = {
			"deviceOrientation": "portrait" if config.deviceOrientation == 0 else "landscape",
			"menuButtonStyle": "dark",
			"enableWebGL2": true,
			"enableIOSHighPerformanceMode" : true,
			"enableIOSHighPerformanceModePlus" : config.enableIosHpp,
			"subpackages": subpackages if subpackages != null else [],
			# 写入 Godot 插件版本与提供方 ID 信息
			"plugins": { 
				"GodotPlugin" : { 
					"version": config.godotPluginInfo.version, 
					"provider": config.godotPluginInfo.providerId
				}
			}
		}
		fa.store_string(JSON.stringify(_dict, "  "))
		
	# 返回该配置类对应的文件名 game.json
	func GetFileName() -> String:
		return "game.json"


# game.js 文件 .
class TTGameJsFile extends ExportFile:
	# 默认需要重写 game.js 不跳过
	func IsIgnoreExist() -> bool:
		return true
	# 写入抖音小游戏入口脚本 game.js 的模板内容
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		fa.store_string("""
function createCanvas() {
	# JS 模板 读取抖音系统信息
	const systemInfo = tt.getSystemInfoSync();
	# JS 模板 创建画布并按像素比放大
	const canvas = tt.createCanvas();
    canvas.width = systemInfo.screenWidth * systemInfo.pixelRatio;
    canvas.height = systemInfo.screenHeight * systemInfo.pixelRatio;
	return canvas;
}

function loadLauncher() {
	# JS 模板 启动器加载前再次读取系统信息
	const systemInfo = tt.getSystemInfoSync();
	console.log("systemInfo.SDKVersion", systemInfo.SDKVersion)
	if (systemInfo.SDKVersion < "3.95.0") {
		console.warn("using embed godot launcher.")
		return require("./godot.launcher.js")
	} else {
		return requirePlugin("GodotPlugin/index.js");
	}
}

function main() {
	# JS 模板 选择对应 SDK 版本的启动器
	const launcher = loadLauncher();

	launcher.start({
		canvas: createCanvas(),
		config: require('./godot.config.js')
	});
}

main();

/* keep this lines
tt.navigateToScene
*/

""")

	# 返回该配置类对应的文件名 game.js
	func GetFileName() -> String:
		return "game.js"

# godot.config.js 文件 .
class GameConfigFile extends ExportFile:
	# godot.config.js 默认需要重写 不跳过
	func IsIgnoreExist() -> bool:
		return true
	# 写入 godot.config.js 模板并填充运行时参数
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		fa.store_string("""
module.exports = {
	mainPack: '{mainPack}',
    executable: 'godot/godot',
	canvasResizePolicy: {canvasResizePolicy},
	args: [{args}],
	
	mainWasm: '{mainWasm}',
	godotModule: 'godot/godot.js',
	godotVersion: '{godotVersion}',
	godotTemplate: '{godotTemplate}',
	subpackages: [{subpackages}],
	forceTTAudioContext: {forceTTAudioContext},
}		
""".format({
	# 用实际导出报告与配置填充模板占位符
	"mainPack": report.packFileRelative,
	"mainWasm": report.wasmFileRelative,
	"canvasResizePolicy": str(config.canvasResizePolicy),
	"args": GetArgsStr(config),
	"godotVersion": GetEngineVersionStr(),
	"subpackages": GetSubpackagesStr(config),
	"forceTTAudioContext": "true" if config.forceTtAudioContext else "false",
	"godotTemplate": config.exportTemplate
}) );
	
	# 返回该配置类对应的文件名 godot.config.js
	func GetFileName() -> String:
		return "godot.config.js"
	# 生成 godot.config.js 中 subpackages 字段的字符串
	func GetSubpackagesStr(config: ExportConfig) -> String:
		return "'%s'" % config.subpackageInfo.name if config.subpackageOn else ""
	# 生成当前 Godot 引擎版本号的点分字符串
	func GetEngineVersionStr() -> String:
		# 读取当前引擎版本信息
		var _versionInfo = Engine.get_version_info()
		return "%d.%d.%d" % [_versionInfo.major, _versionInfo.minor, _versionInfo.patch]
	# 生成启动参数列表 调试且开启远程调试时附带调试地址
	func GetArgsStr(config: ExportConfig) -> String:
		# 累积参数文本 默认为空
		var _ret = ""
		if config.debugOn && config.remoteDebuggerOn:
			_ret = _ret + "'--remote-debug'"
			_ret = _ret + ", " + "'" + config.remoteDebuggerUrl + "'"
		return _ret
