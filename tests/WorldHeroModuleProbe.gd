extends Node

## 英雄视图模块自测：英雄状态（格/控制器/移动中/姓名/定身）归模块自己持有，
## host 只递依赖与动作；退树拆控制器。host 里故意塞一份"假英雄格/假移动中"，模块不应再经 host 读状态。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldHeroModuleProbe.tscn

const WORLD_HERO_VIEW := preload("res://Assets/Scripts/Adventure/WorldHeroView.gd")

var passCount := 0
var fail := 0


class ControllerSpy:
	var torn := 0

	func Teardown() -> void:
		torn += 1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStateOwned()
	TestTeardownController()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


## 假的旧 host：还带着已迁走的英雄状态键，模块必须无视它们、用自己的字段。
func Host(state: Dictionary) -> Dictionary:
	return {
		"get__hero_cell": func() -> Variant: return Vector2i(5, 6),
		"set__hero_cell": func(value: Variant) -> void: state["heroCell"] = value,
		"get__moving": func() -> Variant: return true,
		"set__moving": func(value: Variant) -> void: state["moving"] = value,
	}


func NewModule(state: Dictionary):
	var _hero = WORLD_HERO_VIEW.new()
	_hero.name = "HeroProbe"
	add_child(_hero)
	_hero.Setup(Host(state))
	return _hero


func TestStateOwned() -> void:
	var _state := {}
	var _hero = NewModule(_state)
	Check(_hero.HeroCell == Vector2i.ZERO, "初始英雄格为 (0,0)，不读 host 假值")
	Check(_hero.moving == false, "初始未在移动，不读 host 假值")
	Check(_hero.HeroName == "领主", "初始姓名是领主")
	Check(_hero.HeroStunUntilMinute == 0 and _hero.HeroStunTint == Color.WHITE, "初始无定身")
	Check(_hero.HeroDef.is_empty() and _hero.leaderId == "", "初始无英雄数据与主角 id")
	_hero.HeroCell = Vector2i(3, 4)
	_hero.moving = true
	Check(_state.is_empty(), "写模块状态不回 host")
	_hero.queue_free()


func TestTeardownController() -> void:
	var _spy := ControllerSpy.new()
	var _hero = NewModule({})
	_hero.HeroController = _spy
	_hero.Teardown()
	Check(_spy.torn == 1, "teardown 拆控制器（一次）")
	Check(_hero.HeroController == null, "teardown 置空控制器")
	_hero.queue_free()
	# 没有控制器时收尾同样安全。
	var _hero2 = NewModule({})
	_hero2.Teardown()
	Check(true, "无控制器时 teardown 安全")
	_hero2.queue_free()
