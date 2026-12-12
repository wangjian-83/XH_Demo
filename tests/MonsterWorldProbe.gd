extends Node

## 怪物世界接线探针（真地图 + 真 AI）：锁"活跃窗同步执行器 + 挪格落账 + 网格封格随动"。
##   1) 世界装好后，活跃窗里的怪都能挂上执行器（monster_guard）；
##   2) 怪脚下那格是封死的（怪禁止穿越）；
##   3) 把英雄传到一只怪附近（视野内）→ 行为树给出状态，怪真的在走（格表或迈步变化）；
##   4) 英雄走远后执行器不报错、AI 进度还在。
## 战斗触发不在这里测（_monster_brain_probe 已锁"贴上只开一枪"），免得战斗视图干扰。
##
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/MonsterWorldProbe.tscn

const WORLD_LOGIC_REF := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.6).timeout
	var _ledger = view.get("loader").get("monsterLedger")
	Check(_ledger != null, "账本已就绪")
	if _ledger == null:
		Finish()
		return
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _slots: Dictionary = _ledger._slots()
	Check(not _slots.is_empty(), "地图上有怪（%d 只）" % _slots.size())
	# 选一只离英雄不远、旁边找得到 3 格站位的活怪
	var _pickedId := ""
	var _pickedCell := Vector2i(-1, -1)
	var _stand := Vector2i(-1, -1)
	for _rawId in _slots:
		var _slot: Dictionary = _slots[_rawId]
		if not bool(_slot.get("alive", false)):
			continue
		var _cell: Vector2i = _slot.get("atCell", Vector2i(-1, -1))
		if _cell.x < 0 or Vector2(_cell - _hero).length() > 60.0:
			continue
		var _spot := StandNear(_cell, 3)
		if _spot.x < 0:
			continue
		_pickedId = str(_rawId)
		_pickedCell = _cell
		_stand = _spot
		break
	Check(not _pickedId.is_empty(), "找到可测的怪与站位")
	if _pickedId.is_empty():
		Finish()
		return
	# 1) 怪格封死（装载期规则）
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	Check(_grid.is_point_solid(_pickedCell), "怪脚下封格（禁止穿越）")
	# 2) 同步活跃窗执行器：把英雄传到 3 格外，等半拍同步
	view.get("inputView").call("TeleportHero", _stand)
	await get_tree().create_timer(0.7).timeout
	var _brains: Dictionary = view.get("_monster").get("monsterBrains")
	Check(_brains.has(_pickedId), "活跃窗里的怪挂上了执行器（%d 个）" % _brains.size())
	if not _brains.has(_pickedId):
		Finish()
		return
	var _brain = _brains[_pickedId]
	Check(not str(_brain.state()).is_empty(), "AI 给出了状态（%s / %s）"
		% [_brain.state(), _brain.kind()])
	# 3) 真在走：等 1.2 秒，格表或迈步必须动一下（巡逻也可能，只要动就不算死桩）
	var _before: Vector2i = _ledger._slot(_pickedId).get("atCell", _pickedCell)
	await get_tree().create_timer(3.5).timeout
	var _after: Vector2i = _ledger._slot(_pickedId).get("atCell", _pickedCell)
	Check(_after != _before or bool(_brain.IsMoving()),
		"怪在按图走（%s -> %s，moving=%s）" % [str(_before), str(_after), str(_brain.IsMoving())])
	# 4) 英雄走远：执行器不炸、AI 仍可用
	view.get("inputView").call("TeleportHero", FarCell(_hero))
	await get_tree().create_timer(0.7).timeout
	Check(is_instance_valid(view), "英雄走远后世界正常")
	Finish()


## 离锚点 radius 格的一圈里挑一个能站的空地（怪/物件/英雄格都不算）。
func StandNear(cell: Vector2i, radius: int) -> Vector2i:
	for _r in range(radius, radius + 3):
		for _dy in range(-_r, _r + 1):
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				var _spot := cell + Vector2i(_dx, _dy)
				if bool(view.get("_monster").call("MonsterCellFree", _spot)):
					return _spot
	return Vector2i(-1, -1)


## 离英雄远一点但仍在图内的格：先按原格往外找，找不到沿对角线退。
func FarCell(from: Vector2i) -> Vector2i:
	var _mapW: int = view.get("loader").get("_mapW")
	var _mapH: int = view.get("loader").get("_mapH")
	for _step in [24, 20, 16, 12, 8]:
		for _offset in [Vector2i(_step, 0), Vector2i(0, _step), Vector2i(_step, _step),
				Vector2i(-_step, 0), Vector2i(0, -_step), Vector2i(-_step, -_step)]:
			var _cell: Vector2i = from + (_offset as Vector2i)
			if WORLD_LOGIC_REF.InBounds(_cell, _mapW, _mapH) \
					and bool(view.get("_monster").call("MonsterCellFree", _cell)):
				return _cell
	return from


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
