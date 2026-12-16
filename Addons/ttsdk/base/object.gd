@abstract
extends RefCounted
class_name TTObject
# 包装的 js 对象
var _javaScriptObject: JavaScriptObject;


# 初始化包装对象
func _init(object: JavaScriptObject):
	_javaScriptObject = object

# 取得内部的 js 对象
func _get_javascript_object() ->JavaScriptObject:
	return _javaScriptObject

# 读取指定字段的值
func _get_by_key(key: String) -> Variant:
	return _javaScriptObject[key]

# 读取字段, 为空时返回默认值
func _get_by_key_with_default(key: String, default: Variant) -> Variant:
	# 先取原始字段值
	var ret = _javaScriptObject[key]
	if ret != null:
		return ret
	return default
