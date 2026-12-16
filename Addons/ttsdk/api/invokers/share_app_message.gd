extends TTAsyncTask
class_name TTAsyncShareAppMessage
# 接口调用成功时发出的信号 , 携带成功结果对象 .
signal success(res: SuccessRes0)

# 接口调用失败时发出的信号 , 携带失败结果对象 .
signal fail(res: FailRes0)

# 接口调用完成时发出的信号 , 成功或失败都会触发 .
signal complete(res: CompleteRes0)

# 分享标题 , 写入接口参数对象 .
var title: String:
	set(value):
		_args_object_set(0, 'title', value)

# 分享描述 , 写入接口参数对象 .
var desc: String:
	set(value):
		_args_object_set(0, 'desc', value)

# 分享附加信息字典 , 首次读取时创建空字典并写入参数 .
var extra: Dictionary:
	get:
		if extra == null:
			extra = {}
			_args_object_set(0, 'extra', extra)
		return extra
	set(value):
		extra = value
		_args_object_set(0, 'extra', extra)

# 分享渠道 , 写入接口参数对象 .
var channel: String:
	set(value):
		_args_object_set(0, 'channel', value)

# 分享携带的查询参数 , 写入接口参数对象 .
var query: String:
	set(value):
		_args_object_set(0, 'query', value)

# 分享模板标识 , 写入接口参数对象 .
var template_id: String:
	set(value):
		_args_object_set(0, 'templateId', value)

# 获取成功结果对象 , 未成功时返回 null .
func get_result_success() -> SuccessRes0:
	return _get_result() if is_success else null

# 获取失败结果对象 , 成功时返回 null .
func get_result_fail() -> FailRes0:
	return null if is_success else _get_result()

# 注册回调后调用抖音 shareAppMessage 接口并等待完成 .
func invoke() -> void:
	_register_to_owner()
	_args_object_set(0, 'success', _create_signal_callback('success', 1, [1,SuccessRes0]))
	_args_object_set(0, 'fail', _create_signal_callback('fail', 1, [1,FailRes0]))
	_args_object_set(0, 'complete', _create_signal_callback('complete', 1, [1,CompleteRes0]))
	if !success.is_connected(_set_success): success.connect(_set_success, CONNECT_ONE_SHOT)
	if !fail.is_connected(_set_fail): fail.connect(_set_fail, CONNECT_ONE_SHOT)
	# 把参数对象转换为 JS 调用参数列表 .
	var args = TTUtils.godot2js_args([_args_get(0)])
	TTUtils.invoke_js_argv(_get_javascript_object(), 'shareAppMessage', args)
	if !is_done: await complete

# 分享应用消息成功回调的结果对象 .
class SuccessRes0 extends TTObject:
	# 分享结果数据数组 , 读取 data 字段 .
	var data: Array:
		get:
			# 读取抖音返回的 data 对象并转换为数组 .
			var jso = _get_by_key('data')
			if jso != null:
				data = TTUtils.array_from_js(jso)
			return data
	
	# 返回成功结果对象的调试文本 .
	func _to_string() -> String:
		return 'SuccessRes0{ ' \
		  + 'data=' + str(data) + ', ' \
		+ '}'
	
# 分享应用消息失败回调的结果对象 .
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
	
# 分享应用消息完成回调的结果对象 .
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
	
