extends TTNode
class_name InterstitialAd
# 广告出错时触发的事件 , 携带错误码与错误信息 .
signal on_error(data: OnErrorArg)

# 广告加载完成时触发的事件 .
signal on_load()

# 广告关闭时触发的事件 .
signal on_close()

# 调用抖音 destroy 接口销毁插屏广告实例 .
func destroy() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'destroy')

# 调用抖音 show 接口展示插屏广告 .
func show() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'show')

# 调用抖音 load 接口加载插屏广告 .
func load() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'load')

# 插屏广告出错事件的参数对象 .
class OnErrorArg extends TTObject:
	# 错误码 , 读取抖音返回的 errCode 字段 .
	var err_code: Variant:
		get:
			return _get_by_key_with_default('errCode', null)
	
	# 错误信息 , 读取抖音返回的 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 返回错误参数对象的调试文本 .
	func _to_string() -> String:
		return 'OnErrorArg{ ' \
		  + 'err_code=' + str(err_code) + ', ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		+ '}'
	
# 进入场景树时注册抖音插屏广告的事件监听 .
func _enter_tree() -> void:
	_register_event('onError', 'offError', 'on_error', 1, [1,OnErrorArg])
	_register_event('onLoad', 'offLoad', 'on_load', 0, [])
	_register_event('onClose', 'offClose', 'on_close', 0, [])
