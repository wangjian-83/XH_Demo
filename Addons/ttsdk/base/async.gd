@abstract
extends RefCounted
class_name TTAsyncTask
# 按参数序号保存的调用参数表
var _args = {}

# 异步任务是否已经结束
var _done = false;
# 任务所属的 tt 节点
var _owner : TTNode;
# 回调返回的结果数组
var _result: Array[Variant];
# 任务是否执行成功
var _success: bool;

# 只读属性, 表示任务是否完成
var is_done: bool:
	get:
		return _done
# 只读属性, 表示任务是否成功
var is_success: bool:
	get:
		return _success

# 初始化任务并绑定所属节点
func _init(owner: TTNode) -> void:
	_owner = owner
	
# 标记任务成功并保存返回结果
func _set_success(...res: Array) -> void:
	_result = res
	_done = true
	_success = true
	
	
# 标记任务失败并保存返回结果
func _set_fail(...res: Array) -> void:
	_result = res
	_done = true
	_success = false
	
# 按序号读取回调结果, 越界时返回 null
func _get_result(i: int = 0) -> Variant:
	return _result[i] if _result.size() > i else null
	
# 取得所属节点对应的 js 对象
func _get_javascript_object() -> JavaScriptObject:
	return _owner._get_javascript_object()

# 把任务注册到所属节点, 防止被提前释放
func _register_to_owner() -> void:
	_owner._register_async_task(self)

# 按序号向参数表写入对象字段
func _args_object_set(i: int, key: String, val: Variant) -> void:
	if !_args.has(i):
		_args.set(i, {})
	# 取出指定序号的参数字典
	var o = _args.get(i)
	o.set(key, val)
	
# 按序号保存单个参数
func _args_set(i: int, val: Variant) -> void:
	_args.set(i, val)
	
# 按序号读取单个参数
func _args_get(i: int) -> Variant:
	return _args.get(i)
	
# 把传入的可变参数整理到参数表
func _args_assign(args: Array[Variant]) -> void:
	# 逐个遍历传入的参数
	for i in args.size():
		# 取出当前位置的参数值
		var val = args[i]
		if typeof(val) == TYPE_DICTIONARY:
			# 字典参数按字段拆开保存
			for key in val.keys():
				_args_object_set(i, key, val.get(key))
		else:
			_args_set(i, args[i])

# 创建供 js 回调使用的桥接回调对象
func _create_signal_callback(signalName: String, args_size: int, args_unpacks: Array) -> JavaScriptObject:
	# 包装成可被 JavaScriptBridge 调用的函数
	var wrapped = func(args):
		TTUtils.emit_signal_from_js_callback(self, signalName, args, args_size, args_unpacks)
	return JavaScriptBridge.create_callback(wrapped)

# 重置任务状态, 供任务对象复用时调用
func _reset():
	_done = false;
	_success = false;
	_result = [];
	
