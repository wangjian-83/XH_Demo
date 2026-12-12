extends RefCounted

# 交互网关,单机同步,网络排队，同一个交互模块两套运行形态 .

# 信号: 结果 .
signal Result(request_id: int, Result: Dictionary)

# 常量: 模式本地 .
const MODE_LOCAL := "local"
# 常量: 模式queued .
const MODE_QUEUED := "queued"

# 模式 .
var mode := MODE_LOCAL
# resolver .
var resolver: Callable
# queue .
var queue: Array = []
# next编号 .
var nextId := 1
# request_id -> 结果,重复包/重复提交只执行一次 .
var done: Dictionary = {}
# seen .
var seen: Dictionary = {}


# 装配 .
func Setup(resolver: Callable) -> void:
	self.resolver = resolver


# 设置模式 .
func SetMode(mode: String) -> void:
	self.mode = mode if mode == MODE_QUEUED else MODE_LOCAL


# 模式 .
func Mode() -> String:
	return mode


# 新建request编号 .
func NewRequestId() -> int:
	var _id := nextId
	nextId += 1
	return _id


# 提交一次交互 .
func Submit(request: Dictionary) -> Dictionary:
	var _req: Dictionary = request.duplicate()
	var _requestId := int(_req.get("requestId", 0))
	if _requestId <= 0:
		_requestId = NewRequestId()
		_req["requestId"] = _requestId
	if seen.has(_requestId):
		return done.get(_requestId, {"ok": false, "requestId": _requestId, "duplicate": true})
	seen[_requestId] = true
	if mode == MODE_LOCAL:
		var _out := Resolve(_req)
		done[_requestId] = _out
		return _out
	queue.append(_req)
	return {"accepted": true, "queued": true, "requestId": _requestId}


# 网络/排队模式,每帧由 world 调一次 .
func Poll(maxCount: int = 8) -> int:
	if mode != MODE_QUEUED or queue.is_empty():
		return 0
	var _count := mini(maxCount, queue.size())
	for _i in range(_count):
		var _req: Dictionary = queue.pop_front()
		var _requestId := int(_req.get("requestId", 0))
		var _out := Resolve(_req)
		done[_requestId] = _out
		Result.emit(_requestId, _out)
	return _count


# resolve .
func Resolve(req: Dictionary) -> Dictionary:
	if not resolver.is_valid():
		return {"ok": false, "requestId": int(req.get("requestId", 0)), "error": "noResolver"}
	var _out: Variant = resolver.call(req)
	if _out is Dictionary:
		return _out
	return {"ok": bool(_out), "requestId": int(req.get("requestId", 0))}
