extends Node

## 只读：采集读条 + 移动中断验收。
## ① 读条中 _request_hero_move（点地）→ 中断；② 读条中直走起步 → 中断；
## ③ 不移动 → 正常读完发 completed；④ 移动后角色确实按新指令走（强制移动允许）。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false
var done := 0
var cancel := 0


func _ready() -> void:
	if not await Kernel.Boot():
		print("GC boot fail")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("GC timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func OnDone() -> Variant:
	done += 1
	return {"success": true, "text": "完成"}


func OnCancel() -> void:
	cancel += 1


func BarRunning() -> bool:
	var _bar = view.get("hudView").get("gatherLoading")
	return _bar != null and bool(_bar.call("IsRunning"))


func Reset() -> void:
	done = 0
	cancel = 0


func Run() -> void:
	await get_tree().process_frame
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	# ① 点地中断
	Reset()
	view.get("hudView").call("StartGatherLoading", 5.0, "采集中", Callable(self, "OnDone"), Callable(self, "OnCancel"))
	var _runningA := BarRunning()
	# 挑一个可达的邻格当目标（避开建筑/水）
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _target := _hero + Vector2i(1, 0)
	for _off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(0, 2)]:
		var _c: Vector2i = _hero + _off
		if not _grid.is_point_solid(_c):
			_target = _c
			break
	# 模拟真实点击链：直走档下点物件会先把控制器切回点击再走（_handle_plane_tap 同款）。
	var _ctrl = view.get("heroView").get("heroController")
	if _ctrl != null:
		_ctrl.SetStrategy("click")
	view.get("inputView").call("RequestHeroMove", _target)
	await get_tree().process_frame
	await get_tree().process_frame
	var _afterClick := BarRunning()
	print("GC click_move: running_before=%s running_after=%s cancelled=%d done=%d moved=%s" % [
		str(_runningA), str(_afterClick), cancel, done, str(bool(view.get("heroView").get("_moving")))])
	# ② 直走中断（摇杆/键盘）
	Reset()
	view.get("hudView").call("StartGatherLoading", 5.0, "采集中", Callable(self, "OnDone"), Callable(self, "OnCancel"))
	var _runningB := BarRunning()
	view.get("inputView").call("OnStickDirection", Vector2(1, 0))
	view.get("inputView").call("TickDirectControl", 0.016)
	await get_tree().process_frame
	var _afterDirect := BarRunning()
	print("GC direct_move: running_before=%s running_after=%s cancelled=%d done=%d direct_walking=%s" % [
		str(_runningB), str(_afterDirect), cancel, done, str(bool(view.get("inputView").get("directWalking")))])
	view.get("inputView").call("StopDirectWalk")
	view.get("inputView").call("OnStickDirection", Vector2.ZERO)
	# ③ 不移动：正常读完
	Reset()
	view.get("hudView").call("StartGatherLoading", 0.15, "采集中", Callable(self, "OnDone"), Callable(self, "OnCancel"))
	await get_tree().create_timer(0.5).timeout
	print("GC idle_complete: done=%d cancelled=%d running=%s" % [
		done, cancel, str(BarRunning())])
	# ④ 移动后角色真的开始走（强制移动允许）
	print("GC move_allowed: moving=%s hero=%s" % [
		str(bool(view.get("heroView").get("_moving"))), str(view.get("heroView").get("_heroCell"))])
	get_tree().quit(0)
