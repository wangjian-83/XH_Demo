# 地图本地加密缓存 , 单张替换式写入 user://world_cache .
extends RefCounted

# 缓存格式常量 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Core/worldcache/WorldCacheModel.gd")


# 可选角色缓存标识，空值沿用旧版缓存。
var cacheKey := ""


func _init(key: String = "") -> void:
	cacheKey = key


# 缓存文件是否存在 .
func Exists() -> bool:
	return FileAccess.file_exists(Path())


# 读缓存 , 不存在或损坏一律返回空 .
func Read() -> Dictionary:
	# 缓存文件路径 .
	var _path := Path()
	if not FileAccess.file_exists(_path):
		return {}
	# 缓存文件句柄 .
	var _rawFile := FileAccess.open(_path, FileAccess.READ)
	if _rawFile == null:
		return {}
	# 缓存文件原始长度 .
	var _rawLen := _rawFile.get_length()
	_rawFile.close()
	if _rawLen <= 0 or _rawLen > MODEL_DEFINE.MAX_FILE_BYTES:
		return {}
	# 加密缓存文件句柄 .
	var _file := FileAccess.open_encrypted_with_pass(_path, FileAccess.READ, MODEL_DEFINE.PASSPHRASE)
	if _file == null:
		return {}
	# 缓存文件内容字节 .
	var _payload := _file.get_buffer(_rawLen)
	_file.close()
	if _payload.size() < MODEL_DEFINE.HEADER_BYTES:
		return {}
	if _payload.slice(0, MODEL_DEFINE.MAGIC.length()).get_string_from_ascii() != MODEL_DEFINE.MAGIC:
		return {}
	if _payload.decode_u32(4) != MODEL_DEFINE.FORMAT_VERSION:
		return {}
	# 去掉头部后的压缩数据 .
	var _gz := _payload.slice(MODEL_DEFINE.HEADER_BYTES)
	if _gz.is_empty():
		return {}
	# 解压后的原始字节 .
	var _raw := _gz.decompress_dynamic(MODEL_DEFINE.MAX_RAW_BYTES, FileAccess.COMPRESSION_GZIP)
	if _raw.is_empty():
		return {}
	# JSON 解析器 .
	var _parser := JSON.new()
	if _parser.parse(_raw.get_string_from_utf8()) != OK or not (_parser.data is Dictionary):
		return {}
	return Normalize(_parser.data as Dictionary)


# 写缓存并替换旧图 , 失败返回 false .
func Write(map: Dictionary) -> bool:
	if map.is_empty():
		return false
	# JSON 文本字节 .
	var _raw := JSON.stringify(map).to_utf8_buffer()
	if _raw.is_empty() or _raw.size() > MODEL_DEFINE.MAX_RAW_BYTES:
		return false
	# gzip 压缩后的字节 .
	var _gz := _raw.compress(FileAccess.COMPRESSION_GZIP)
	if _gz.is_empty():
		return false
	# 待写入的完整缓存字节 .
	var _payload := PackedByteArray()
	_payload.append_array(MODEL_DEFINE.MAGIC.to_ascii_buffer())
	# 头部版本字节 .
	var _versionBytes := PackedByteArray()
	_versionBytes.resize(4)
	_versionBytes.encode_u32(0, MODEL_DEFINE.FORMAT_VERSION)
	_payload.append_array(_versionBytes)
	_payload.append_array(_gz)
	EnsureDir()
	# 缓存文件路径 .
	var _path := Path()
	# 临时文件路径 .
	var _tmp := TmpPath()
	if FileAccess.file_exists(_tmp):
		DirAccess.remove_absolute(_tmp)
	# 临时加密文件句柄 .
	var _file := FileAccess.open_encrypted_with_pass(_tmp, FileAccess.WRITE, MODEL_DEFINE.PASSPHRASE)
	if _file == null:
		push_error("world_cache: 打不开临时文件 " + _tmp)
		return false
	_file.store_buffer(_payload)
	_file.close()
	# 临时文件大小 .
	var _tmpSize := FileSize(_tmp)
	if not FileAccess.file_exists(_tmp) or _tmpSize <= 0 or _tmpSize > MODEL_DEFINE.MAX_FILE_BYTES:
		if FileAccess.file_exists(_tmp):
			DirAccess.remove_absolute(_tmp)
		push_error("world_cache: 临时文件写入失败 " + _tmp)
		return false
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	# 重命名返回码 .
	var _renameErr := DirAccess.rename_absolute(_tmp, _path)
	if _renameErr != OK:
		# 回退写入文件句柄 .
		var _fallback := FileAccess.open_encrypted_with_pass(_path, FileAccess.WRITE, MODEL_DEFINE.PASSPHRASE)
		if _fallback == null:
			DirAccess.remove_absolute(_tmp)
			push_error("world_cache: 写入失败 " + _path)
			return false
		_fallback.store_buffer(_payload)
		_fallback.close()
		DirAccess.remove_absolute(_tmp)
	return true


# 覆盖旧图的显式入口 .
func Replace(map: Dictionary) -> bool:
	return Write(map)


# 删除缓存 .
func Delete() -> bool:
	# 是否删掉了旧文件 .
	var _removed := false
	# 缓存文件路径 .
	var _path := Path()
	if FileAccess.file_exists(_path):
		_removed = DirAccess.remove_absolute(_path) == OK
	# 临时文件路径 .
	var _tmp := TmpPath()
	if FileAccess.file_exists(_tmp):
		DirAccess.remove_absolute(_tmp)
	return _removed


# 把 JSON 读回的浮点 tiles 与 counts 归一成整数 .
func Normalize(map: Dictionary) -> Dictionary:
	# 地图瓦片数据 .
	var _tiles: Variant = map.get("tiles", [])
	if _tiles is Array:
		# 遍历瓦片行 .
		for _rowRaw in _tiles:
			if _rowRaw is Array:
				# 当前瓦片行数组 .
				var _row: Array = _rowRaw
				# 遍历行内列 .
				for _x in range(_row.size()):
					_row[_x] = int(_row[_x])
	# 计数数据 .
	var _counts: Variant = map.get("counts", [])
	if _counts is Array:
		# 计数数组 .
		var _countList: Array = _counts
		# 遍历计数项 .
		for _i in range(_countList.size()):
			_countList[_i] = int(_countList[_i])
	return map


# 确保缓存目录存在 .
func EnsureDir() -> void:
	if not DirAccess.dir_exists_absolute(MODEL_DEFINE.DIR_PATH):
		DirAccess.make_dir_recursive_absolute(MODEL_DEFINE.DIR_PATH)


# 缓存文件路径 .
func Path() -> String:
	if not cacheKey.is_empty():
		return MODEL_DEFINE.DIR_PATH.path_join("world%s.bin" % cacheKey)
	return MODEL_DEFINE.DIR_PATH.path_join(MODEL_DEFINE.FILE_NAME)


# 临时文件路径 .
func TmpPath() -> String:
	return Path() + ".tmp"


# 取文件大小 .
func FileSize(path: String) -> int:
	# 缓存文件句柄 .
	var _file := FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return 0
	# 文件大小 .
	var _size := _file.get_length()
	_file.close()
	return _size
