extends Node

## 雷击定身探针（2026-11-03）：
## 1) 走视图的落雷入口：主角立绘压暗，定身记到「当前游戏分钟 + 5」。
##    落点随机/雨圈内/只在闪电状态触发由 _thunder_probe 管，这里不碰测试按钮。
## 2) 定身期间点地移动被拒（move_hero_to 不启动补间），A 范围开关打不开。
## 3) 落点九宫格里的怪也记进定身表（玩家和怪同一条规则）。
## 4) 真实时钟跨过结束分钟：主角立绘恢复原色，定身查询变 false。
## 任何一条不过都打印 FIRST DIFF 并以退出码 1 结束。

const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
const STUN_TINT := DISASTER_LAYER.SCORCHED_TINT

var view: Node = null
var frames := 0
var started := false
var failures: Array[String] = []


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Check(ok: bool, label: String, detail: String) -> void:
	if ok:
		print("PASS %s" % label)
		return
	failures.append("%s | %s" % [label, detail])
	print("FAIL %s | %s" % [label, detail])


func Run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not ClockMgr.IsLive():
		print("FAIL clock_not_live")
		get_tree().quit(1)
		return
	var _hero: Vector2i = view.get("HeroView").get("heroCell")
	var _token: Control = view.get("HeroView").get("HeroToken")
	if _token == null:
		print("FAIL hero_missing")
		get_tree().quit(1)
		return

	# —— 1) 落雷入口：主角变暗并进入定身 ——
	var _minuteBefore := int(view.call("ClockGameMinute"))
	view.get("env").call("OnWeatherLightningStrike", _hero)
	var _until := int(view.get("HeroView").get("HeroStunUntilMinute"))
	var _tint := _token.modulate
	print("PROBE hero=%s minute=%d until=%d tint=%s" % [
		str(_hero), _minuteBefore, _until, str(_tint)])
	Check(_until == _minuteBefore + 5, "stunUntilPlus5",
		"until=%d expected=%d" % [_until, _minuteBefore + 5])
	Check(bool(view.call("IsWorldUnitStunned", _hero)), "heroStunned",
		"hero=%s not in stun table" % str(_hero))
	Check(absf(_tint.r - STUN_TINT.r) < 0.01 and absf(_tint.g - STUN_TINT.g) < 0.01
		and absf(_tint.b - STUN_TINT.b) < 0.01, "heroDarkened",
		"tint=%s expected=%s" % [str(_tint), str(STUN_TINT)])

	# —— 2) 定身期间不能点地走，不能开 A 范围 ——
	var _movingBefore: bool = view.get("HeroView").get("moving")
	var _dest := FindWalkableNeighbor(_hero)
	view.call("MoveHeroTo", _dest)
	var _movingAfter: bool = view.get("HeroView").get("moving")
	Check(not _movingBefore and not _movingAfter, "moveBlocked",
		"moving %s->%s dest=%s" % [str(_movingBefore), str(_movingAfter), str(_dest)])
	var _rangeBefore: bool = view.get("InputView").get("RangeActive")
	view.get("InputView").call("ToggleMoveRange")
	var _rangeAfter: bool = view.get("InputView").get("RangeActive")
	Check(not _rangeBefore and not _rangeAfter, "rangeBlocked",
		"range %s->%s" % [str(_rangeBefore), str(_rangeAfter)])

	# —— 3) 怪：雷击中心放在怪脚下，怪也必须进定身表 ——
	var _monsterCell := FindMonsterCell()
	if _monsterCell.x >= 0:
		view.call("ApplyLightningStun", _monsterCell)
		var _stunMap: Dictionary = view.get("env").get("monsterStunUntil")
		Check(bool(view.call("IsWorldUnitStunned", _monsterCell)), "monsterStunned",
			"monster=%s table=%s" % [str(_monsterCell), str(_stunMap)])
	else:
		print("SKIP monster_stunned: 地图没有怪")

	# —— 4) 真实时钟路径：再定身一次，不手动改结束分钟，等顶部时钟自己走过 5 个分钟刻度 ——
	view.call("ApplyLightningStun", _hero)
	var _waitUntil := int(view.get("HeroView").get("HeroStunUntilMinute"))
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	var _waitMs := int((5.0 * _hourSeconds / 60.0 + 2.0) * 1000.0)
	var _waitStart := Time.get_ticks_msec()
	while bool(view.call("IsWorldUnitStunned", _hero)) \
			and Time.get_ticks_msec() - _waitStart < _waitMs:
		await get_tree().process_frame
	var _restored := _token.modulate
	print("PROBE clock_wait until=%d now=%d elapsed_ms=%d stun=%s tint=%s" % [
		_waitUntil, int(view.call("ClockGameMinute")),
		Time.get_ticks_msec() - _waitStart,
		str(view.call("IsWorldUnitStunned", _hero)), str(_restored)])
	Check(not bool(view.call("IsWorldUnitStunned", _hero)), "stunExpiredByClock",
		"hero still stunned until=%d now=%d" % [
			_waitUntil, int(view.call("ClockGameMinute"))])
	Check(absf(_restored.r - 1.0) < 0.01 and absf(_restored.g - 1.0) < 0.01
		and absf(_restored.b - 1.0) < 0.01, "heroTintRestoredByClock",
		"tint=%s expected white" % str(_restored))

	if failures.is_empty():
		print("PROBE RESULT PASS")
		get_tree().quit(0)
	else:
		print("PROBE RESULT FAIL %d" % failures.size())
		print("FIRST DIFF: %s" % failures[0])
		get_tree().quit(1)


func FindWalkableNeighbor(cell: Vector2i) -> Vector2i:
	var _w: int = int(view.get("loader").get("MapW"))
	var _h: int = int(view.get("loader").get("MapH"))
	var _grid: AStarGrid2D = view.get("loader").get("grid")
	for _dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var _next: Vector2i = cell + _dir
		if WORLD_LOGIC.InBounds(_next, _w, _h) and not _grid.is_point_solid(_next):
			return _next
	return cell


func FindMonsterCell() -> Vector2i:
	var _objects: Array = view.get("loader").get("sim").WorldMap().get("objects", [])
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			return Vector2i(int(_raw.get("x", -1)), int(_raw.get("y", -1)))
	return Vector2i(-1, -1)
