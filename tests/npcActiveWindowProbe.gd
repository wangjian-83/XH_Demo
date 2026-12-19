extends Node

const windowScript := preload("res://Assets/Scripts/Adventure/NpcActiveWindow.gd")
const ledgerScript := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")
const worldLogic := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const npcViewScript := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

class testControl extends RefCounted:
	var ticks := 0
	var cell := Vector2i.ZERO

	func Tick(_delta: float) -> void:
		ticks += 1

	func Position() -> Vector2:
		return Vector2.ZERO

	func IsMoving() -> bool:
		return false

	func CurrentCell() -> Vector2i:
		return cell

class testView extends "res://Assets/Scripts/Adventure/WorldNpcView.gd":
	func TickNpcAI(unit: Dictionary, _delta: float) -> void:
		unit["decisions"] = int(unit.get("decisions", 0)) + 1

	func SortNpcZ() -> void:
		pass

var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)


func _ready() -> void:
	var window = windowScript.new()
	check(worldLogic.activeWindowRadius({"worldActiveWindowBlocks": 2}) == 2, "共享配置可调整窗口")
	check(worldLogic.activeWindowRadius({"worldActiveWindowBlocks": -1}) == 0, "窗口半径不能为负")
	check(worldLogic.activeWindowRadius({"worldActiveWindowBlocks": "invalid"}) == worldLogic.activeWindowBlocks,
		"无效配置回退默认值")
	window.setup(ledgerScript.ACTIVE_WINDOW)
	var nearUnit := {"cell": Vector2i(31, 31), "timer": 4.0}
	var edgeUnit := {"cell": Vector2i(63, 63)}
	var farUnit := {"cell": Vector2i(64, 64)}
	window.registerUnit("near", nearUnit)
	window.registerUnit("edge", edgeUnit)
	window.registerUnit("far", farUnit)
	check(window.activeUnits.is_empty(), "无玩家时不激活")
	window.refresh(Vector2i(31, 31))
	check(window.activeUnits.has("near") and window.activeUnits.has("edge"), "九宫格内激活")
	check(not window.activeUnits.has("far"), "窗口外不激活")
	check(window.unitsInRect(Rect2i(64, 64, 1, 1)).size() == 1, "渲染查询保留休眠单位")
	check(window.nearbyUnits(Vector2i(31, 31), 2.0).size() == 1, "邻近查询过滤距离")
	window.refresh(Vector2i(96, 96))
	check(not window.activeUnits.has("near") and window.activeUnits.has("far"), "移动窗口切换集合")
	check(is_equal_approx(float(nearUnit["timer"]), 4.0), "窗口外状态保留")
	window.refresh(Vector2i(31, 31))
	check(window.activeUnits.has("near"), "返回窗口恢复原单位")
	nearUnit["cell"] = Vector2i(96, 96)
	window.moveUnit("near", nearUnit["cell"])
	check(not window.activeUnits.has("near"), "单位跨块离窗立即停用")
	window.refresh(Vector2i(96, 96))
	check(window.activeUnits.has("near"), "跨块索引同步")
	window.removeUnit("near")
	check(not window.activeUnits.has("near"), "移除单位同步索引")
	window.refresh(Vector2i(-1, -1))
	check(window.activeUnits.is_empty(), "无效玩家位置清空活跃集合")
	check(npcViewScript != null, "NPC 视图可加载")
	var state := {"hero": Vector2i(1, 1)}
	var view := testView.new()
	add_child(view)
	view.Setup({"get__loaded": func(): return true,
		"get__hero_cell": func(): return state["hero"]})
	view.npcOcclusionTimer = 100.0
	view.npcActiveWindow.setup(ledgerScript.ACTIVE_WINDOW)
	var firstControl := testControl.new()
	var secondControl := testControl.new()
	secondControl.cell = Vector2i(96, 96)
	var firstToken := Control.new()
	var secondToken := Control.new()
	add_child(firstToken)
	add_child(secondToken)
	var first := {"obj": {"id": "first"}, "cell": firstControl.cell,
		"control": firstControl, "token": firstToken}
	var second := {"obj": {"id": "second"}, "cell": secondControl.cell,
		"control": secondControl, "token": secondToken}
	view.NpcUnits = {"first": first, "second": second}
	view.npcActiveWindow.registerUnit("first", first)
	view.npcActiveWindow.registerUnit("second", second)
	view.TickNpcUnits(0.1)
	check(firstControl.ticks == 1 and secondControl.ticks == 0, "视图只推进窗口内控制器")
	state["hero"] = Vector2i(96, 96)
	view.TickNpcUnits(0.1)
	check(firstControl.ticks == 1 and secondControl.ticks == 1, "移动后旧单位停用新单位启用")
	state["hero"] = Vector2i(1, 1)
	view.TickNpcUnits(0.1)
	check(firstControl.ticks == 2 and int(first["decisions"]) == 2, "回到窗口继续原单位")
	print("NPC_ACTIVE_WINDOW failures=", failures)
	get_tree().quit(1 if failures > 0 else 0)
