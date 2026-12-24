@tool
extends RefCounted

## 属性字段的类型定义. 只给编辑器用, 不写 Assets/Config/data, 也不参与运行时.
##
## 结构示例
##   {
##     "items" == {
##       "stats" == {
##         "atk"  == {"type" == "int"},
##         "crit" == {"type" == "float"},
##         "tag"  == {"type" == "enum", "options" == ["flame", "ice"]}
##       }
##     }
##   }
##
## 类型只约束 "值怎么编辑 / 怎么校验", 值本身仍按原 JSON 结构存放.
## enum 的 options 为空时允许先保存, 但校验会给 warning.

const DEFAULT_PATH := "res://Addons/DataEditor/fieldTypes.json"
# 允许保存的字段类型集合.
const TYPES := ["string", "int", "float", "enum"]
# 字段类型的中文显示名, 存盘与校验仍用英文类型名
const TYPE_LABELS := {"string": "文本", "int": "整数", "float": "小数", "enum": "枚举"}

# 字段类型文件路径, 默认指向编辑器目录.
var path := DEFAULT_PATH
# 内存里的字段类型配置数据.
var data: Dictionary = {}
# 是否有未保存的修改.
var dirty := false
# 最近一次加载失败的说明.
var loadError := ""


# 初始化时允许指定自定义类型文件路径.
func _init(typePath: String = DEFAULT_PATH) -> void:
	path = typePath


# 读取并解析类型文件, 返回结果字典.
func LoadTypes() -> Dictionary:
	data = {}
	dirty = false
	loadError = ""
	if not FileAccess.file_exists(path):
		return {"ok": true, "error": ""}
	# 读取到的类型文件文本内容.
	var _text := FileAccess.get_file_as_string(path)
	if _text.strip_edges().is_empty():
		return {"ok": true, "error": ""}
	# 用于解析类型 JSON 的解析器.
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		loadError = "字段类型文件解析失败（第 %d 行）：%s" % [_parser.get_error_line(), _parser.get_error_message()]
		return {"ok": false, "error": loadError}
	if not (_parser.data is Dictionary):
		loadError = "字段类型文件根节点不是对象：" + path
		return {"ok": false, "error": loadError}
	data = _parser.data
	return {"ok": true, "error": ""}


# 取出指定表, 字段和键对应的类型定义.
func Entry(tableId: String, fieldKey: String, mapKey: String) -> Dictionary:
	# 指定表的类型定义字典.
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return {}
	# 指定字段下的键映射字典.
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return {}
	# 指定键的类型描述字典.
	var _spec: Variant = (_field as Dictionary).get(mapKey, null)
	return _spec if _spec is Dictionary else {}


# 返回指定键的类型名, 没有定义时为空文本.
func TypeFor(tableId: String, fieldKey: String, mapKey: String) -> String:
	return str(Entry(tableId, fieldKey, mapKey).get("type", ""))


# 返回指定键的枚举选项文本列表.
func OptionsFor(tableId: String, fieldKey: String, mapKey: String) -> Array:
	# 键对应的类型描述字典.
	var _spec := Entry(tableId, fieldKey, mapKey)
	# 类型描述里的原始 options 值.
	var _options: Variant = _spec.get("options", [])
	if not (_options is Array):
		return []
	# 整理后的枚举选项列表.
	var _result: Array = []
	# 把每个选项转成文本后收集.
	for _option in (_options as Array):
		_result.append(str(_option))
	return _result


# 判断是否存在非空的指定表类型配置.
func HasTable(tableId: String) -> bool:
	if not data.has(tableId):
		return false
	# 取出指定表的类型配置值.
	var _table: Variant = data[tableId]
	return _table is Dictionary and not (_table as Dictionary).is_empty()


# 写入指定表, 字段和键的类型定义, 并标记有改动.
func SetEntry(tableId: String, fieldKey: String, mapKey: String, typeName: String, options: Array = []) -> void:
	if not TYPES.has(typeName):
		return
	if not data.has(tableId) or not (data[tableId] is Dictionary):
		data[tableId] = {}
	# 确保并取得指定表的类型字典.
	var _table: Dictionary = data[tableId]
	if not _table.has(fieldKey) or not (_table[fieldKey] is Dictionary):
		_table[fieldKey] = {}
	# 确保并取得指定字段的键映射字典.
	var _field: Dictionary = _table[fieldKey]
	# 新建或复制要写入的类型描述.
	var _spec: Dictionary = {}
	if _field.get(mapKey, null) is Dictionary:
		_spec = (_field[mapKey] as Dictionary).duplicate(true)
	_spec["type"] = typeName
	if typeName == "enum" or not options.is_empty():
		_spec["options"] = options.duplicate()
	_field[mapKey] = _spec
	dirty = true


# 重命名某个字段下的键并保留原有顺序.
func RenameKey(tableId: String, fieldKey: String, oldKey: String, newKey: String) -> void:
	if oldKey == newKey:
		return
	# 指定表的类型配置值.
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return
	# 指定字段下的键映射值.
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return
	# 转为字典后的字段键映射.
	var _fieldDict: Dictionary = _field
	if not _fieldDict.has(oldKey):
		return
	# 重命名时重建的有序字典.
	var _rebuilt: Dictionary = {}
	# 逐个复制键, 命中旧键名时换成新键名.
	for _key in _fieldDict.keys():
		if str(_key) == oldKey:
			_rebuilt[newKey] = _fieldDict[_key]
		else:
			_rebuilt[_key] = _fieldDict[_key]
	_fieldDict.clear()
	# 把重建结果写回原字段字典.
	for _key in _rebuilt.keys():
		_fieldDict[_key] = _rebuilt[_key]
	dirty = true


# 删除某个字段下指定键的类型定义.
func RemoveKey(tableId: String, fieldKey: String, mapKey: String) -> void:
	# 指定表的类型配置值.
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return
	# 指定字段下的键映射值.
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return
	# 转为字典后的字段键映射.
	var _fieldDict: Dictionary = _field
	if not _fieldDict.has(mapKey):
		return
	_fieldDict.erase(mapKey)
	dirty = true


# 返回当前类型数据的深拷贝快照.
func Snapshot() -> Dictionary:
	return data.duplicate(true)


# 序列化并写盘保存类型文件, 带备份和回读校验.
func SaveTypes() -> Dictionary:
	# 格式化后的类型 JSON 文本, 末尾补换行.
	var _text := JSON.stringify(data, "  ", false) + "\n"
	if _text.is_empty():
		return {"ok": false, "error": "字段类型序列化失败"}
	if FileAccess.file_exists(path):
		# 写盘前读到的旧类型文件文本.
		var _oldText := FileAccess.get_file_as_string(path)
		if not _oldText.is_empty():
			# 旧类型文件的备份写入句柄.
			var _bak := FileAccess.open(path + ".bak", FileAccess.WRITE)
			if _bak == null:
				return {"ok": false, "error": "无法写类型备份（错误码 %d）" % FileAccess.get_open_error()}
			_bak.store_string(_oldText)
			_bak.flush()
			# 写备份时记录的错误码.
			var _bakError := _bak.get_error()
			_bak.close()
			if _bakError != OK:
				return {"ok": false, "error": "写类型备份失败（错误码 %d）" % _bakError}
	# 目标类型文件的写入句柄.
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写入 %s（错误码 %d）" % [path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	# 写入目标文件时记录的错误码.
	var _writeError := _file.get_error()
	_file.close()
	if _writeError != OK:
		return {"ok": false, "error": "写入 %s 失败（错误码 %d）" % [path, _writeError]}
	# 回读校验用的 JSON 解析器.
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "error": "写入后回读解析失败：" + path}
	if JSON.stringify(_parser.data, "", false) != JSON.stringify(data, "", false):
		return {"ok": false, "error": "写入后回读内容与内存不一致：" + path}
	dirty = false
	return {"ok": true, "error": "", "path": path}


# 返回字段类型的中文显示名, 未知类型原样返回
static func TypeLabel(typeName: String) -> String:
	return str(TYPE_LABELS.get(typeName, typeName))
