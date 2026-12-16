@abstract
extends Node
class_name TTNode

# 当前节点对应的 js 对象
var _javascript_object: JavaScriptObject

# 保存进行中的异步任务引用, 避免被回收
var _asyncTasks : Array[TTAsyncTask] = [] # keep reference
# 当前节点注册的事件列表
var _events : Array[TTEvent] = []

# 初始化节点并保存 js 对象
func _init(jso: JavaScriptObject) -> void:
	_javascript_object = jso;

# 进入场景树时的钩子
func _enter_tree() -> void:
	pass
	
# 离开场景树时释放事件并清空任务
func _exit_tree() -> void:
	# 逐个清理事件对象
	for evt in _events:
		evt.clear();
		evt.free();
	_events.clear();
	_asyncTasks.clear();
	
# 每帧检查并移除已完成的异步任务
func _process(delta: float) -> void:
	# 从后向前遍历任务列表
	for i in range(_asyncTasks.size()-1, 0, -1):
		if _asyncTasks[i].is_done:
			_asyncTasks.remove_at(i)

# 取得节点对应的 js 对象
func _get_javascript_object() -> JavaScriptObject:
	return _javascript_object

# 记录新创建的异步任务
func _register_async_task(task: TTAsyncTask) -> void:
	_asyncTasks.push_back(task)

# 注册 js 事件并转发为本节点信号
func _register_event(js_on_method: String, js_off_method: String, to_signal_name: String, signal_args_size: int, signal_args_unpacks: Array) -> void:
	# 创建事件对象
	var event = TTEvent.new(_get_javascript_object(), js_on_method, js_off_method)
	_events.push_back(event)
	# 构造转发信号的回调
	var handler = func (args):
		TTUtils.emit_signal_from_js_callback(self, to_signal_name, args, signal_args_size, signal_args_unpacks)
	event.on(handler)
