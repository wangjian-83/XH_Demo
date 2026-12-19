extends SceneTree

const BATTLE := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")
const BOARD := preload("res://Assets/Scripts/Battle/BattleBoardLogic.gd")
const VIEW := preload("res://Assets/Scripts/Battle/BattleViewLogic.gd")

func _initialize() -> void:
	RunProbe.call_deferred()

func RunProbe() -> void:
	var battle := BATTLE.new()
	battle.Setup(
		[{"uid": "player1"}, {"uid": "player2", "sizeW": 2, "sizeH": 2}],
		[{"uid": "enemy1"}, {"uid": "enemy2", "sizeW": 2, "sizeH": 2}], {})
	var ok := true
	for uid in ["player1", "player2", "enemy1", "enemy2"]:
		var unit: Dictionary = battle.ByUid[uid]
		var pos: Vector2i = unit["pos"]
		var footprint: Vector2i = battle.UnitSize(unit)
		var center := BOARD.BlockCenter(pos, footprint, Vector2.ZERO, 100.0, 50.0)
		var player: bool = uid.begins_with("player")
		var correct: bool = center.x > 0 and int(unit["facing"]) == -1 if player else center.x < 0 and int(unit["facing"]) == 1
		if not correct:
			push_error("Unexpected formation for %s at %s" % [uid, center])
			ok = false
	var allyColor: Color = VIEW.SideNameColor("blue")
	var enemyColor: Color = VIEW.SideNameColor("red")
	if allyColor.g <= allyColor.r or enemyColor.r <= enemyColor.g:
		push_error("Unexpected faction name colors")
		ok = false
	for path in ["res://Assets/Scripts/Battle/BattleUnitToken.gd", "res://Assets/Scripts/Battle/TacticsView.gd"]:
		if load(path) == null:
			push_error("Unable to load %s" % path)
			ok = false
	print("Battle formation and name colors: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
