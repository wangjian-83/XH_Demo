extends TTNode
class_name GridGamePanel
# 游戏面板状态变化时触发的事件 , 携带状态变化参数 .
signal on_state_change(grid_game_panel_state_change_response: OnStateChangeArg)

# 调用抖音 show 接口展示游戏面板 .
func show() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'show')

# 调用抖音 destroy 接口销毁游戏面板 .
func destroy() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'destroy')

# 调用抖音 hide 接口隐藏游戏面板并返回异步任务 .
func hide() -> TTAsyncHide:
	# 创建隐藏操作的异步任务并等待执行完成 .
	var task = TTAsyncHide.new(self)
	await task.invoke()
	return task

# 隐藏游戏面板的异步任务 .
class TTAsyncHide extends TTAsyncTask:
	# 隐藏操作成功时发出的信号 , 携带成功结果对象 .
	signal success(res: SuccessRes0)
	
	# 隐藏操作失败时发出的信号 , 携带失败结果对象 .
	signal fail(res: FailRes0)
	
	# 隐藏操作完成时发出的信号 , 成功或失败都会触发 .
	signal complete(res: CompleteRes0)
	
	# 获取隐藏成功的结果对象 , 失败时返回 null .
	func get_result_success() -> SuccessRes0:
		return _get_result() if is_success else null
	
	# 获取隐藏失败的结果对象 , 成功时返回 null .
	func get_result_fail() -> FailRes0:
		return null if is_success else _get_result()
	
	# 注册回调后调用抖音 hide 接口并等待完成 .
	func invoke() -> void:
		_register_to_owner()
		_args_object_set(0, 'success', _create_signal_callback('success', 1, [1,SuccessRes0]))
		_args_object_set(0, 'fail', _create_signal_callback('fail', 1, [1,FailRes0]))
		_args_object_set(0, 'complete', _create_signal_callback('complete', 1, [1,CompleteRes0]))
		if !success.is_connected(_set_success): success.connect(_set_success, CONNECT_ONE_SHOT)
		if !fail.is_connected(_set_fail): fail.connect(_set_fail, CONNECT_ONE_SHOT)
		# 把参数对象转换为 JS 调用参数列表 .
		var args = TTUtils.godot2js_args([_args_get(0)])
		TTUtils.invoke_js_argv(_get_javascript_object(), 'hide', args)
		if !is_done: await complete
	
	# 隐藏游戏面板成功时的结果对象 .
	class SuccessRes0 extends TTObject:
		# 成功结果里的错误信息 , 读取 errMsg 字段 .
		var err_msg: String:
			get:
				return _get_by_key_with_default('errMsg', '')
		
		# 返回成功结果对象的调试文本 .
		func _to_string() -> String:
			return 'SuccessRes0{ ' \
			  + 'err_msg=' + str(err_msg) + ', ' \
			+ '}'
		
	# 隐藏游戏面板失败时的结果对象 .
	class FailRes0 extends TTObject:
		# 失败结果里的错误信息 , 读取 errMsg 字段 .
		var err_msg: String:
			get:
				return _get_by_key_with_default('errMsg', '')
		
		# 返回失败结果对象的调试文本 .
		func _to_string() -> String:
			return 'FailRes0{ ' \
			  + 'err_msg=' + str(err_msg) + ', ' \
			+ '}'
		
	# 隐藏游戏面板完成时的结果对象 .
	class CompleteRes0 extends TTObject:
		# 完成结果里的错误信息 , 读取 errMsg 字段 .
		var err_msg: String:
			get:
				return _get_by_key_with_default('errMsg', '')
		
		# 返回完成结果对象的调试文本 .
		func _to_string() -> String:
			return 'CompleteRes0{ ' \
			  + 'err_msg=' + str(err_msg) + ', ' \
			+ '}'
		
# 游戏面板状态变化事件的参数对象 .
class OnStateChangeArg extends TTObject:
	# 游戏面板状态 , 读取 state 字段 .
	var state: String:
		get:
			return _get_by_key_with_default('state', '')
	
	# 操作标识 , 读取 operateId 字段 .
	var operate_id: Variant:
		get:
			return _get_by_key_with_default('operateId', null)
	
	# 错误信息 , 读取 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 应用名称 , 读取 appName 字段 .
	var app_name: String:
		get:
			return _get_by_key_with_default('appName', '')
	
	# 返回状态变化参数对象的调试文本 .
	func _to_string() -> String:
		return 'OnStateChangeArg{ ' \
		  + 'state=' + str(state) + ', ' \
		  + 'operate_id=' + str(operate_id) + ', ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		  + 'app_name=' + str(app_name) + ', ' \
		+ '}'
	
# 进入场景树时注册抖音游戏面板状态变化事件监听 .
func _enter_tree() -> void:
	_register_event('onStateChange', 'offStateChange', 'on_state_change', 1, [1,OnStateChangeArg])
