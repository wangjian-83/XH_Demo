extends Node

## 挖宝透视视图件自测：fake host + fake 光晕层 + fake 账本，
## 证明透视开关/英雄格/半径/账本版本四个触发条件与"没变不刷"的差量都只走注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldDigModuleProbe.tscn

const WORLD_DIG_VIEW := preload("res://Assets/Scripts/Adventure/WorldDigView.gd")

var passCount := 0
var fail := 0


class GlowSpy:
	var setupArgs: Array = []
	var goods: Dictionary = {}
	var revealOn := false
	var setupCalls := 0
	var goodsCalls := 0
	var revealCalls := 0

	func Setup(tile: Vector2, mapH: int) -> void:
		setupArgs = [tile, mapH]
		setupCalls += 1

	func SetGoods(cells: Dictionary) -> void:
		goods = cells
		goodsCalls += 1

	func SetReveal(on: bool) -> void:
		revealOn = on
		revealCalls += 1


class LedgerSpy:
	var Version := 1
	var cells: Dictionary = {}

	func GoodsWithin(center: Vector2i, radius: int) -> Dictionary:
		var _out: Dictionary = {}
		var _limit := float(radius * radius)
		for _rawCell in cells.keys():
			var _cell: Vector2i = _rawCell
			if Vector2(_cell - center).length_squared() <= _limit:
				_out[_cell] = true
		return _out

	func GoodsAt(cell: Vector2i) -> Dictionary:
		return cells.get(cell, {})


class SimSpy:
	var ledger: LedgerSpy = null
	var radius := 3.0

	func DigLedger() -> LedgerSpy:
		return ledger

	func RevealRadius() -> float:
		return radius


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestTickAndDiff()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func NewModule(state: Dictionary):
	var _dig = WORLD_DIG_VIEW.new()
	_dig.name = "DigProbe"
	add_child(_dig)
	_dig.Setup({
		"digGlow": func() -> Variant: return state.get("glow"),
		"sim": func() -> Variant: return state.get("sim"),
		"heroCell": func() -> Vector2i: return state.get("hero", Vector2i.ZERO),
		"tile": func() -> Vector2: return Vector2(176.0, 88.0),
		"mapH": func() -> int: return 64,
		"hasRevealBuff": func() -> bool: return bool(state.get("reveal", false)),
	})
	return _dig


func TestTickAndDiff() -> void:
	var _glow := GlowSpy.new()
	var _ledger := LedgerSpy.new()
	_ledger.cells = {
		Vector2i(10, 10): {"type": "ore", "level": 2, "glowColor": "ffcc00", "hits": 2},
		Vector2i(12, 10): {"type": "gem", "level": 1, "glowColor": "66ccff", "hits": 1},
		Vector2i(15, 9): {"type": "ore", "level": 1, "glowColor": "ffffff", "hits": 1},
	}
	var _sim := SimSpy.new()
	_sim.ledger = _ledger
	var _state := {"glow": _glow, "sim": _sim, "hero": Vector2i(10, 10), "reveal": false}
	var _dig = NewModule(_state)

	_dig.Tick()
	Check(_glow.revealCalls == 1 and _glow.revealOn == false,
		"没透视：第一拍就把光晕层关掉")
	Check(_glow.setupCalls == 0 and _glow.goodsCalls == 0,
		"没透视：不建光晕层、不灌货格")

	_dig.Tick()
	Check(_glow.revealCalls == 1, "状态没变：第二拍不再调光晕层（差量）")

	_state["reveal"] = true
	_dig.Tick()
	Check(_glow.setupCalls == 1 and _glow.setupArgs == [Vector2(176.0, 88.0), 64],
		"开透视：懒建光晕层一次，地图格参数走注入")
	Check(_glow.goods.size() == 2
		and _glow.goods.has(Vector2i(10, 10)) and _glow.goods.has(Vector2i(12, 10)),
		"开透视：只灌半径 3 内的有货格（远处不亮）")
	var _first: Dictionary = _glow.goods.get(Vector2i(10, 10), {})
	Check(str(_first.get("type", "")) == "ore" and int(_first.get("level", 0)) == 2
		and str(_first.get("glowColor", "")) == "ffcc00",
		"货格颜色与等级来自账本行")

	_dig.Tick()
	Check(_glow.goodsCalls == 1 and _glow.setupCalls == 1,
		"开着透视但状态没变：不重复刷新")

	_state["hero"] = Vector2i(12, 10)
	_dig.Tick()
	Check(_glow.goods.size() == 2 and _glow.goods.has(Vector2i(12, 10)),
		"英雄换格：光晕范围跟着换")
	_ledger.Version += 1
	_dig.Tick()
	Check(_glow.goodsCalls == 3, "账本版本变化：重刷一次")
	_sim.radius = 8.0
	_dig.Tick()
	Check(_glow.goods.size() == 3 and _glow.goods.has(Vector2i(15, 9)),
		"半径变化：范围放大到 8")

	_state["reveal"] = false
	_dig.Tick()
	Check(_glow.revealOn == false, "关透视：隐藏光晕层")
	var _frozenGoods: int = _glow.goodsCalls
	_dig.Tick()
	Check(_glow.goodsCalls == _frozenGoods, "关透视后状态没变：不再重建节点")

	_dig.Tick(true)
	Check(_glow.revealCalls >= 5, "refresh_force：即使状态没变也刷新一次")

	_state["sim"] = null
	_dig.Tick()
	Check(true, "sim 为空：一拍安全返回")

	_state["sim"] = _sim
	_state["glow"] = null
	_dig.Tick()
	Check(true, "光晕层为空：一拍安全返回")

	_dig.queue_free()
