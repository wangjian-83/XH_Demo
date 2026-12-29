class_name MiniGameWsTransport
extends 'res://Assets/Scripts/Net/WsTransport.gd'

## 小游戏 WebSocket 传输实现，通过 tt/wx JS 桥收发 .

#region 变量

var preferredApi: String = 'auto'
var activeApiName: String = ''
var socketTask: Variant = null
var socketGen: int = 0
var activeCallbacks: Array = []
var sendFailCallback: Variant = null
var apiResolver: Callable = Callable()
var objectFactory: Callable = Callable()
var callbackFactory: Callable = Callable()

#endregion


#region 函数

func _IsRealTransport() -> bool:
	return true


func SetPreferredApi(value: String) -> void:
	preferredApi = value.strip_edges().to_lower()


func ActiveApiName() -> String:
	return activeApiName


func ActiveCallbackCount() -> int:
	return activeCallbacks.size()


func Dispose() -> void:
	CloseSocket('dispose')
	_CleanupSocket()


func _ResolveApi(apiName: String) -> Variant:
	if apiResolver.is_valid():
		return apiResolver.call(apiName)
	var _bridge: Variant = _GetJsBridge()
	return _bridge.get_interface(apiName) if _bridge != null else null


func _CreateJsObject() -> Variant:
	if objectFactory.is_valid():
		return objectFactory.call()
	var _bridge: Variant = _GetJsBridge()
	return _bridge.eval('({})') if _bridge != null else null


func _CreateJsCallback(fn: Callable) -> Variant:
	if callbackFactory.is_valid():
		return callbackFactory.call(fn)
	var _bridge: Variant = _GetJsBridge()
	return _bridge.create_callback(fn) if _bridge != null else null


func _GetJsBridge() -> Variant:
	if not Engine.has_singleton('JavaScriptBridge'):
		return null
	return Engine.get_singleton('JavaScriptBridge')


func _PickApi() -> Array:
	var _order: Array = [preferredApi] if preferredApi in ['tt', 'wx'] else ['tt', 'wx']
	for _apiName in _order:
		var _apiObj: Variant = _ResolveApi(str(_apiName))
		if _apiObj != null:
			return [str(_apiName), _apiObj]
	return ['', null]


func _CleanupSocket() -> void:
	socketGen += 1
	activeCallbacks.clear()
	sendFailCallback = null
	socketTask = null


static func _MakeWeakDispatcher(weakSelf: WeakRef, gen: int, methodName: String) -> Callable:
	return func(args: Array) -> void:
		var _inst: Variant = weakSelf.get_ref()
		if _inst != null:
			_inst.call(methodName, gen, args)


func _OpenRawSocket(connectUrl: String) -> Dictionary:
	_CleanupSocket()
	var _picked: Array = _PickApi()
	var _api: Variant = _picked[1]
	if _api == null:
		activeApiName = ''
		return {'ok': false, 'error': 'miniGameWsUnavailable'}
	activeApiName = str(_picked[0])
	var _opts: Variant = _CreateJsObject()
	if _opts == null:
		return {'ok': false, 'error': 'connectFailed'}
	_opts['url'] = connectUrl
	if not str(token).is_empty():
		var _header: Variant = _CreateJsObject()
		if _header == null:
			return {'ok': false, 'error': 'connectFailed'}
		_header['Authorization'] = 'Bearer ' + str(token)
		_opts['header'] = _header
	var _task: Variant = _api.connectSocket(_opts)
	if _task == null:
		return {'ok': false, 'error': 'connectFailed'}
	socketTask = _task
	var _gen: int = socketGen
	var _weakSelf: WeakRef = weakref(self)
	var _onOpen: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, _gen, '_OnJsOpen'))
	var _onMessage: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, _gen, '_OnJsMessage'))
	var _onClose: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, _gen, '_OnJsClose'))
	var _onError: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, _gen, '_OnJsError'))
	var _onSendFail: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, _gen, 'OnJsSendFail'))
	if _onOpen == null or _onMessage == null or _onClose == null or _onError == null:
		_CleanupSocket()
		return {'ok': false, 'error': 'callbackUnavailable'}
	activeCallbacks.append(_onOpen)
	activeCallbacks.append(_onMessage)
	activeCallbacks.append(_onClose)
	activeCallbacks.append(_onError)
	if _onSendFail != null:
		sendFailCallback = _onSendFail
		activeCallbacks.append(_onSendFail)
	_task.onOpen(_onOpen)
	_task.onMessage(_onMessage)
	_task.onClose(_onClose)
	_task.onError(_onError)
	return {'ok': true}


const MAX_INBOUND_BYTES: int = 65536


func _SendRawText(text: String) -> Dictionary:
	if socketTask == null:
		return {'ok': false, 'error': 'notOpen'}
	var _opts: Variant = _CreateJsObject()
	if _opts == null:
		return {'ok': false, 'error': 'sendFailed'}
	_opts['data'] = text
	if sendFailCallback != null:
		_opts['fail'] = sendFailCallback
	socketTask.send(_opts)
	return {'ok': true}


func OnJsSendFail(gen: int, args: Array) -> void:
	if gen != socketGen:
		return
	var _payload: Variant = args[0] if not args.is_empty() else null
	var _reason: String = str(_ReadField(_payload, 'errMsg', 'sendFailed'))
	_HandleRawClose(_reason, 1006)


func _CloseRawSocket(reason: String) -> void:
	var _oldTask: Variant = socketTask
	_CleanupSocket()
	if _oldTask == null:
		return
	var _opts: Variant = _CreateJsObject()
	if _opts == null:
		return
	_opts['code'] = 1000
	_opts['reason'] = reason
	_oldTask.close(_opts)


func _OnJsOpen(gen: int, _args: Array) -> void:
	if gen != socketGen:
		return
	_HandleRawOpen()


func _OnJsMessage(gen: int, args: Array) -> void:
	if gen != socketGen:
		return
	var _payload: Variant = args[0] if not args.is_empty() else null
	var _text: String = String(_payload) if _payload is String else str(_ReadField(_payload, 'data', ''))
	if _text.to_utf8_buffer().size() > MAX_INBOUND_BYTES:
		_CloseRawSocket('messageTooBig')
		_HandleRawClose('messageTooBig', 1009)
		return
	_HandleRawMessage(_text)


func _OnJsClose(gen: int, args: Array) -> void:
	if gen != socketGen:
		return
	var _payload: Variant = args[0] if not args.is_empty() else null
	var _code: int = int(_ReadField(_payload, 'code', 1000))
	var _reason: String = str(_ReadField(_payload, 'reason', ''))
	if _reason.is_empty():
		_reason = str(_ReadField(_payload, 'errMsg', ''))
	if _reason.is_empty():
		_reason = 'closed'
	_CleanupSocket()
	_HandleRawClose(_reason, _code)


func _OnJsError(gen: int, args: Array) -> void:
	if gen != socketGen:
		return
	var _payload: Variant = args[0] if not args.is_empty() else null
	var _reason: String = str(_ReadField(_payload, 'errMsg', ''))
	if _reason.is_empty():
		_reason = str(_ReadField(_payload, 'message', ''))
	if _reason.is_empty():
		_reason = 'socketError'
	_CleanupSocket()
	_HandleRawClose(_reason, 1006)


func _ReadField(source: Variant, key: String, defaultValue: Variant = null) -> Variant:
	if source is Dictionary:
		var _dict: Dictionary = source
		if _dict.has(key) and _dict[key] != null:
			return _dict[key]
		return defaultValue
	if source is Object:
		var _obj: Object = source
		var _value: Variant = _obj.get(key)
		return _value if _value != null else defaultValue
	return defaultValue

#endregion
