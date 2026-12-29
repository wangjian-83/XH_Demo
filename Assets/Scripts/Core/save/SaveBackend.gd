# 存档后端接口。SaveStore 只认这三个方法。
class_name SaveBackend
extends RefCounted


# 后端是否可用 .
func Available() -> bool:
	return false


# 从远端拉存档 .
func LoadRemote() -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 上传存档 , requestId 为可选幂等请求号 .
func Upload(_rev: int, _body: Dictionary, _requestId: String = "") -> Dictionary:
	return {"ok": false, "error": "notImplemented"}
