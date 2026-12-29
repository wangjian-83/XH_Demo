# 内容寻址网关 , 优先读热更目录 , 找不到再回退主包 .
class_name AssetGateway
extends RefCounted

# 内容相对键到主包目录的映射 .
const BUNDLED_ROOTS := {
	"config/": "res://Assets/Config/",
	"data/": "res://Assets/Config/data/",
	"ai/": "res://Assets/Config/ai/",
	"battleFlows/": "res://Assets/Config/BattleFlows/",
	"art/": "res://Assets/Resources/Texture/",
	"adventureMaps/": "res://Assets/Resources/MapData/",
}
# 热更内容根目录 .
const REMOTE_BASE := "user://content"

# 编辑器里也强制走远端内容的开关。
static var AllowRemoteInEditorForTest := false

# 平台桥 .
var platform: PlatformBridge
# 游戏配置快照 .
var gameConfig: Dictionary = {}
# 当前远端内容根 .
var remoteRoot := ""
# 远端内容清单 .
var manifest: Dictionary = {}
# 贴图缓存 .
var textureCache: Dictionary = {}
# JSON 缓存 .
var jsonCache: Dictionary = {}
# 字体缓存 .
var fontCache: Dictionary = {}


# 内容相对键换算成主包路径 .
static func BundledPath(rel: String) -> String:
	# 去掉前导斜杠后的相对路径 .
	var _clean := rel.trim_prefix("/")
	# 逐个尝试内置根目录 .
	for _prefix in BUNDLED_ROOTS:
		if _clean.begins_with(_prefix):
			return str(BUNDLED_ROOTS[_prefix]) + _clean.trim_prefix(_prefix)
	return "res://Assets/" + _clean


# 设置平台桥和游戏配置。
func Setup(platformRef: PlatformBridge, configRef: Dictionary) -> void:
	platform = platformRef
	gameConfig = configRef
	Refresh()


# 当前环境是否启用远端内容 .
static func RemoteContentEnabled() -> bool:
	return OS.has_feature("template") or AllowRemoteInEditorForTest


# 重读远端清单并清空缓存 .
func Refresh() -> void:
	remoteRoot = ""
	manifest = {}
	if RemoteContentEnabled():
		# 远端清单文件路径 .
		var _manifestPath := REMOTE_BASE.path_join("current.json")
		if FileAccess.file_exists(_manifestPath):
			# 清单文件文本 .
			var _text := FileAccess.get_file_as_string(_manifestPath)
			# JSON 解析器 .
			var _parser := JSON.new()
			if _parser.parse(_text) == OK and _parser.data is Dictionary:
				manifest = _parser.data as Dictionary
				# 清单版本号（白名单校验防本地 current.json 被篡改拼接非法路径）.
				var _version := str(manifest.get("version", "")).strip_edges()
				if IsValidVersion(_version):
					remoteRoot = REMOTE_BASE.path_join(_version)
	textureCache.clear()
	jsonCache.clear()
	fontCache.clear()


# 校验内容版本号仅含安全字符且不含路径穿越片段 .
static func IsValidVersion(version: String) -> bool:
	if version.is_empty() or version.length() > 64 or version.contains(".."):
		return false
	var _re := RegEx.new()
	if _re.compile("^[A-Za-z0-9._-]+$") != OK:
		return false
	return _re.search(version) != null


# 当前远端内容版本号 .
func RemoteVersion() -> String:
	return str(manifest.get("version", ""))


# 当前远端内容根目录 .
func RemoteRoot() -> String:
	return remoteRoot


# 是否存在可用的远端内容 .
func HasRemoteContent() -> bool:
	return not remoteRoot.is_empty()


# 内容相对键换算成远端路径 , 不存在返回空 .
func RemotePath(rel: String) -> String:
	if remoteRoot.is_empty():
		return ""
	# 远端资源文件路径 .
	var _path := remoteRoot.path_join(rel.trim_prefix("/"))
	if FileAccess.file_exists(_path):
		return _path
	return ""


# 内容相对键解析成最终可读路径 , 远端优先 .
func Resolve(rel: String) -> String:
	# 远端文件路径 .
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		return _remote
	return BundledPath(rel)


# 内容相对键是否存在 .
func Exists(rel: String) -> bool:
	# 解析后的资源路径 .
	var _path := Resolve(rel)
	return FileAccess.file_exists(_path) or ResourceLoader.exists(_path)


# 读文本内容 , 缺失时回退 .
func ReadText(rel: String, fallback: String = "") -> String:
	# 远端文件路径 .
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		return FileAccess.get_file_as_string(_remote)
	# 内置文件路径 .
	var _bundled := BundledPath(rel)
	if FileAccess.file_exists(_bundled):
		return FileAccess.get_file_as_string(_bundled)
	return fallback


# 读 JSON 内容 , 带缓存与回退 .
func LoadJson(rel: String, fallback: Variant = null) -> Variant:
	if jsonCache.has(rel):
		return jsonCache[rel]
	# 远端文件路径 .
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		# 远端 JSON 解析结果 .
		var _parsedRemote: Variant = ParseJsonFile(_remote)
		if _parsedRemote != null:
			jsonCache[rel] = _parsedRemote
			return _parsedRemote
		return fallback
	# 内置文件路径 .
	var _bundled := BundledPath(rel)
	if FileAccess.file_exists(_bundled):
		# 内置 JSON 解析结果 .
		var _parsedBundled: Variant = ParseJsonFile(_bundled)
		if _parsedBundled != null:
			jsonCache[rel] = _parsedBundled
			return _parsedBundled
	if ResourceLoader.exists(_bundled):
		# 加载到的内置资源 .
		var _res: Variant = load(_bundled)
		if _res is JSON:
			jsonCache[rel] = (_res as JSON).data
			return jsonCache[rel]
		if _res is Dictionary or _res is Array:
			jsonCache[rel] = _res
			return _res
	return fallback


# 读贴图内容 , 带缓存 .
func LoadTexture(rel: String) -> Texture2D:
	if textureCache.has(rel):
		return textureCache[rel]
	# 远端图片路径 .
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		# 远端图片对象 .
		var _image := Image.load_from_file(_remote)
		if _image != null:
			# 远端图片转成的贴图 .
			var _texture := ImageTexture.create_from_image(_image)
			textureCache[rel] = _texture
			return _texture
	# 内置图片路径 .
	var _bundled := BundledPath(rel)
	if ResourceLoader.exists(_bundled):
		# 内置贴图 .
		var _texture := load(_bundled) as Texture2D
		if _texture != null:
			textureCache[rel] = _texture
			return _texture
	if FileAccess.file_exists(_bundled):
		# 内置图片对象 .
		var _image := Image.load_from_file(_bundled)
		if _image != null:
			# 内置图片转成的贴图 .
			var _texture := ImageTexture.create_from_image(_image)
			textureCache[rel] = _texture
			return _texture
	return null


# 读字体内容 , 带缓存 .
func LoadFont(rel: String) -> Font:
	if fontCache.has(rel):
		return fontCache[rel]
	# 远端字体路径 .
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		# 远端字体文件对象 .
		var _dynamicFont := FontFile.new()
		if _dynamicFont.load_dynamic_font(_remote) == OK:
			fontCache[rel] = _dynamicFont
			return _dynamicFont
	# 内置字体路径 .
	var _bundled := BundledPath(rel)
	if ResourceLoader.exists(_bundled):
		# 内置字体资源 .
		var _font := load(_bundled) as Font
		if _font != null:
			fontCache[rel] = _font
			return _font
	return null


# 按图标名读图标贴图 .
func LoadIcon(iconName: String) -> Texture2D:
	if textureCache.has("icon:" + iconName):
		return textureCache["icon:" + iconName]
	# 按扩展名顺序尝试图标 .
	for _extValue in [".svg", ".png", ".webp"]:
		# 当前扩展名 .
		var _ext: String = str(_extValue)
		# 当前图标文件路径 .
		var _path := "res://Assets/Resources/Texture/icons/" + iconName + _ext
		if ResourceLoader.exists(_path):
			# 加载到的图标贴图 .
			var _texture := load(_path) as Texture2D
			if _texture != null:
				textureCache["icon:" + iconName] = _texture
				return _texture
	return null


# 清空全部内容缓存 .
func ClearCache() -> void:
	textureCache.clear()
	jsonCache.clear()
	fontCache.clear()


# 解析单个 JSON 文件 , 失败返回空 .
func ParseJsonFile(path: String) -> Variant:
	# 文件文本 .
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return null
	# JSON 解析器 .
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		push_error("内容 JSON 解析失败 %s:%d %s" % [path, _parser.get_error_line(), _parser.get_error_message()])
		return null
	return _parser.data
