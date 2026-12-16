@abstract
extends RefCounted
class_name ExportFile

@abstract
func IsIgnoreExist() -> bool;

@abstract
func GetFileName() -> String;

func GetExistFileError() -> String:
	return ""
	
func ReadExist(fa: FileAccess) -> Error:
	return Error.OK
	
@abstract
func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void;

class TTProjectConfigFile extends ExportFile:
	var data := {}
	func IsIgnoreExist()->bool:
		return false;
	func ReadExist(fa: FileAccess) -> Error:
		var _text := fa.get_as_text()
		var _json := JSON.new()
		var _err := _json.parse(_text)
		if _err != Error.OK:
			printerr(_json.get_error_message())
			return _err
		if typeof(_json.data) != TYPE_DICTIONARY:
			return Error.ERR_INVALID_DATA
		var _dict : Dictionary = _json.data
		for _key in _dict.keys():
			data.set(_key, _dict.get(_key))
		return Error.OK
		
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		data.set("appid", config.appId)
		if !data.has("projectname"):
			data.set("projectname", ProjectSettings.get_setting("application/config/name"))
		var _packOptions = data.get_or_add("packOptions", {})
		var _packOptionsInclude = _packOptions.get_or_add("include", [])
		var _packOptionsIgnore = _packOptions.get_or_add("ignore", [])
		
		var _addPackOptionIfMissing = func(arr: Array, type: String, value: String):
			for _x in arr:
				if _x.get("type") == type && _x.get("value") == value:
					return
			arr.push_back({"type": type, "value": value})
		_addPackOptionIfMissing.call(_packOptionsIgnore, "folder", "__MACOSX")
		_addPackOptionIfMissing.call(_packOptionsIgnore, "file", ".gdignore")
		
		var _setting = data.get_or_add("setting", {})
		_setting.set("urlCheck", false if config.debugOn else true)
		
		var _engineInfo = data.get_or_add("engineInfos", [])
		var _addEngineInfoIfMissing = func(arr: Array, name: String, version: String):
			for _x in arr:
				if _x.get("name") == name:
					_x.set("version", version)
					return
			arr.push_back({"name": name, "version": version})
		var _vi = Engine.get_version_info()
		_addEngineInfoIfMissing.call(_engineInfo, "godot", "%d.%d.%d" % [_vi.major, _vi.minor, _vi.patch])
		fa.store_string(JSON.stringify(data, "  "))
		
	func GetFileName() -> String:
		return "project.config.json"

class TTGameJsonFile extends ExportFile:
	var subpackages: Array
	func IsIgnoreExist() -> bool:
		return false
		
	func ReadExist(fa: FileAccess) -> Error:
		var _text := fa.get_as_text()
		var _json := JSON.new()
		var _err := _json.parse(_text)
		if _err != Error.OK:
			printerr(_json.get_error_message())
			return _err
		if typeof(_json.data) != TYPE_DICTIONARY:
			return Error.ERR_INVALID_DATA
		if typeof(_json.data.get("subpackages")) == TYPE_ARRAY:
			if subpackages == null:
				subpackages = _json.data["subpackages"].duplicate()
			else:
				for _x in _json.data["subpackages"]:
					if _x.has('name') && _x.has('root'):
						AddSubpackageIfMissing(_x['name'], _x['root'])
		return Error.OK
	func AddSubpackageIfMissing(name: String, root: String) -> void:
		if subpackages == null:
			subpackages = [{"name": name, "root": root}]
		else:
			for _x in subpackages:
				if _x.get("name") == name && _x.get("root") == root:
					return
			subpackages.push_back({"name": name, "root": root})
	func RemoveSubpackageIfExists(name: String, root: String) -> void:
		if subpackages == null:
			return
		for _i in subpackages.size():
			if subpackages[_i].get("name") == name && subpackages[_i].get("root") == root:
				subpackages.remove_at(_i)
				_i = _i - 1;
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		if config.subpackageOn:
			AddSubpackageIfMissing(config.subpackageInfo.name, config.subpackageInfo.root)
		else:
			RemoveSubpackageIfExists(config.subpackageInfo.name, config.subpackageInfo.root)
		var _dict = {
			"deviceOrientation": "portrait" if config.deviceOrientation == 0 else "landscape",
			"menuButtonStyle": "dark",
			"enableWebGL2": true,
			"enableIOSHighPerformanceMode" : true,
			"enableIOSHighPerformanceModePlus" : config.enableIosHpp,
			"subpackages": subpackages if subpackages != null else [],
			"plugins": { 
				"GodotPlugin" : { 
					"version": config.godotPluginInfo.version, 
					"provider": config.godotPluginInfo.providerId
				}
			}
		}
		fa.store_string(JSON.stringify(_dict, "  "))
		
	func GetFileName() -> String:
		return "game.json"


class TTGameJsFile extends ExportFile:
	func IsIgnoreExist() -> bool:
		return true
	func Write(fa: FileAccess, config: ExportConfig, report: ExportReport) -> void:
		fa.store_string("""
function createCanvas() {
	const systemInfo = tt.getSystemInfoSync();
	const canvas = tt.createCanvas();
    canvas.width = systemInfo.screenWidth * systemInfo.pixelRatio;
    canvas.height = systemInfo.screenHeight * systemInfo.pixelRatio;
	return canvas;
}

function loadLauncher() {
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

	func GetFileName() -> String:
		return "game.js"

class GameConfigFile extends ExportFile:
	func IsIgnoreExist() -> bool:
		return true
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
	"mainPack": report.packFileRelative,
	"mainWasm": report.wasmFileRelative,
	"canvasResizePolicy": str(config.canvasResizePolicy),
	"args": GetArgsStr(config),
	"godotVersion": GetEngineVersionStr(),
	"subpackages": GetSubpackagesStr(config),
	"forceTTAudioContext": "true" if config.forceTtAudioContext else "false",
	"godotTemplate": config.exportTemplate
}) );
	
	func GetFileName() -> String:
		return "godot.config.js"
	func GetSubpackagesStr(config: ExportConfig) -> String:
		return "'%s'" % config.subpackageInfo.name if config.subpackageOn else ""
	func GetEngineVersionStr() -> String:
		var _versionInfo = Engine.get_version_info()
		return "%d.%d.%d" % [_versionInfo.major, _versionInfo.minor, _versionInfo.patch]
	func GetArgsStr(config: ExportConfig) -> String:
		var _ret = ""
		if config.debugOn && config.remoteDebuggerOn:
			_ret = _ret + "'--remote-debug'"
			_ret = _ret + ", " + "'" + config.remoteDebuggerUrl + "'"
		return _ret
