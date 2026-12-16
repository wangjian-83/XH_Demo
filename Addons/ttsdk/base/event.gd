extends Object
class_name  TTEvent

# 目标 js 对象
var _jso: JavaScriptObject;
# js 侧注册监听的方法名
var _listen_fn: String;
# js 侧取消监听的方法名
var _unlisten_fn: String;
# 当前是否已经注册监听
var _is_listening: bool = false;

# 保存给 js 侧的回调对象
var _callback: JavaScriptObject;

# 已绑定的回调, 单个 Callable 或数组
var _callables;

# 初始化事件对象并记录 js 监听方法
func _init(jso: JavaScriptObject, listen_fn: String, unlisten_fn: String):
	_jso = jso;
	_listen_fn = listen_fn;
	_unlisten_fn = unlisten_fn;


# 注册事件回调, 支持重复添加多个
func on(callable: Callable):
	if callable == null:
		return
	# 首次绑定回调时直接保存
	if _callables == null:
		_callables = callable
	elif typeof(_callables) == TYPE_ARRAY:
		_callables.push_back(callable)
	else:
		_callables = [callable]
	_check_listen_state();
	
# 移除事件回调并刷新监听状态
func off(callable: Callable):
	if callable == null || _callables == null:
		return
	if _callables == callable:
		_callables = null
	elif typeof(_callables) == TYPE_ARRAY:
		# 在回调数组中查找并移除目标
		for i in _callables.size():
			if _callables[i] == callable:
				_callables.remove_at(i);
				break
		if _callables.size() == 0:
			_callables = null
	_check_listen_state();

# 清空全部回调并取消 js 监听
func clear():
	if _is_listening:
		_call_unlisten()
	_callables = null

# 根据回调数量决定注册或取消监听
func _check_listen_state():
	if _is_listening:
		if _callables == null:
			_call_unlisten()
	else:
		if _callables != null:
			_call_listen()
	

# 调用 js 取消监听
func _call_unlisten():
	if !_is_listening:
		return
	_is_listening = false;
	TTUtils.invoke_js_argv(_jso, _unlisten_fn, [_callback])
	
# 调用 js 注册监听
func _call_listen():
	if _is_listening:
		return
	_is_listening = true;
	if _callback == null:
		_callback = JavaScriptBridge.create_callback(_handle);
	
	TTUtils.invoke_js_argv(_jso, _listen_fn, [_callback])
	
# 收到 js 事件后分发给本地回调
func _handle(args):
	if !_is_listening:
		return
	if _callables != null:
		if typeof(_callables) == TYPE_CALLABLE:
			_callables.call(args)
		else:
			# 遍历回调数组逐个调用
			for c in Array(_callables):
				c.call(args)
