extends Node

## 交互点/双半径/三种触发探针：
##   mouse = 人进外圈 + 点内圈；key = 人进外圈按 E；enter = 人进内圈自动。
## 运行：godot --headless --path <项目> res://tests/InteractPointProbe.tscn

const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")

var passCount := 0
var fail := 0
var done := false
var solid: Dictionary = {}
var notes: Array = []


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Run() -> void:
	solid[Vector2i(10, 10)] = true
	solid[Vector2i(10, 9)] = true
	solid[Vector2i(11, 10)] = true

	# 没配交互点：旧逻辑（贴占地格 1 格）。
	var _oldService = MakeService({})
	Check(_oldService.Interact(Obj(), Vector2i(10, 8)), "旧逻辑：站背面贴占地格算在范围内")

	# 像素口径：2.5 格半径 = 110px，够到相邻格(≈98px)、够不到隔一格(≈197px)。
	var _tight := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 2], "trigger": "mouse",
			"interactRange": 2.5, "clickRange": 2.5},
	}}
	var _service = MakeService(_tight)
	Check(not _service.Interact(Obj(), Vector2i(10, 8)), "外圈小：站背面不触发")
	Check(not _service.Interact(Obj(), Vector2i(10, 10)), "外圈小：离点 2 格不触发")
	Check(_service.Interact(Obj(), Vector2i(10, 11)), "外圈小：到点旁 1 格触发")
	var _click: Dictionary = _service.HandleCellClick(Vector2i(10, 12), Vector2i(10, 8))
	Check(not bool(_click.get("handled", true)), "远处点交互圈不直接处理")
	Check(_click.get("walkTo", Vector2i(-1, -1)) == Vector2i(10, 12), "走位目标是交互点")
	Check(not _service.ObjectAt(Vector2i(10, 12)).is_empty(), "交互点格能点到这件东西")
	var _before := notes.size()
	_service.UpdateHeroCell(Vector2i(10, 12), true)
	Check(notes.size() == _before + 1, "走到交互点后结算一次")
	Check(not notes.is_empty() and str(notes[-1]).contains("进入"), "结算内容是进入建筑")

	# 门（寻路点）：画了门就走到门格，不管交互点在立绘哪儿。
	var _doorShape := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 2], "trigger": "mouse",
			"interactRange": 5, "clickRange": 2, "door": [2, 0]},
	}}
	var _doorService = MakeService(_doorShape)
	var _doorClick: Dictionary = _doorService.HandleCellClick(Vector2i(10, 9), Vector2i(10, 5), true)
	Check(_doorClick.get("walkTo", Vector2i(-1, -1)) == Vector2i(12, 10),
		"画了门：走位到门格 (12,10)，实际 %s" % str(_doorClick.get("walkTo", Vector2i(-1, -1))))
	# 站进门格（=黄圈圆心）点：立刻触发；贴着门但在黄圈外（相邻格 98px > 88px）：先走进门格。
	var _doorNear: Dictionary = _doorService.HandleCellClick(Vector2i(12, 10), Vector2i(12, 10), true)
	Check(bool(_doorNear.get("handled", false)), "站进门格(黄圈内)点击立刻触发")
	var _doorBeside: Dictionary = _doorService.HandleCellClick(Vector2i(12, 10), Vector2i(11, 10), true)
	Check(not bool(_doorBeside.get("handled", true))
		and _doorBeside.get("walkTo", Vector2i(-1, -1)) == Vector2i(12, 10),
		"贴门 1 格(黄圈外)点击：先走进门格")
	var _doorFar: Dictionary = _doorService.HandleCellClick(Vector2i(12, 10), Vector2i(10, 8), true)
	Check(not bool(_doorFar.get("handled", true))
		and _doorFar.get("walkTo", Vector2i(-1, -1)) == Vector2i(12, 10),
		"隔 2 格点门：先走位到门格")
	# 黄圈=触发区（门上的圈）：白圈只管“...”图标——白圈内黄圈外不触发；黄圈内才触发。
	var _doorObj: Dictionary = _doorService.ObjectAt(Vector2i(10, 12))
	Check(not _doorService.Interact(_doorObj, Vector2i(10, 8)), "黄圈外(白圈内)不触发")
	Check(_doorService.Interact(_doorObj, Vector2i(12, 10)), "黄圈内触发")

	# 屋后接近（用户 11-13 复报）：人在建筑背面点建筑，寻路必须绕到正门；
	# 屋后到达绝不结算，绕到门格才结算触发。
	var _doorRear: Dictionary = _doorService.HandleCellClick(Vector2i(12, 10), Vector2i(8, 10), true)
	Check(not bool(_doorRear.get("handled", true))
		and _doorRear.get("walkTo", Vector2i(-1, -1)) == Vector2i(12, 10),
		"屋后点击：不直接触发，走位目标=门格 %s" % str(_doorRear.get("walkTo", Vector2i(-1, -1))))
	var _rearBefore := notes.size()
	_doorService.UpdateHeroCell(Vector2i(8, 10), true)
	Check(notes.size() == _rearBefore, "屋后到达(非门格)不结算触发")
	_doorService.UpdateHeroCell(Vector2i(12, 10), true)
	Check(notes.size() == _rearBefore + 1, "绕到门格才结算触发")

	# 门格被堵（画在门板上/被红格压住）：落点只能落在门前（落地线及以下），
	# 绝不退到屋后/侧面（旧代码找不到门前就放开限制，会从屋后进房间）。
	solid[Vector2i(12, 10)] = true
	var _doorBlockService = MakeService(_doorShape)
	var _doorBlock: Dictionary = _doorBlockService.HandleCellClick(Vector2i(12, 10), Vector2i(8, 10), true)
	var _frontWalk: Vector2i = _doorBlock.get("walkTo", Vector2i(-1, -1))
	Check(not bool(_doorBlock.get("handled", true)) and _frontWalk.x >= 0
		and _frontWalk != Vector2i(8, 10)
		and CellCenter(Vector2(_frontWalk)).y >= CellCenter(Vector2(12, 10)).y,
		"门格被堵：走位落点在门前 %s（绝不屋后）" % str(_frontWalk))

	# 外圈 5/内圈 3（像素圆，44px/格）：外圈进得去，内圈另行判定。
	var _mouseDefault := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 2], "trigger": "mouse",
			"interactRange": 5, "clickRange": 3},
	}}
	var _mouseService = MakeService(_mouseDefault)
	Check(not _mouseService.Interact(Obj(), Vector2i(10, 10)), "mouse：白圈内黄圈外不触发")
	Check(_mouseService.Interact(Obj(), Vector2i(10, 11)), "mouse：进黄圈(内圈)触发")
	var _bodyClick: Dictionary = _mouseService.HandleCellClick(Vector2i(10, 9), Vector2i(10, 10))
	Check(not bool(_bodyClick.get("handled", true))
		and _bodyClick.get("walkTo", Vector2i(-1, -1)) == Vector2i(10, 12),
		"mouse：点建筑占地先走到交互点，到位再结算")
	var _outsideClick: Dictionary = _mouseService.HandleCellClick(Vector2i(7, 12), Vector2i(10, 10))
	Check(not bool(_outsideClick.get("handled", true)), "mouse：外圈里既非交互点也非内圈/占地不触发")
	var _farClick: Dictionary = _mouseService.HandleCellClick(Vector2i(10, 12), Vector2i(10, 7))
	Check(not bool(_farClick.get("handled", true))
		and _farClick.get("walkTo", Vector2i(-1, -1)) == Vector2i(10, 12),
		"mouse：人不在外圈时点内圈只走过去")

	# key：进外圈按 E；点击不触发。
	var _keyShape := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 2], "trigger": "key",
			"interactRange": 5, "clickRange": 1},
	}}
	var _keyService = MakeService(_keyShape)
	_keyService.UpdateHeroCell(Vector2i(10, 7), false)
	Check(not _keyService.TryInteractKey(Vector2i(10, 7)), "key：外圈外按 E 不触发")
	_keyService.UpdateHeroCell(Vector2i(10, 10), false)
	Check(not _keyService.TryInteractKey(Vector2i(10, 10)), "key：白圈内黄圈外按 E 不触发")
	_keyService.UpdateHeroCell(Vector2i(10, 12), false)
	Check(_keyService.TryInteractKey(Vector2i(10, 12)), "key：黄圈内按 E 触发")
	var _keyClick: Dictionary = _keyService.HandleCellClick(Vector2i(10, 12), Vector2i(10, 10))
	Check(not bool(_keyClick.get("handled", true)), "key：点击只走过去，不触发")

	# enter：进内圈自动一次；站着不重复；出去再进还能触发。
	var _enterShape := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 2], "trigger": "enter",
			"interactRange": 3, "clickRange": 3},
	}}
	var _enterService = MakeService(_enterShape)
	var _enterBefore := notes.size()
	_enterService.UpdateHeroCell(Vector2i(10, 11), false)
	Check(notes.size() == _enterBefore + 1, "enter：进内圈自动触发一次")
	_enterService.UpdateHeroCell(Vector2i(10, 11), false)
	Check(notes.size() == _enterBefore + 1, "enter：停在内圈不重复触发")
	_enterService.UpdateHeroCell(Vector2i(10, 7), false)
	_enterService.UpdateHeroCell(Vector2i(10, 11), false)
	Check(notes.size() == _enterBefore + 2, "enter：出去再进再触发")
	Check(not _enterService.TryInteractKey(Vector2i(10, 11)), "enter：E 键不触发")

	# 交互点落在不可站的门洞：走位退到点旁可走格。
	solid[Vector2i(10, 11)] = true
	var _blockedPoint := {"version": 1, "shapes": {
		"prop:inn": {"point": [0, 1], "trigger": "mouse",
			"interactRange": 2, "clickRange": 2},
	}}
	var _service2 = MakeService(_blockedPoint)
	var _click2: Dictionary = _service2.HandleCellClick(Vector2i(10, 11), Vector2i(10, 7))
	var _walk2: Vector2i = _click2.get("walkTo", Vector2i(-1, -1))
	Check(_walk2 != Vector2i(10, 11) and maxi(absi(_walk2.x - 10), absi(_walk2.y - 11)) <= 2,
		"门洞格站不住时走点旁可走格 %s" % str(_walk2))


func Obj() -> Dictionary:
	return {"id": "b1", "type": "prop", "variant": "inn", "x": 10, "y": 10, "name": "客栈", "block": true}


func MakeService(shapes: Dictionary):
	var _store = WORLD_STORE.new()
	_store.LoadFrom([Obj()])
	_store.SetFootprint(Vector2i(10, 10), [Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, 0)])
	var _service = INTERACTION_SERVICE.new()
	# 2026-11-12 起“能交互说明能访问”：建筑必须配了室内场景才认领交互。
	# 探针的客栈按真实数据给它一条房间行，形状/触发判定才走得到进入 provider。
	var _interactables := {"buildings": [{
		"buildingId": "inn",
		"sceneId": "res://Assets/Resources/Scene/Room/RoomDefault.tscn",
		"sceneMode": "fixed",
	}]}
	_service.Setup(_store, null, null, Callable(self, "Notify"),
		Callable(self, "Walkable"), _interactables, shapes, [],
		Callable(self, "ArtRect"), Callable(self, "CellCenter"),
		Callable(self, "CellAt"), Vector2(176.0, 88.0))
	_service.RebuildCover()
	return _service


## 测试用等距投影：map_h=0、格子 176×88，与游戏 WorldLogic.CellCenter 同口径。
func CellCenter(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * 88.0, (cell.x + cell.y) * 44.0 + 44.0)


func CellAt(world: Vector2) -> Vector2i:
	var _u := world - Vector2(0.0, 44.0)
	var _x := (_u.x / 88.0 + _u.y / 44.0) * 0.5
	var _y := (_u.y / 44.0 - _u.x / 88.0) * 0.5
	var _cell := Vector2i(roundi(_x), roundi(_y))
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= 128 or _cell.y >= 128:
		return Vector2i(-1, -1)
	return _cell


## 这批数据都是老的格坐标点，没有 UV；返回空矩形让它走格心回退。
func ArtRect(_obj: Dictionary) -> Rect2:
	return Rect2()


func Notify(text: String) -> void:
	notes.append(text)


func Walkable(cell: Vector2i) -> bool:
	return not solid.has(cell)


func Check(ok: bool, message: String) -> void:
	if ok:
		passCount += 1
		print("  ok %s" % message)
	else:
		fail += 1
		print("  FAIL %s" % message)
