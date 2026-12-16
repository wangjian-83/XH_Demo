extends TTNode
class_name BannerAd
# 广告加载或展示出错时触发的事件 , 携带错误码与错误信息 .
signal on_error(data: OnErrorArg)

# 广告尺寸变化时触发的事件 , 携带宽高信息 .
signal on_resize(data: OnResizeArg)

# 广告加载完成时触发的事件 .
signal on_load()

# 调用抖音 destroy 接口销毁横幅广告实例 .
func destroy() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'destroy')

# 调用抖音 show 接口展示横幅广告 .
func show() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'show')

# 调用抖音 hide 接口隐藏横幅广告 .
func hide() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'hide')

# 横幅广告出错事件的参数对象 .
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
	
# 横幅广告尺寸变化事件的参数对象 .
class OnResizeArg extends TTObject:
	# 广告宽度 , 读取 width 字段 .
	var width: Variant:
		get:
			return _get_by_key_with_default('width', null)
	
	# 广告高度 , 读取 height 字段 .
	var height: Variant:
		get:
			return _get_by_key_with_default('height', null)
	
	# 返回尺寸参数对象的调试文本 .
	func _to_string() -> String:
		return 'OnResizeArg{ ' \
		  + 'width=' + str(width) + ', ' \
		  + 'height=' + str(height) + ', ' \
		+ '}'
	
# 进入场景树时注册抖音横幅广告的事件监听 .
func _enter_tree() -> void:
	_register_event('onError', 'offError', 'on_error', 1, [1,OnErrorArg])
	_register_event('onResize', 'offResize', 'on_resize', 1, [1,OnResizeArg])
	_register_event('onLoad', 'offLoad', 'on_load', 0, [])
