extends RefCounted

# 交互网关, 单机同步执行, 网络排队执行, 同一个交互模块两套运行形态 .

# 排队模式下每执行完一次请求发出的结果信号 .
signal Result(requestId: int, Result: Dictionary)

# 本地模式, 请求立即同步执行 .
const MODE_LOCAL := "local"
# 排队模式, 请求入队后由每帧轮询执行 .
const MODE_QUEUED := "queued"

# 当前运行模式 .
var mode := MODE_LOCAL
# 实际解析请求的回调 .
var resolver: Callable
# 排队模式下等待执行的请求队列 .
var queue: Array = []
# 下一个可分配的请求编号 .
var nextId := 1
# 请求编号到结果的映射, 重复包和重复提交只执行一次 .
var done: Dictionary = {}
# 已见过的请求编号集合 .
var seen: Dictionary = {}


# 设置请求解析回调 .
func Setup(resolver: Callable) -> void:
	self.resolver = resolver


# 切换运行模式, 只接受排队或本地 .
func SetMode(mode: String) -> void:
	self.mode = mode if mode == MODE_QUEUED else MODE_LOCAL


# 读取当前运行模式 .
func Mode() -> String:
	return mode


# 分配一个新的请求编号 .
func NewRequestId() -> int:
	# 先记下当前编号 .
	var _id := nextId
	nextId += 1
	return _id


# 提交一次交互, 本地立刻执行, 排队模式先入队 .
func Submit(request: Dictionary) -> Dictionary:
	# 拷一份请求, 避免改动调用方的字典 .
	var _req: Dictionary = request.duplicate()
	# 取请求编号 .
	var _requestId := int(_req.get("requestId", 0))
	if _requestId <= 0:
		_requestId = NewRequestId()
		_req["requestId"] = _requestId
	if seen.has(_requestId):
		return done.get(_requestId, {"ok": false, "requestId": _requestId, "duplicate": true})
	seen[_requestId] = true
	if mode == MODE_LOCAL:
		# 本地模式立刻同步执行 .
		var _out := Resolve(_req)
		done[_requestId] = _out
		return _out
	queue.append(_req)
	return {"accepted": true, "queued": true, "requestId": _requestId}


# 排队模式轮询, 每帧由 world 调一次, 最多执行 maxCount 个请求 .
func Poll(maxCount: int = 8) -> int:
	if mode != MODE_QUEUED or queue.is_empty():
		return 0
	# 这一帧最多执行的请求数 .
	var _count := mini(maxCount, queue.size())
	# 逐个执行队列里的请求 .
	for _i in range(_count):
		# 取出队首请求 .
		var _req: Dictionary = queue.pop_front()
		# 取请求编号 .
		var _requestId := int(_req.get("requestId", 0))
		# 执行这次请求 .
		var _out := Resolve(_req)
		done[_requestId] = _out
		Result.emit(_requestId, _out)
	return _count


# 调用解析回调执行单个请求 .
func Resolve(req: Dictionary) -> Dictionary:
	if not resolver.is_valid():
		return {"ok": false, "requestId": int(req.get("requestId", 0)), "error": "noResolver"}
	# 调用解析回调执行请求 .
	var _out: Variant = resolver.call(req)
	if _out is Dictionary:
		return _out
	return {"ok": bool(_out), "requestId": int(req.get("requestId", 0))}
