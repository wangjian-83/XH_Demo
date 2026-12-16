extends TTAsyncTask
class_name TTAsyncGetUserInfo
# 接口调用成功时发出的信号 , 携带成功结果对象 .
signal success(res: SuccessRes0)

# 接口调用失败时发出的信号 , 携带失败结果对象 .
signal fail(res: FailRes0)

# 接口调用完成时发出的信号 , 成功或失败都会触发 .
signal complete(res: CompleteRes0)

# 是否携带登录凭证 , 写入接口参数对象 .
var with_credentials: bool:
	set(value):
		_args_object_set(0, 'withCredentials', value)

# 是否返回实名认证信息 , 写入接口参数对象 .
var with_real_name_authentication_info: bool:
	set(value):
		_args_object_set(0, 'withRealNameAuthenticationInfo', value)

# 获取成功结果对象 , 未成功时返回 null .
func get_result_success() -> SuccessRes0:
	return _get_result() if is_success else null

# 获取失败结果对象 , 成功时返回 null .
func get_result_fail() -> FailRes0:
	return null if is_success else _get_result()

# 注册回调后调用抖音 getUserInfo 接口并等待完成 .
func invoke() -> void:
	_register_to_owner()
	_args_object_set(0, 'success', _create_signal_callback('success', 1, [1,SuccessRes0]))
	_args_object_set(0, 'fail', _create_signal_callback('fail', 1, [1,FailRes0]))
	_args_object_set(0, 'complete', _create_signal_callback('complete', 1, [1,CompleteRes0]))
	if !success.is_connected(_set_success): success.connect(_set_success, CONNECT_ONE_SHOT)
	if !fail.is_connected(_set_fail): fail.connect(_set_fail, CONNECT_ONE_SHOT)
	# 把参数对象转换为 JS 调用参数列表 .
	var args = TTUtils.godot2js_args([_args_get(0)])
	TTUtils.invoke_js_argv(_get_javascript_object(), 'getUserInfo', args)
	if !is_done: await complete

# 读用户信息成功回调的结果对象 .
class SuccessRes0 extends TTObject:
	# 用户信息对象 , 按需从抖音返回的 userInfo 字段解析 .
	var user_info: UserInfo:
		get:
			if user_info == null:
				# 读取抖音返回的 userInfo 对象 .
				var jso = _get_by_key('userInfo')
				if jso != null:
					user_info = UserInfo.new(jso)
			return user_info
	
	# 用户信息原始数据 , 用于服务端校验签名 .
	var raw_data: String:
		get:
			return _get_by_key_with_default('rawData', '')
	
	# 用户信息签名 , 读取 signature 字段 .
	var signature: String:
		get:
			return _get_by_key_with_default('signature', '')
	
	# 加密后的用户信息数据 , 读取 encryptedData 字段 .
	var encrypted_data: String:
		get:
			return _get_by_key_with_default('encryptedData', '')
	
	# 加密算法初始向量 , 读取 iv 字段 .
	var iv: String:
		get:
			return _get_by_key_with_default('iv', '')
	
	# 实名认证状态 , 读取 realNameAuthenticationStatus 字段 .
	var real_name_authentication_status: Variant:
		get:
			return _get_by_key_with_default('realNameAuthenticationStatus', null)
	
	# 成功结果里的错误信息 , 读取 errMsg 字段 .
	var err_msg: String:
		get:
			return _get_by_key_with_default('errMsg', '')
	
	# 用户信息对象 .
	class UserInfo extends TTObject:
		# 用户头像地址 , 读取 avatarUrl 字段 .
		var avatar_url: String:
			get:
				return _get_by_key_with_default('avatarUrl', '')
		
		# 用户昵称 , 读取 nickName 字段 .
		var nick_name: String:
			get:
				return _get_by_key_with_default('nickName', '')
		
		# 用户性别 , 读取 gender 字段 .
		var gender: Variant:
			get:
				return _get_by_key_with_default('gender', null)
		
		# 用户所在城市 , 读取 city 字段 .
		var city: String:
			get:
				return _get_by_key_with_default('city', '')
		
		# 用户所在省份 , 读取 province 字段 .
		var province: String:
			get:
				return _get_by_key_with_default('province', '')
		
		# 用户所在国家 , 读取 country 字段 .
		var country: String:
			get:
				return _get_by_key_with_default('country', '')
		
		# 用户语言 , 读取 language 字段 .
		var language: String:
			get:
				return _get_by_key_with_default('language', '')
		
		# 返回嵌套用户信息对象的调试文本 .
		func _to_string() -> String:
			# 把头像 , 昵称 , 性别 , 地区与语言拼成调试文本 .
			return 'UserInfo{ ' \
			  + 'avatar_url=' + str(avatar_url) + ', ' \
			  + 'nick_name=' + str(nick_name) + ', ' \
			  + 'gender=' + str(gender) + ', ' \
			  + 'city=' + str(city) + ', ' \
			  + 'province=' + str(province) + ', ' \
			  + 'country=' + str(country) + ', ' \
			  + 'language=' + str(language) + ', ' \
			+ '}'
		
	# 返回成功结果对象的调试文本 .
	func _to_string() -> String:
		# 把嵌套用户信息与签名等字段拼成调试文本 .
		return 'SuccessRes0{ ' \
		  + 'user_info=' + str(user_info) + ', ' \
		  + 'raw_data=' + str(raw_data) + ', ' \
		  + 'signature=' + str(signature) + ', ' \
		  + 'encrypted_data=' + str(encrypted_data) + ', ' \
		  + 'iv=' + str(iv) + ', ' \
		  + 'real_name_authentication_status=' + str(real_name_authentication_status) + ', ' \
		  + 'err_msg=' + str(err_msg) + ', ' \
		+ '}'
	
# 读用户信息失败回调的结果对象 .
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
	
# 读用户信息完成回调的结果对象 .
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
	
