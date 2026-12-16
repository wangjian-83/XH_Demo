@tool
extends RefCounted

## 数据编辑器的磁盘层 -- 按 schema 读取 / 保存 Assets/Config/data 下的 JSON.
## 写入必须由页面按钮触发; 每次写盘前把旧文件复制为 <文件名>.bak, 写完回读校验.
## baseDir 可换成 user 下的临时目录, 测试用, 不碰真实内容.

const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")

# 默认数据目录, 指向工程内的配置数据.
const DEFAULT_DIR := "res://Assets/Config/data"
# 写盘备份文件后缀.
const BACKUP_SUFFIX := ".bak"

# 当前使用的数据目录, 测试时可换成临时目录.
var baseDir := DEFAULT_DIR
# 已加载的表数据, 按表 id 存放.
var tables: Dictionary = {}
# 加载失败的表错误信息, 按表 id 存放.
var loadErrors: Dictionary = {}
# 最近一次成功备份的路径, 按表 id 存放.
var lastBackup: Dictionary = {}


# 初始化时允许指定自定义数据目录.
func _init(dir: String = DEFAULT_DIR) -> void:
	baseDir = dir


# 根据表定义计算数据文件完整路径.
func PathFor(table: Dictionary) -> String:
	# 表定义里的文件名部分.
	var _fileName := str(table.get("path", "")).get_file()
	return baseDir.path_join(_fileName)


# 计算指定表备份文件路径.
func BackupPath(table: Dictionary) -> String:
	return PathFor(table) + BACKUP_SUFFIX


# 按 schema 加载全部表并整理整数数据.
func LoadAll() -> Dictionary:
	tables.clear()
	loadErrors.clear()
	# 遍历 schema 定义的所有表.
	for _table in SCHEMA.AllTables():
		# 当前表的 id.
		var _tableId := str(_table.get("id", ""))
		# 当前表的加载结果.
		var _result := LoadTable(_table)
		if bool(_result.get("ok", false)):
			tables[_tableId] = _result.get("data")
		else:
			loadErrors[_tableId] = str(_result.get("error", "读取失败"))
	SCHEMA.NormalizeIntData(tables)
	return {"ok": loadErrors.is_empty(), "errors": loadErrors.duplicate()}


# 读取并解析单张表的数据文件.
func LoadTable(table: Dictionary) -> Dictionary:
	# 当前表的数据文件路径.
	var _path := PathFor(table)
	if not FileAccess.file_exists(_path):
		return {"ok": false, "error": "文件不存在：" + _path, "data": null}
	# 以只读方式打开的数据文件句柄.
	var _file := FileAccess.open(_path, FileAccess.READ)
	if _file == null:
		return {"ok": false, "error": "无法读取 %s（错误码 %d）" % [_path, FileAccess.get_open_error()], "data": null}
	# 文件里的原始 JSON 文本.
	var _text := _file.get_as_text()
	_file.close()
	# JSON 解析器实例.
	var _parsed := JSON.new()
	# JSON 解析返回的错误码.
	var _err := _parsed.parse(_text)
	if _err != OK:
		return {
			"ok": false,
			"error": "JSON 解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()],
			"data": null,
		}
	# 解析得到的根节点数据.
	var _value: Variant = _parsed.data
	# 表定义里的结构类型, 缺省为列表.
	var _kind := str(table.get("kind", SCHEMA.KIND_LIST))
	if _kind == SCHEMA.KIND_LIST:
		if not (_value is Array):
			return {"ok": false, "error": "根节点应为数组：%s" % _path, "data": null}
		# 转为数组的列表型数据.
		var _rows: Array = _value
		# 检查列表每一项是否都是对象.
		for _index in range(_rows.size()):
			if not (_rows[_index] is Dictionary):
				return {"ok": false, "error": "第 %d 项不是对象：%s" % [_index + 1, _path], "data": null}
		return {"ok": true, "error": "", "data": _rows}
	if not (_value is Dictionary):
		return {"ok": false, "error": "根节点应为对象：%s" % _path, "data": null}
	return {"ok": true, "error": "", "data": _value}


# 返回指定表的已加载数据.
func GetData(tableId: String) -> Variant:
	return tables.get(tableId, null)


# 判断指定表是否已加载.
func HasTable(tableId: String) -> bool:
	return tables.has(tableId)


# 返回指定表已有的全部行 id 或字典键.
func ExistingIds(tableId: String) -> Array:
	# 指定表的 schema 定义.
	var _table := SCHEMA.GetTable(tableId)
	# 指定表的已加载数据.
	var _data: Variant = tables.get(tableId, null)
	# 收集到的已有 id 列表.
	var _result: Array = []
	if _table.is_empty() or _data == null:
		return _result
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		# 字典型表直接以键作为 id.
		for _key in (_data as Dictionary).keys():
			_result.append(str(_key))
		return _result
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		# 单行型表从唯一行提取 id.
		var _rowId := SCHEMA.RowId(_table, _data)
		if not _rowId.is_empty():
			_result.append(_rowId)
		return _result
	# 列表型表逐行提取 id.
	for _row in (_data as Array):
		if _row is Dictionary:
			# 当前行提取到的 id.
			var _rowId := SCHEMA.RowId(_table, _row)
			if not _rowId.is_empty():
				_result.append(_rowId)
	return _result


## 表 id 对应 {行 id -- 显示名}, 引用下拉和校验共用.
func RefIndex() -> Dictionary:
	# 表 id 到行 id 与显示名映射的总索引.
	var _result: Dictionary = {}
	# 遍历 schema 定义的所有表.
	for _table in SCHEMA.AllTables():
		# 当前表的 id.
		var _tableId := str(_table.get("id", ""))
		# 当前表的行 id 到显示名映射.
		var _names: Dictionary = {}
		# 当前表的已加载数据.
		var _data: Variant = tables.get(_tableId, null)
		if _data == null:
			_result[_tableId] = _names
			continue
		if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
			# 字典型表用键同时作为 id 和显示名.
			for _key in (_data as Dictionary).keys():
				_names[str(_key)] = str(_key)
		elif str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
			# 单行型表的行 id.
			var _rowId := SCHEMA.RowId(_table, _data)
			if not _rowId.is_empty():
				_names[_rowId] = SCHEMA.RowName(_table, _data)
		else:
			# 列表型表逐行登记 id 和显示名.
			for _row in (_data as Array):
				if _row is Dictionary:
					# 当前行的行 id.
					var _rowId := SCHEMA.RowId(_table, _row)
					if not _rowId.is_empty():
						_names[_rowId] = SCHEMA.RowName(_table, _row)
		_result[_tableId] = _names
	return _result


# 把指定表写回盘, 带备份, 回读校验和失败恢复.
func SaveTable(tableId: String) -> Dictionary:
	# 指定表的 schema 定义.
	var _table := SCHEMA.GetTable(tableId)
	if _table.is_empty():
		return {"ok": false, "error": "未知表：" + tableId}
	if not tables.has(tableId):
		return {"ok": false, "error": "表未加载：" + tableId}
	# 指定表的数据文件路径.
	var _path := PathFor(_table)
	# 待保存的表数据.
	var _value: Variant = tables[tableId]
	# 格式化后的 JSON 文本, 末尾补换行.
	var _text := JSON.stringify(_value, "  ", false) + "\n"
	if _text.is_empty() or _text == "\n":
		return {"ok": false, "error": "JSON 序列化失败：" + tableId}

	# 写盘前的备份结果.
	var _backupResult := WriteBackup(_table, _path)
	if not bool(_backupResult.get("ok", false)):
		return _backupResult

	# 目标文件的写入句柄.
	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写入 %s（错误码 %d）" % [_path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	# 写入目标文件时记录的错误码.
	var _writeError := _file.get_error()
	_file.close()
	if _writeError != OK:
		return {"ok": false, "error": "写入 %s 失败（错误码 %d）" % [_path, _writeError]}

	# 写盘后的回读校验结果.
	var _verify := VerifyFile(_table, _path, _value)
	if not bool(_verify.get("ok", false)):
		# 校验失败时从备份恢复的结果.
		var _restore := RestoreBackup(_table, _path)
		# 附加在错误信息后的恢复状态说明.
		var _suffix := ""
		if bool(_restore.get("ok", false)):
			_suffix = "；已从 .bak 恢复旧文件"
		else:
			_suffix = "；恢复失败：" + str(_restore.get("error", ""))
		return {"ok": false, "error": str(_verify.get("error", "回读失败")) + _suffix}

	return {
		"ok": true,
		"error": "",
		"path": _path,
		"backup": str(_backupResult.get("backup", "")),
		"bytes": _text.to_utf8_buffer().size(),
	}


# 把现有数据文件复制为备份文件.
func WriteBackup(table: Dictionary, path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true, "backup": ""}
	# 现有数据文件的旧内容.
	var _oldText := FileAccess.get_file_as_string(path)
	if _oldText.is_empty():
		return {"ok": false, "error": "旧文件为空，已拒绝覆盖：" + path}
	# 备份文件的完整路径.
	var _bak := BackupPath(table)
	# 备份文件的写入句柄.
	var _file := FileAccess.open(_bak, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写备份 %s（错误码 %d）" % [_bak, FileAccess.get_open_error()]}
	_file.store_string(_oldText)
	_file.flush()
	# 写备份时记录的错误码.
	var _err := _file.get_error()
	_file.close()
	if _err != OK:
		return {"ok": false, "error": "写备份失败 %s（错误码 %d）" % [_bak, _err]}
	lastBackup[table.get("id", "")] = _bak
	return {"ok": true, "backup": _bak}


# 回读写盘后的文件, 校验根节点类型和内容一致性.
func VerifyFile(table: Dictionary, path: String, expected: Variant) -> Dictionary:
	# 回读到的文件文本.
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return {"ok": false, "error": "写入后回读为空：" + path}
	# 回读校验用的 JSON 解析器.
	var _parsed := JSON.new()
	if _parsed.parse(_text) != OK:
		return {
			"ok": false,
			"error": "写入后回读解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()],
		}
	# 回读解析出的实际数据.
	var _actual: Variant = _parsed.data
	# 表定义里的预期根节点类型.
	var _expectedKind := str(table.get("kind", ""))
	if _expectedKind == SCHEMA.KIND_LIST and not (_actual is Array):
		return {"ok": false, "error": "写入后回读根节点不是数组：" + path}
	if _expectedKind != SCHEMA.KIND_LIST and not (_actual is Dictionary):
		return {"ok": false, "error": "写入后回读根节点不是对象：" + path}
	# 内存预期数据序列化后的文本.
	var _expectedText := JSON.stringify(expected, "", false)
	# 预期文本再解析回来的数据.
	var _expectedRoundtrip: Variant = JSON.parse_string(_expectedText)
	# 预期数据规范化后的比较文本.
	var _canonicalExpected := JSON.stringify(_expectedRoundtrip, "", false)
	# 实际回读数据规范化后的比较文本.
	var _actualText := JSON.stringify(_actual, "", false)
	if _canonicalExpected != _actualText:
		return {"ok": false, "error": "写入后回读内容与内存不一致：" + path}
	return {"ok": true, "error": ""}


# 校验失败时用备份文件覆盖回原数据文件.
func RestoreBackup(table: Dictionary, path: String) -> Dictionary:
	# 备份文件的完整路径.
	var _bak := BackupPath(table)
	if not FileAccess.file_exists(_bak):
		return {"ok": false, "error": "没有 .bak 可恢复：" + _bak}
	# 备份文件里的旧内容.
	var _text := FileAccess.get_file_as_string(_bak)
	if _text.is_empty():
		return {"ok": false, "error": ".bak 为空：" + _bak}
	# 恢复写入时目标文件的写入句柄.
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "恢复时无法写入 %s（错误码 %d）" % [path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	# 恢复写入时记录的错误码.
	var _err := _file.get_error()
	_file.close()
	if _err != OK:
		return {"ok": false, "error": "恢复写入失败（错误码 %d）" % _err}
	return {"ok": true, "error": ""}
