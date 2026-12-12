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

# 探针口：编辑器里也启用远端内容链路 .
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
	var _clean := rel.trim_prefix("/")
	for _prefix in BUNDLED_ROOTS:
		if _clean.begins_with(_prefix):
			return str(BUNDLED_ROOTS[_prefix]) + _clean.trim_prefix(_prefix)
	return "res://Assets/" + _clean


# 装配平台桥与游戏配置 .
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
		var _manifestPath := REMOTE_BASE.path_join("current.json")
		if FileAccess.file_exists(_manifestPath):
			var _text := FileAccess.get_file_as_string(_manifestPath)
			var _parser := JSON.new()
			if _parser.parse(_text) == OK and _parser.data is Dictionary:
				manifest = _parser.data as Dictionary
				var _version := str(manifest.get("version", ""))
				if not _version.is_empty():
					remoteRoot = REMOTE_BASE.path_join(_version)
	textureCache.clear()
	jsonCache.clear()
	fontCache.clear()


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
	var _path := remoteRoot.path_join(rel.trim_prefix("/"))
	if FileAccess.file_exists(_path):
		return _path
	return ""


# 内容相对键解析成最终可读路径 , 远端优先 .
func Resolve(rel: String) -> String:
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		return _remote
	return BundledPath(rel)


# 内容相对键是否存在 .
func Exists(rel: String) -> bool:
	var _path := Resolve(rel)
	return FileAccess.file_exists(_path) or ResourceLoader.exists(_path)


# 读文本内容 , 缺失时回退 .
func ReadText(rel: String, fallback: String = "") -> String:
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		return FileAccess.get_file_as_string(_remote)
	var _bundled := BundledPath(rel)
	if FileAccess.file_exists(_bundled):
		return FileAccess.get_file_as_string(_bundled)
	return fallback


# 读 JSON 内容 , 带缓存与回退 .
func LoadJson(rel: String, fallback: Variant = null) -> Variant:
	if jsonCache.has(rel):
		return jsonCache[rel]
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		var _parsedRemote: Variant = ParseJsonFile(_remote)
		if _parsedRemote != null:
			jsonCache[rel] = _parsedRemote
			return _parsedRemote
		return fallback
	var _bundled := BundledPath(rel)
	if FileAccess.file_exists(_bundled):
		var _parsedBundled: Variant = ParseJsonFile(_bundled)
		if _parsedBundled != null:
			jsonCache[rel] = _parsedBundled
			return _parsedBundled
	if ResourceLoader.exists(_bundled):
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
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		var _image := Image.load_from_file(_remote)
		if _image != null:
			var _texture := ImageTexture.create_from_image(_image)
			textureCache[rel] = _texture
			return _texture
	var _bundled := BundledPath(rel)
	if ResourceLoader.exists(_bundled):
		var _texture := load(_bundled) as Texture2D
		if _texture != null:
			textureCache[rel] = _texture
			return _texture
	if FileAccess.file_exists(_bundled):
		var _image := Image.load_from_file(_bundled)
		if _image != null:
			var _texture := ImageTexture.create_from_image(_image)
			textureCache[rel] = _texture
			return _texture
	return null


# 读字体内容 , 带缓存 .
func LoadFont(rel: String) -> Font:
	if fontCache.has(rel):
		return fontCache[rel]
	var _remote := RemotePath(rel)
	if not _remote.is_empty():
		var _dynamicFont := FontFile.new()
		if _dynamicFont.load_dynamic_font(_remote) == OK:
			fontCache[rel] = _dynamicFont
			return _dynamicFont
	var _bundled := BundledPath(rel)
	if ResourceLoader.exists(_bundled):
		var _font := load(_bundled) as Font
		if _font != null:
			fontCache[rel] = _font
			return _font
	return null


# 按图标名读图标贴图 .
func LoadIcon(iconName: String) -> Texture2D:
	if textureCache.has("icon:" + iconName):
		return textureCache["icon:" + iconName]
	for _extValue in [".svg", ".png", ".webp"]:
		var _ext: String = str(_extValue)
		var _path := "res://Assets/Resources/Texture/icons/" + iconName + _ext
		if ResourceLoader.exists(_path):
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
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return null
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		push_error("内容 JSON 解析失败 %s:%d %s" % [path, _parser.get_error_line(), _parser.get_error_message()])
		return null
	return _parser.data
