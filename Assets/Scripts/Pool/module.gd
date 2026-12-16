# 池模块 , 负责池服务装配与定时清扫 .
extends GameModule

# 清扫间隔秒数 .
const SWEEP_INTERVAL := 30.0

# 池服务实例 .
var Service: NodePoolService
# 清扫计时 .
var sweepTimer := 0.0


# 装配池服务并登记 .
func Setup() -> bool:
	Service = NodePoolService.new()
	RegisterService(ConstDefine.SERVICE_POOL, Service)
	PoolMgr.Bind(Service)
	return true


# 每帧累积清扫计时 .
func _process(delta: float) -> void:
	# 性能看门狗 .
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		Tick(delta)
		return
	# 计时起点 .
	var _started := Time.get_ticks_usec()
	Tick(delta)
	_perf.call("NoteSpan", "池清扫拍", Time.get_ticks_usec() - _started)


# 到点执行一次池清扫 .
func Tick(delta: float) -> void:
	# 刻意保留的每帧累加节流：只攒计时 , 30 秒才真正清扫一次 .
	sweepTimer += delta
	if sweepTimer < SWEEP_INTERVAL:
		return
	sweepTimer = 0.0
	if Service != null:
		Service.Sweep()


# 摘掉服务与计时 .
func Teardown() -> void:
	PoolMgr.Unbind(Service)
	if Service != null:
		Service.Clear()
	Service = null
	super.Teardown()
