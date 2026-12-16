# 微信小游戏后端 , 登录走 wx.login 拿临时码 .
extends "PlatformBackend.gd"

# 微信登录超时秒数 .
const LOGIN_TIMEOUT_SECONDS := 10.0

# 微信 JS 接口 .
var wx: JavaScriptObject = null
# 回调引用保活 .
var callbacks: Array = []


# 微信接口可用即视为可用 .
func IsAvailable() -> bool:
	return WxInterface() != null


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 微信登录 , 等成功或失败回调 .
func Login() -> Dictionary:
	# 微信接口对象 .
	var _wx := WxInterface()
	if _wx == null:
		return {"ok": false, "error": "wxUnavailable"}
	# 登录选项 .
	var _opts := JsOptions()
	if _opts == null:
		return {"ok": false, "error": "wxUnavailable"}
	# 完成标记盒 .
	var _done := [false]
	# 结果回填盒 .
	var _box := [{}]
	# 成功回调 .
	var _successCb := JavaScriptBridge.create_callback(func(args: Array) -> void:
		# 回调结果对象 .
		var _res: Variant = args[0] if args.size() > 0 else null
		# 授权码文本 .
		var _value := ReadString(_res, ["code"], "")
		_box[0] = {"ok": not _value.is_empty(), "code": _value, "error": "emptyLoginCode" if _value.is_empty() else ""}
		_done[0] = true
	)
	# 失败回调 .
	var _failCb := JavaScriptBridge.create_callback(func(args: Array) -> void:
		# 回调结果对象 .
		var _res: Variant = args[0] if args.size() > 0 else null
		_box[0] = {"ok": false, "error": ReadString(_res, ["errMsg", "err_msg"], "wxLoginFailed")}
		_done[0] = true
	)
	callbacks.append(_successCb)
	callbacks.append(_failCb)
	_opts["success"] = _successCb
	_opts["fail"] = _failCb
	_wx.login(_opts)
	# 主场景树 .
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree != null:
		_tree.create_timer(LOGIN_TIMEOUT_SECONDS).timeout.connect(func() -> void: _done[0] = true, CONNECT_ONE_SHOT)
	while not _done[0]:
		await (Engine.get_main_loop() as SceneTree).process_frame
	if _box[0].is_empty():
		return {"ok": false, "error": "wxLoginTimeout"}
	return _box[0]


# 取微信 JS 接口 .
func WxInterface() -> JavaScriptObject:
	if wx != null:
		return wx
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	# JavaScriptBridge 单例 .
	var _bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if _bridge == null:
		return null
	# 微信接口对象 .
	var _js: Variant = _bridge.call("get_interface", "wx")
	if _js is JavaScriptObject:
		wx = _js
	return wx


# 微信原生接口要真 JS 对象 , 不能直接塞字典 .
func JsOptions() -> JavaScriptObject:
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	# 空 JS 对象 .
	var _obj: Variant = JavaScriptBridge.eval("({})")
	return _obj if _obj is JavaScriptObject else null


# 从回调数据里读字符串 .
func ReadString(source: Variant, keys: Array, fallback: String) -> String:
	if source is Dictionary:
		# 逐个候选键查找 .
		for _key in keys:
			if (source as Dictionary).has(_key):
				return str((source as Dictionary)[_key])
	if source is Object:
		# 逐个候选键查找 .
		for _key in keys:
			# 字段值 .
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return str(_value)
	return fallback
