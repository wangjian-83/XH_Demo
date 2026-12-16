extends TTNode
class_name RewardedVideoAd
# 激励视频广告关闭时触发的事件 , 携带关闭参数 .
signal on_close(input: OnCloseArg)

# 激励视频广告出错时触发的事件 , 携带错误参数 .
signal on_error(input: OnErrorArg)

# 激励视频广告加载完成时触发的事件 .
signal on_load()

# 调用抖音 load 接口加载激励视频广告 .
func load() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'load')

# 调用抖音 show 接口展示激励视频广告 .
func show() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'show')

# 调用抖音 destroy 接口销毁激励视频广告 .
func destroy() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'destroy')

# 激励视频关闭事件的参数对象 .
class OnCloseArg extends TTObject:
	# 广告是否播放结束 , 读取 isEnded 字段 .
	var is_ended: bool:
		get:
			return _get_by_key_with_default('isEnded', false)
	
	# 广告观看次数 , 读取 count 字段 .
	var count: Variant:
		get:
			return _get_by_key_with_default('count', null)
	
	# 返回关闭参数对象的调试文本 .
	func _to_string() -> String:
		return 'OnCloseArg{ ' \
		  + 'is_ended=' + str(is_ended) + ', ' \
		  + 'count=' + str(count) + ', ' \
		+ '}'
	
# 激励视频出错事件的参数对象 .
class OnErrorArg extends TTObject:
	# 出错时广告是否已结束 , 读取 isEnded 字段 .
	var is_ended: bool:
		get:
			return _get_by_key_with_default('isEnded', false)
	
	# 观看次数 , 读取 count 字段 .
	var count: Variant:
		get:
			return _get_by_key_with_default('count', null)
	
	# 返回错误参数对象的调试文本 .
	func _to_string() -> String:
		return 'OnErrorArg{ ' \
		  + 'is_ended=' + str(is_ended) + ', ' \
		  + 'count=' + str(count) + ', ' \
		+ '}'
	
# 进入场景树时注册抖音激励视频广告的事件监听 .
func _enter_tree() -> void:
	_register_event('onClose', 'offClose', 'on_close', 1, [1,OnCloseArg])
	_register_event('onError', 'offError', 'on_error', 1, [1,OnErrorArg])
	_register_event('onLoad', 'offLoad', 'on_load', 0, [])


