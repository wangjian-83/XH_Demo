# 配置库 , 负责读 JSON 配置并做内存缓存 .
class_name ConfigDB
extends RefCounted

# 已读配置缓存 , 键为路径 .
var cache: Dictionary = {}


# 读一个 JSON 配置文件 , 失败返回回退值 .
func LoadJson(path: String, fallback: Variant = null) -> Variant:
	if cache.has(path):
		return cache[path]
	if not FileAccess.file_exists(path):
		return fallback
	# 配置文本 .
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return fallback
	# JSON 解析器 .
	var _parser := JSON.new()
	# 解析返回码 .
	var _err := _parser.parse(_text)
	if _err != OK:
		push_error("JSON 解析失败 %s:%d %s" % [path, _parser.get_error_line(), _parser.get_error_message()])
		return fallback
	cache[path] = _parser.data
	return _parser.data


# 读游戏主配置 , 并按平台覆盖对应段 .
func Config() -> Dictionary:
	# 基础配置副本 .
	var _base: Dictionary = (LoadJson("res://Assets/Config/game.json", {}) as Dictionary).duplicate(true)
	# 平台标识 .
	var _platformId := str(_base.get("platformId", "desktop")).strip_edges()
	if _platformId.is_empty():
		_platformId = "desktop"
	# 平台覆盖配置 .
	var _overlay: Variant = LoadJson("res://Assets/Config/platform/%s.json" % _platformId, {})
	if _overlay is Dictionary:
		# 合并后的平台配置 .
		var _merged: Dictionary = _base.get("platform", {})
		_merged.merge(_overlay as Dictionary, true)
		_base["platform"] = _merged
	return _base


# 读模块开关配置 .
func ModulesConfig() -> Dictionary:
	return LoadJson("res://Assets/Config/modules.json", {"enabled": [], "disabled": []}) as Dictionary


# 手动写入一份配置缓存 .
func CacheJson(path: String, value: Variant) -> void:
	cache[path] = value


# 清空配置缓存 .
func Clear() -> void:
	cache.clear()
