extends RefCounted

## 交互网关：单机同步、网络排队，同一个交互模块两套运行形态。
## local  — submit() 当场解析并返回结果（现有单机手感不变）。
## queued — submit() 只入队，world 每帧 poll() 解析；结果走 result 信号。
## request 里同时放本地对象引用和可序列化的 id/格/来源字段：
## 单机用对象引用；将来网络桥只取 id/格/来源发服务端，解析器在服务端跑。

signal result(request_id: int, result: Dictionary)

const MODE_LOCAL := "local"
const MODE_QUEUED := "queued"

var mode := MODE_LOCAL
var resolver: Callable
var queue: Array = []
var nextId := 1
## request_id -> 结果：重复包/重复提交只执行一次。
var done: Dictionary = {}
var seen: Dictionary = {}


func Setup(resolver: Callable) -> void:
	resolver = resolver


func SetMode(Mode: String) -> void:
	mode = Mode if Mode == MODE_QUEUED else MODE_LOCAL


func Mode() -> String:
	return mode


func NewRequestId() -> int:
	var _id := nextId
	nextId += 1
	return _id


## 提交一次交互。local 返回 {ok, request_id, ...}；queued 返回 {accepted, request_id}。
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


## 网络/排队模式：每帧由 world 调一次；local 模式直接返回 0。
func Poll(maxCount: int = 8) -> int:
	if mode != MODE_QUEUED or queue.is_empty():
		return 0
	var _count := mini(maxCount, queue.size())
	for _i in range(_count):
		var _req: Dictionary = queue.pop_front()
		var _requestId := int(_req.get("requestId", 0))
		var _out := Resolve(_req)
		done[_requestId] = _out
		result.emit(_requestId, _out)
	return _count


func Resolve(req: Dictionary) -> Dictionary:
	if not resolver.is_valid():
		return {"ok": false, "requestId": int(req.get("requestId", 0)), "error": "noResolver"}
	var _out: Variant = resolver.call(req)
	if _out is Dictionary:
		return _out
	return {"ok": bool(_out), "requestId": int(req.get("requestId", 0))}
