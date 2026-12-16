extends RefCounted
class_name ExportTemplates

# 模板管理器单例对象
static var instance: ExportTemplates;

# 一种模板变体 , 记下载地址和本地路径 .
class TemplateVariant:
	# 模板压缩包的远程下载地址
	var downloadUrl: String;
	# 模板压缩包的本地路径
	var localPath: String;
	# 模板压缩包校验用的 md5 值
	var md5: String;
	# 用远程地址与 md5 构造模板变体
	static func MakeRemote(url: String, md5: String) -> TemplateVariant:
		# 创建模板变体实例
		var _item = new()
		_item.downloadUrl = url
		_item.md5 = md5
		return _item
		
# 一套发布模板的信息 .
class TemplateInfo:
	# 模板名称
	var name: String;
	# 发布版模板变体
	var release: TemplateVariant;
	# 调试版模板变体
	var debug: TemplateVariant
	# 是否仅允许使用本地模板
	var localOnly: bool = false
	# 用本地路径构造仅本地可用的模板信息
	static func MakeLocal(name: String, releaseLocalPath: String, debugLocalPath: String) -> TemplateInfo:
		# 创建模板信息实例
		var _info = new()
		_info.name = name;
		_info.release = TemplateVariant.new()
		_info.release.localPath = releaseLocalPath
		_info.debug = TemplateVariant.new()
		_info.debug.localPath = debugLocalPath
		return _info
	# 用已有模板变体构造模板信息
	static func Make(name: String, release: TemplateVariant, debug: TemplateVariant) -> TemplateInfo:
		# 创建模板信息实例
		var _info = new()
		_info.name = name
		_info.release = release
		_info.debug = debug
		return _info


# 模板名称到模板信息的映射字典
var templates: Dictionary
# 模板下载缓存目录路径
var downloadDir: String


# 初始化模板管理器 当前统一使用远程模板
func _init() -> void:
	# 注释掉的原代码 -- 发布模板本地文件路径 webRelease.zip
	# 注释掉的原代码 -- 调试模板本地文件路径 webDebug.zip
	# 注释掉的原代码 -- 用本地路径创建 web 模板信息
	# 注释掉的原代码 -- 将 web 模板标记为仅本地可用
	# 注释掉的原代码 -- 把 web 模板写入模板表
	pass # always use remote template

# 返回默认模板名称 web
func GetDefaultTemplate() -> String:
	return "web"

# 解析模板本地压缩包路径 必要时校验 md5
func ResolveTemplateLocalPath(name: String, debug: bool) -> String:
	# 按名称取出模板信息
	var _info = templates.get(name)
	if _info == null:
		return ""
	# 根据调试标记选择对应模板变体
	var _variant :TemplateVariant = _info.debug if debug else _info.release
	
	# 先尝试使用变体自带的本地路径
	var _localPath := _variant.localPath
	if !_localPath.is_empty():
		return _localPath
	elif _info.localOnly:
		return ""
		
	## 查找已缓存的下载文件
	_localPath = GetDownloadPath(name, debug)
	if !FileAccess.file_exists(_localPath):
		return ""

	# 标记本地压缩包是否通过 md5 校验
	var _isValidated = false

	if !_variant.md5.is_empty():
		# 计算本地压缩包的 md5 值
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
		
# 返回模板压缩包在下载缓存目录中的路径
func GetDownloadPath(name: String, debug: bool) -> String:
	return GetDownloadDir().path_join("%s%s.zip" % [name, "Debug" if debug else "Release"])

# 注册或更新一个模板的两套变体
func AddTemplate(name: String, release: TemplateVariant, debug: TemplateVariant):
	if templates.has(name):
		# 取出已有模板信息
		var _info = templates.get(name)
		_info.release = release
		_info.debug = debug
	else:
		# 新建模板信息并写入字典
		var _info = TemplateInfo.Make(name, release, debug)
		templates.set(name, _info);

# 返回所有已注册模板的名称
func GetAvailableTemplates() -> Array[String]:
	return templates.keys()
	

# 从 CDN 下载模板压缩包
func DownloadTemplate(name: String, debug: bool) -> Error:
	if !templates.has(name):
		printerr("template info not found: " + name)
		return Error.ERR_INVALID_PARAMETER
	
	# 先检查本地是否已有可用模板缓存
	var _resolvedLocalPath = ResolveTemplateLocalPath(name, debug);
	if !_resolvedLocalPath.is_empty():
		return _resolvedLocalPath;
	
	# 取出模板信息
	var _info: TemplateInfo = templates.get(name)
	# 按调试标记选择模板变体
	var _variant : TemplateVariant = _info.debug if debug else _info.release

	if _variant.downloadUrl.is_empty():
		printerr("template download url unknown")
		return Error.FAILED
		
	# 计算模板最终缓存路径
	var _localPath = GetDownloadPath(name, debug)
	
	# 构造临时下载文件路径
	var _downloadPath = _localPath + ".tmp"
	if FileAccess.file_exists(_downloadPath):
		DirAccess.remove_absolute(_downloadPath)
		
	# 取模板下载地址
	var _url = _variant.downloadUrl
	print("begin download: %s" % [_url])
	
	# 下载模板压缩包到临时文件
	var _err := ExportHelper.DownloadFile(_url, _downloadPath);
	if _err != OK:
		return _err
		
	_err = DirAccess.rename_absolute(_downloadPath, _localPath)
	if _err != OK:
		return _err
	print("downloaded: %s" % [_localPath])
	_variant.localPath = _localPath
	
	return OK

# 返回模板下载缓存目录 不存在时自动创建
func GetDownloadDir() -> String:
	if downloadDir.is_empty():
		# 读取当前引擎版本信息
		var _versionInfo := Engine.get_version_info()
		# 读取编辑器缓存根目录
		var _cacheDir := EditorInterface.get_editor_paths().get_cache_dir()
		downloadDir = _cacheDir.path_join("tt-templates").path_join("%d.%d" % [_versionInfo.major, _versionInfo.minor])
		if !DirAccess.dir_exists_absolute(downloadDir):
			DirAccess.make_dir_recursive_absolute(downloadDir);
			
	return downloadDir
	
# 返回插件自带的 templates 目录绝对路径
func GetSdkDir() -> String:
	return ProjectSettings.globalize_path("./addons/ttsdk.editor/templates")
	
# 获取模板管理器单例 不存在时创建
static func GetInstance()-> ExportTemplates:
	if instance == null:
		instance = new();
	return instance;
	
# 销毁模板管理器单例引用
static func DeleteInstance():
	instance = null;
