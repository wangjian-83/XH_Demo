extends Node

## 战斗桥模块自测：fake host + fake NPC，证明进出战斗只靠注入（冻结/显示/目睹）。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldBattleModuleProbe.tscn

const WORLD_BATTLE_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")

var passCount := 0
var fail := 0


class NpcSpy:
	var witnessed := 0

	func NpcWitnessBattle() -> void:
		witnessed += 1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestBattleBrackets()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func TestBattleBrackets() -> void:
	var _state := {"BattleActive": false, "frozen": []}
	var _npc := NpcSpy.new()
	var _sceneCenter := Control.new()
	var _otherCenter := Control.new()
	var _uiCenter := Control.new()
	add_child(_sceneCenter)
	add_child(_otherCenter)
	add_child(_uiCenter)
	var _battle = WORLD_BATTLE_BRIDGE.new()
	_battle.name = "BattleProbe"
	add_child(_battle)
	_battle.Setup({
		"refs": {"npc": func() -> Variant: return _npc},
		"fnSetWorldFrozen": func(frozen: bool) -> void: _state["frozen"].append(frozen),
		"get__BattleActive": func() -> Variant: return _state.get("BattleActive", false),
		"set__BattleActive": func(value: Variant) -> void: _state["BattleActive"] = value,
		"get__sim": func() -> Variant: return null,
		"set__sim": func(_value: Variant) -> void: pass,
		"getSceneCenter": func() -> Variant: return _sceneCenter,
		"getOtherCenter": func() -> Variant: return _otherCenter,
		"getUiCenter": func() -> Variant: return _uiCenter,
	})
	_battle.call("OnBattleStarted")
	Check(_battle.BattleActive == true, "开战 → 战斗态置真（归模块）")
	Check((_state.get("frozen", []) as Array).has(true), "开战 → 世界冻结一次")
	Check(_npc.witnessed == 1, "开战 → 通知 NPC 目睹")
	Check(not _sceneCenter.visible and not _uiCenter.visible, "开战 → 世界三中心隐藏")
	_battle.call("OnBattleFinished")
	Check(_battle.BattleActive == false, "战毕 → 战斗态置假")
	Check((_state.get("frozen", []) as Array).has(false), "战毕 → 世界解冻一次")
	Check(_sceneCenter.visible and _otherCenter.visible and _uiCenter.visible, "战毕 → 三中心恢复")
	_battle.queue_free()
	_sceneCenter.queue_free()
	_otherCenter.queue_free()
	_uiCenter.queue_free()
