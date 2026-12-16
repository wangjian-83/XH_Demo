extends TTAsyncTask
class_name TTAsyncNavigateToVideoView
# 接口调用成功时发出的信号 , 携带成功结果对象 .
signal success(res: SuccessRes0)

# 接口调用失败时发出的信号 , 携带失败结果对象 .
signal fail(res: FailRes0)

# 接口调用完成时发出的信号 , 成功或失败都会触发 .
signal complete(res: CompleteRes0)

# 要跳转的视频标识 , 写入接口参数对象 .
var video_id: String:
	set(value):
		_args_object_set(0, 'videoId', value)

# 获取成功结果对象 , 未成功时返回 null .
func get_result_success() -> SuccessRes0:
	return _get_result() if is_success else null

# 获取失败结果对象 , 成功时返回 null .
func get_result_fail() -> FailRes0:
	return null if is_success else _get_result()

# 注册回调后调用抖音 navigateToVideoView 接口并等待完成 .
func invoke() -> void:
	_register_to_owner()
	_args_object_set(0, 'success', _create_signal_callback('success', 1, [1,SuccessRes0]))
	_args_object_set(0, 'fail', _create_signal_callback('fail', 1, [1,FailRes0]))
	_args_object_set(0, 'complete', _create_signal_callback('complete', 1, [1,CompleteRes0]))
	if !success.is_connected(_set_success): success.connect(_set_success, CONNECT_ONE_SHOT)
	if !fail.is_connected(_set_fail): fail.connect(_set_fail, CONNECT_ONE_SHOT)
	# 把参数对象转换为 JS 调用参数列表 .
	var args = TTUtils.godot2js_args([_args_get(0)])
	TTUtils.invoke_js_argv(_get_javascript_object(), 'navigateToVideoView', args)
	if !is_done: await complete

# 跳转视频页成功回调的结果对象 .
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
	
# 跳转视频页失败回调的结果对象 .
class FailRes0 extends TTObject:
	# 失败结果里的错误码 , 读取 errCode 字段 .
	var err_code: Variant:
		get:
			return _get_by_key_with_default('errCode', null)
	
	# 失败结果里的错误信息 , 读取 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 返回失败结果对象的调试文本 .
	func _to_string() -> String:
		return 'FailRes0{ ' \
		  + 'err_code=' + str(err_code) + ', ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		+ '}'
	
# 跳转视频页完成回调的结果对象 .
class CompleteRes0 extends TTObject:
	# 完成结果里的错误码 , 读取 errCode 字段 .
	var err_code: Variant:
		get:
			return _get_by_key_with_default('errCode', null)
	
	# 完成结果里的错误信息 , 读取 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 返回完成结果对象的调试文本 .
	func _to_string() -> String:
		return 'CompleteRes0{ ' \
		  + 'err_code=' + str(err_code) + ', ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		+ '}'
	

