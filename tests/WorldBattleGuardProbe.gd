extends Node

## 单机战斗保护探针：进战冻结世界节点；AI 无头战斗按队伍互斥。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldBattleGuardProbe.tscn

const WORLD_VIEW_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldView.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _world = WORLD_VIEW_SCRIPT.new()
	var _scene := Control.new()
	var _other := CanvasLayer.new()
	var _ui := CanvasLayer.new()
	_world.set("SceneCenter", _scene)
	_world.set("OtherCenter", _other)
	_world.set("UiCenter", _ui)
	_world.add_child(_scene)
	_world.add_child(_other)
	_world.add_child(_ui)
	Check(_world.has_method("SetWorldFrozen"), "世界视图提供冻结开关")
	if _world.has_method("SetWorldFrozen"):
		_world.SetWorldFrozen(true)
		Check(_world.get("worldFrozen") == true, "玩家进战后世界逻辑冻结")
		Check(_scene.process_mode == Node.PROCESS_MODE_DISABLED and _other.process_mode == Node.PROCESS_MODE_DISABLED,
			"地图与天气层停止处理")
		Check(_world.process_mode == Node.PROCESS_MODE_INHERIT, "战斗界面所在根节点不冻结")
		_world.SetWorldFrozen(false)
		Check(_world.get("worldFrozen") != true and _scene.process_mode == Node.PROCESS_MODE_INHERIT,
			"战斗结束后世界恢复处理")
	_world.free()

	var _battleScript := load("res://Assets/Scripts/Battle/BattleService.gd")
	Check(_battleScript.has_method("LockHeadlessTeams"), "无头战斗提供队伍锁")
	if _battleScript.has_method("LockHeadlessTeams"):
		_battleScript.call("UnlockHeadlessTeams", "teamA", "teamB")
		Check(bool(_battleScript.call("LockHeadlessTeams", "teamA", "teamB")), "首支队伍可以锁住战斗")
		Check(not bool(_battleScript.call("LockHeadlessTeams", "teamA", "teamC")),
			"同一队伍不能同时开另一场无头战斗")
		Check(not bool(_battleScript.call("LockHeadlessTeams", "teamD", "teamB")),
			"守方队伍也不能重复开战")
		Check(bool(_battleScript.call("LockHeadlessTeams", "teamC", "teamD")), "无关队伍可以并行")
		_battleScript.call("UnlockHeadlessTeams", "teamA", "teamB")
		_battleScript.call("UnlockHeadlessTeams", "teamC", "teamD")
		Check(bool(_battleScript.call("LockHeadlessTeams", "teamA", "teamC")), "战斗结束后释放队伍锁")
		_battleScript.call("UnlockHeadlessTeams", "teamA", "teamC")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
