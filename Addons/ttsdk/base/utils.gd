@abstract
extends Object
class_name TTUtils

# 缓存的 js 辅助对象
static var helper: JavaScriptObject:
	get:
		if helper == null:
			helper = JavaScriptBridge.get_interface('__godot_js_helper')
		return helper

# 判断当前是否运行在 tt 环境
static func is_run_in_tt() -> bool:
	return OS.has_feature("tt") && JavaScriptBridge.get_interface("tt") != null

# 测试用的假 JavaScript 对象 , 所有调用都空转 .
class FakeJavaScriptObject extends RefCounted:
	# 模拟对象的 set 方法, 直接忽略
	func set(...args):
		pass
	# 模拟对象的 get 方法, 返回空
	func get(...args):
		return null;
	# 模拟对象的 call 方法, 返回空
	func call(...args):
		return null
	
# 创建空的 js 对象作为非 tt 环境替身
static func create_fake_javascript_object() -> Variant:
	return JavaScriptBridge.create_object("")

# 按参数个数调用 js 对象方法
static func invoke_js_argv(jso: JavaScriptObject, method: String, args: Array) -> Variant:
	if jso == null:
		return null;
	# 取得目标方法引用
	var fn = jso.get(method)
	if fn == null:
		printerr("method not found: ", method);
		return;
	# 记录参数数量
	var arg_size = args.size();
	if arg_size == 1:
		return fn.call(jso, args[0])
	# 两个参数时转发两个参数
	elif arg_size == 2:
		return fn.call(jso, args[0], args[1])
	elif arg_size == 3:
		return fn.call(jso, args[0], args[1], args[2])
	elif arg_size == 4:
		return fn.call(jso, args[0], args[1], args[2], args[3])
	printerr("arg size out of range")
	return null

# 调用不带参数的 js 对象方法
static func invoke_js(jso: JavaScriptObject, method: String) -> Variant:
	if jso == null:
		return null
	# 取得目标方法引用
	var fn = jso.get(method)
	if fn == null:
		printerr("method not found: ", method);
		return;
	return fn.call(jso)

# 把 godot 参数数组转换为 js 参数
static func godot2js_args(args: Array)-> Array:
	# 逐个遍历参数
	for i in args.size():
		# 取出当前参数值
		var val = args[i]
		if val == null:
			continue;
		val = godot2js_val(args[i])
		if val == null:
			printerr("invalid arg type: " + str(typeof(args[i])))
			printerr(args[i])
		args[i] = val
	return args

# 把单个值转换为 js 可接收的值
static func godot2js_val(val: Variant) -> Variant:
	if val is JavaScriptObject:
		return val
	# 读取值的类型
	var t = typeof(val)
	if t == TYPE_BOOL || t == TYPE_STRING || t == TYPE_INT || t == TYPE_FLOAT:
		return val
	elif t == TYPE_ARRAY:
		return array_to_js(val)
	elif t == TYPE_DICTIONARY:
		return dictionary_to_js(val)
	else:
		return null

# 把 godot 数组转换为 js 数组
static func array_to_js(arr: Array) -> JavaScriptObject:
	# 创建 js 数组对象
	var obj := JavaScriptBridge.create_object("Array");
	# 逐个追加元素
	for i in arr.size():
		obj.push(godot2js_val(arr[i]))
	return obj
	
# 把 godot 字典转换为 js 对象
static func dictionary_to_js(dict: Dictionary) -> JavaScriptObject:
	# 创建 js 普通对象
	var obj := JavaScriptBridge.create_object("Object");
	# 逐个写入键值
	for key in dict.keys():
		obj[key] = godot2js_val(dict[key])
	return obj

# 把 js 数组读取为 godot 数组
static func array_from_js(jso: JavaScriptObject) -> Array:
	# 创建结果数组
	var arr := []
	# 按下标复制元素
	for i in jso.length:
		arr.push_back(jso[i])
	return arr

# 把 js 对象读取为 godot 字典
static func dictionary_from_js(jso: JavaScriptObject) -> Dictionary:
	# 从 js 辅助对象取得键列表字符串
	var str : String = helper.getKeysOfObject(jso)
	# 按逗号拆分键名
	var keys : = str.split(",", false)
	# 创建结果字典
	var dict = {}
	# 逐个写入键值
	for key in keys:
		dict[key] = jso[key]
	return dict;


# JS 回调参数解包类型枚举 .
enum JS_TO_GODOT_ARG_UNPACK_TYPE {
	DIRECT = 0,
	OBJECT = 1,
	ARRAY = 2,
	DICTIONARY = 3,
}

# 按解包规则把 js 回调参数转换为 godot 值
static func js2godot_args_unpack(args: Array, args_unpacks: Array) -> Array:
	# 当前写入位置
	var argI = 0
	# 遍历参数解包规则
	for i in args_unpacks.size():
		if i >= args.size():
			break
		# 取出当前待处理的参数
		var arg = args[argI]
		# 读取当前解包规则
		var m = args_unpacks[i]
		if m == JS_TO_GODOT_ARG_UNPACK_TYPE.OBJECT:
			arg = args_unpacks[i+1].new(arg)
			i += 1
		# 字典规则转为 godot 字典
		elif m == JS_TO_GODOT_ARG_UNPACK_TYPE.DICTIONARY:
			arg = dictionary_from_js(arg)
		elif m == JS_TO_GODOT_ARG_UNPACK_TYPE.ARRAY:
			arg = array_from_js(arg)
		args[argI] = arg
		argI += 1
	return args


# 把 js 回调参数解包后转发为 godot 信号
static func emit_signal_from_js_callback(owner: Object, signalName: String, args: Array, args_size: int, args_unpacks: Array) -> void:
	args_size = min(args_size, args.size()) 
	if args_size > 0:
		args = js2godot_args_unpack(args, args_unpacks);
		if args_size == 1:
			owner.emit_signal(signalName, args[0])
		# 两个参数时直接转发
		elif args_size == 2:
			owner.emit_signal(signalName, args[0], args[1])
		elif args_size == 3:
			owner.emit_signal(signalName, args[0], args[1], args[2])
		elif args_size == 4:
			owner.emit_signal(signalName, args[0], args[1], args[2], args[3])
		# 参数数量超出时不再转发
		elif args_size == 5:
			owner.emit_signal(signalName, args[0], args[1], args[2], args[3], args[4])
	else:
		owner.emit_signal(signalName)
