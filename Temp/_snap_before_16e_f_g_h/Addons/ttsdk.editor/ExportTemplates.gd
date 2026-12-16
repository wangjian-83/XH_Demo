extends RefCounted
class_name ExportTemplates

static var instance: ExportTemplates;

class TemplateVariant:
	var downloadUrl: String;
	var localPath: String;
	var md5: String;
	static func MakeRemote(url: String, md5: String) -> TemplateVariant:
		var _item = new()
		_item.downloadUrl = url
		_item.md5 = md5
		return _item
		
class TemplateInfo:
	var name: String;
	var release: TemplateVariant;
	var debug: TemplateVariant
	var localOnly: bool = false
	static func MakeLocal(name: String, releaseLocalPath: String, debugLocalPath: String) -> TemplateInfo:
		var _info = new()
		_info.name = name;
		_info.release = TemplateVariant.new()
		_info.release.localPath = releaseLocalPath
		_info.debug = TemplateVariant.new()
		_info.debug.localPath = debugLocalPath
		return _info
	static func Make(name: String, release: TemplateVariant, debug: TemplateVariant) -> TemplateInfo:
		var _info = new()
		_info.name = name
		_info.release = release
		_info.debug = debug
		return _info


var templates: Dictionary
var downloadDir: String


func _init() -> void:
	#var release_local = GetSdkDir().path_join("webRelease.zip")
	#var debug_local = GetSdkDir().path_join("webDebug.zip")
	#var web_template = TemplateInfo.MakeLocal("web", release_local, debug_local)
	#web_template.localOnly = true
	#templates.set("web", web_template)
	pass # always use remote template

func GetDefaultTemplate() -> String:
	return "web"

func ResolveTemplateLocalPath(name: String, debug: bool) -> String:
	var _info = templates.get(name)
	if _info == null:
		return ""
	var _variant :TemplateVariant = _info.debug if debug else _info.release
	
	var _localPath := _variant.localPath
	if !_localPath.is_empty():
		return _localPath
	elif _info.localOnly:
		return ""
		
	## search for cached download
	_localPath = GetDownloadPath(name, debug)
	if !FileAccess.file_exists(_localPath):
		return ""

	var _isValidated = false

	if !_variant.md5.is_empty():
		var _md5: String = FileAccess.get_md5(_localPath)
		if _md5.to_lower() == _variant.md5.to_lower():
			_isValidated = true
		else:
			print("template's md5 mis matched: expected %s, got %s. %s" % [_variant.md5, _md5, _localPath])
			_isValidated = false

	if _isValidated:
		_variant.localPath = _localPath
		return _localPath
	else:
		DirAccess.remove_absolute(_localPath)
		return ""
		
func GetDownloadPath(name: String, debug: bool) -> String:
	return GetDownloadDir().path_join("%s%s.zip" % [name, "Debug" if debug else "Release"])

func AddTemplate(name: String, release: TemplateVariant, debug: TemplateVariant):
	if templates.has(name):
		var _info = templates.get(name)
		_info.release = release
		_info.debug = debug
	else:
		var _info = TemplateInfo.Make(name, release, debug)
		templates.set(name, _info);

func GetAvailableTemplates() -> Array[String]:
	return templates.keys()
	

# 从 cdn 下载 template
func DownloadTemplate(name: String, debug: bool) -> Error:
	if !templates.has(name):
		printerr("template info not found: " + name)
		return Error.ERR_INVALID_PARAMETER
	
	var _resolvedLocalPath = ResolveTemplateLocalPath(name, debug);
	if !_resolvedLocalPath.is_empty():
		return _resolvedLocalPath;
	
	var _info: TemplateInfo = templates.get(name)
	var _variant : TemplateVariant = _info.debug if debug else _info.release

	if _variant.downloadUrl.is_empty():
		printerr("template download url unknown")
		return Error.FAILED
		
	var _localPath = GetDownloadPath(name, debug)
	
	var _downloadPath = _localPath + ".tmp"
	if FileAccess.file_exists(_downloadPath):
		DirAccess.remove_absolute(_downloadPath)
		
	var _url = _variant.downloadUrl
	print("begin download: %s" % [_url])
	
	var _err := ExportHelper.DownloadFile(_url, _downloadPath);
	if _err != OK:
		return _err
		
	_err = DirAccess.rename_absolute(_downloadPath, _localPath)
	if _err != OK:
		return _err
	print("downloaded: %s" % [_localPath])
	_variant.localPath = _localPath
	
	return OK

func GetDownloadDir() -> String:
	if downloadDir.is_empty():
		var _versionInfo := Engine.get_version_info()
		var _cacheDir := EditorInterface.get_editor_paths().get_cache_dir()
		downloadDir = _cacheDir.path_join("tt-templates").path_join("%d.%d" % [_versionInfo.major, _versionInfo.minor])
		if !DirAccess.dir_exists_absolute(downloadDir):
			DirAccess.make_dir_recursive_absolute(downloadDir);
			
	return downloadDir
	
func GetSdkDir() -> String:
	return ProjectSettings.globalize_path("./addons/ttsdk.editor/templates")
	
static func GetInstance()-> ExportTemplates:
	if instance == null:
		instance = new();
	return instance;
	
static func DeleteInstance():
	instance = null;
