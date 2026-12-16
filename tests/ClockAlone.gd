extends Node

## 验证：battle 模块被关掉时，clock 照样装得上，走得动，且不报错。
## 玩法上等于"没有战斗模块也能进世界看时间"。
## 关模块靠 modules.json 的 disabled；本用例自己读配置判断，不硬编码期望。

var passed := 0
var failed := 0
var battleDisabled := false


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	await CheckAll()
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func CheckAll() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "Kernel.boot 返回 true")
	var _active: Array = Kernel.ActiveModules()
	Check(_active.has("clock"), "clock 已装载")
	battleDisabled = not _active.has("battle")
	Check(battleDisabled, "battle 未装载（modules.json 关了 battle 才验得动）")
	if not battleDisabled:
		print("  跳过：modules.json 没关 battle，本用例的隔离前提不成立")
		return

	var _clock = Kernel.GetService(ConstDefine.SERVICE_CLOCK)
	Check(_clock != null, "clock 服务可取出")
	if _clock == null:
		return
	_clock = _clock as Node
	if _clock == null or not is_instance_valid(_clock):
		Check(false, "clock 服务是有效节点")
		return

	_clock.StartRun()
	Check(_clock.IsRunning(), "开表成功")

	var _before: float = _clock.TimeHours()
	for _i in range(30):
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	var _after: float = _clock.TimeHours()
	Check(_after > _before, "没有战斗模块时时间照常前进 %.4f -> %.4f" % [_before, _after])

	# 没有 battle 模块，这两条消息永远不会来；手动验证暂停开关本身可用
	_clock.SetBattlePaused(true)
	var _pausedAt: float = _clock.TimeHours()
	await get_tree().create_timer(0.2).timeout
	Check(is_equal_approx(_clock.TimeHours(), _pausedAt), "暂停后时间不再前进")
	_clock.SetBattlePaused(false)
	await get_tree().create_timer(0.2).timeout
	Check(_clock.TimeHours() > _pausedAt, "解除暂停后时间继续前进")

	_clock.StopRun()
	Check(not _clock.IsRunning(), "停表成功")


func Check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("  PASS ", label)
	else:
		failed += 1
		print("  FAIL ", label)
