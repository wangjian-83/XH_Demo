extends TTAsyncTask
class_name TTAsyncReportScene
# 接口调用成功时发出的信号 , 携带成功结果对象 .
signal success(res: SuccessRes0)

# 接口调用失败时发出的信号 , 携带失败结果对象 .
signal fail(res: FailRes0)

# 接口调用完成时发出的信号 , 成功或失败都会触发 .
signal complete(res: CompleteRes0)

# 上报耗时 , 写入接口参数对象 .
var cost_time: Variant:
	set(value):
		_args_object_set(0, 'costTime', value)

# 上报场景标识 , 写入接口参数对象 .
var scene_id: Variant:
	set(value):
		_args_object_set(0, 'sceneId', value)

# 自定义维度字典 , 首次读取时创建空字典并写入参数 .
var dimension: Dictionary:
	get:
		if dimension == null:
			dimension = {}
			_args_object_set(0, 'dimension', dimension)
		return dimension
	set(value):
		dimension = value
		_args_object_set(0, 'dimension', dimension)

# 自定义指标字典 , 首次读取时创建空字典并写入参数 .
var metric: Dictionary:
	get:
		if metric == null:
			metric = {}
			_args_object_set(0, 'metric', metric)
		return metric
	set(value):
		metric = value
		_args_object_set(0, 'metric', metric)

# 获取成功结果对象 , 未成功时返回 null .
func get_result_success() -> SuccessRes0:
	return _get_result() if is_success else null

# 获取失败结果对象 , 成功时返回 null .
func get_result_fail() -> FailRes0:
	return null if is_success else _get_result()

# 注册回调后调用抖音 reportScene 接口并等待完成 .
func invoke() -> void:
	_register_to_owner()
	_args_object_set(0, 'success', _create_signal_callback('success', 1, [1,SuccessRes0]))
	_args_object_set(0, 'fail', _create_signal_callback('fail', 1, [1,FailRes0]))
	_args_object_set(0, 'complete', _create_signal_callback('complete', 1, [1,CompleteRes0]))
	if !success.is_connected(_set_success): success.connect(_set_success, CONNECT_ONE_SHOT)
	if !fail.is_connected(_set_fail): fail.connect(_set_fail, CONNECT_ONE_SHOT)
	# 把参数对象转换为 JS 调用参数列表 .
	var args = TTUtils.godot2js_args([_args_get(0)])
	TTUtils.invoke_js_argv(_get_javascript_object(), 'reportScene', args)
	if !is_done: await complete

# 上报场景成功回调的结果对象 .
class SuccessRes0 extends TTObject:
	# 成功结果里的错误信息 , 读取 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 上报结果数据对象 , 按需从抖音返回的 data 字段解析 .
	var data: Data:
		get:
			if data == null:
				# 读取抖音返回的 data 对象 .
				var jso = _get_by_key('data')
				if jso != null:
					data = Data.new(jso)
			return data
	
	# 场景上报结果的数据对象 .
	class Data extends TTObject:
		# 上报结果里的耗时 , 读取 costTime 字段 .
		var cost_time: Variant:
			get:
				return _get_by_key_with_default('costTime', null)
		
		# 上报结果里的场景标识 , 读取 sceneId 字段 .
		var scene_id: Variant:
			get:
				return _get_by_key_with_default('sceneId', null)
		
		# 上报结果里的维度字典 , 读取 dimension 字段 .
		var dimension: Dictionary:
			get:
				# 读取抖音返回的 dimension 对象并转换为字典 .
				var jso = _get_by_key('dimension')
				if jso != null:
					dimension = TTUtils.dictionary_from_js(jso)
				return dimension
		
		# 上报结果里的指标字典 , 读取 metric 字段 .
		var metric: Dictionary:
			get:
				# 读取抖音返回的 metric 对象并转换为字典 .
				var jso = _get_by_key('metric')
				if jso != null:
					metric = TTUtils.dictionary_from_js(jso)
				return metric
		
		# 返回上报数据对象的调试文本 .
		func _to_string() -> String:
			return 'Data{ ' \
			  + 'cost_time=' + str(cost_time) + ', ' \
			  + 'scene_id=' + str(scene_id) + ', ' \
			  + 'dimension=' + str(dimension) + ', ' \
			  + 'metric=' + str(metric) + ', ' \
			+ '}'
		
	# 返回成功结果对象的调试文本 .
	func _to_string() -> String:
		return 'SuccessRes0{ ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		  + 'data=' + str(data) + ', ' \
		+ '}'
	
# 上报场景失败回调的结果对象 .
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
	
# 上报场景完成回调的结果对象 .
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
	
