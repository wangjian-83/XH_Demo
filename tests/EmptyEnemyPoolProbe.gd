extends Node

const EMPTY_ENEMY_POOL_JOB := preload("res://tests/EmptyEnemyPoolJob.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _job := EMPTY_ENEMY_POOL_JOB.new({
		"width": 64, "height": 64, "players": 1, "seed": 20261129,
		"water": 0.0, "rock": 0.0, "forest": 0.0, "sea": 0.0,
		"contentMode": "random", "monsterBase": 2,
	})
	while not bool(_job.Done):
		_job.Step()
	var _monsters: Array = []
	var _unidentified := 0
	for _raw in _job.Map.get("objects", []):
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("type", "")) != "monster":
			continue
		_monsters.append(_raw)
		if str((_raw as Dictionary).get("enemyId", "")).is_empty():
			_unidentified += 1
	Check(_monsters.is_empty(), "空敌人池不落公式怪（实际 %d）" % _monsters.size())
	Check(_unidentified == 0, "地图不存在无 enemy_id 怪物（实际 %d）" % _unidentified)
	Finish()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[EMPTY_ENEMY_POOL] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
