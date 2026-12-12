extends SceneTree

## 世界队伍账本冒烟：单怪默认一队、team_id 多成员、挪格、移除、换队长、NPC 中立。
## 只跑数据，不碰真地图/节点/战斗。
##
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/TeamLedgerProbe.gd

const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldTeamLedger.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	Run()


func Run() -> void:
	var _store = STORE_SCRIPT.new()
	var _objects: Array = [
		{"id": "a", "type": "monster", "x": 1, "y": 1, "enemyId": "e1", "name": "A", "level": 2},
		{"id": "b", "type": "monster", "x": 2, "y": 1, "enemyId": "e1", "name": "B", "level": 2, "teamId": "a"},
		{"id": "c", "type": "monster", "x": 3, "y": 1, "enemyId": "e2", "name": "C", "level": 1},
		{"id": "n", "type": "npc", "x": 4, "y": 1, "name": "N"},
	]
	_store.LoadFrom(_objects)
	var _ledger = LEDGER_SCRIPT.new()
	_ledger.Setup(_store)

	# 单怪默认一队
	Check(_ledger.TeamOf("c") == "c", "单怪：team_id 缺省 = 自己 id")
	Check(_ledger.MemberCount("c") == 1, "单怪：成员数 1")
	Check(_ledger.Team("c").get("leaderId", "") == "c", "单怪：自己当队长")
	# team_id 多成员
	Check(_ledger.TeamOf("a") == "a" and _ledger.TeamOf("b") == "a",
		"多成员：a/b 同队")
	Check(_ledger.MemberCount("a") == 2, "多成员：成员数 2")
	Check(_ledger.LeaderCell("a") == Vector2i(1, 1), "多成员：队长格 a")
	Check(_ledger.Team("a").get("kind", "") == "enemy", "怪队 kind=enemy")
	# NPC 中立
	Check(_ledger.Team("n").get("kind", "") == "neutral", "NPC kind=neutral")
	# 挪格
	_store.MoveNpc(_objects[1], Vector2i(2, 1), Vector2i(5, 1))
	var _teamA: Dictionary = _ledger.Team("a")
	var _membersA: Dictionary = _teamA.get("members", {})
	var _memberB: Dictionary = _membersA.get("b", {})
	Check(_memberB.get("cell", Vector2i(-1, -1)) == Vector2i(5, 1),
		"挪格：成员格跟着更新")
	# 显式队长
	var _d := {"id": "d", "type": "monster", "x": 6, "y": 1, "enemyId": "e1",
		"name": "D", "level": 2, "teamId": "a", "teamLeader": true}
	Check(_store.Add(_d), "add d")
	Check(_ledger.MemberCount("a") == 3, "多成员：d 加入后 3 人")
	Check(_ledger.Team("a").get("leaderId", "") == "d", "显式队长：d 接任")
	Check(_ledger.LeaderCell("a") == Vector2i(6, 1), "显式队长：代表格跟 d")
	# 移除普通成员 → 队长不变
	_store.RemoveAt(Vector2i(1, 1))
	Check(_ledger.TeamOf("a") == "", "移除：a 不再属于任何队")
	Check(_ledger.MemberCount("a") == 2, "移除普通成员：剩 2 人")
	Check(_ledger.Team("a").get("leaderId", "") == "d", "移除普通成员：队长不变")
	# 移除队长 → 换队长
	_store.RemoveAt(Vector2i(6, 1))
	Check(_ledger.MemberCount("a") == 1, "移除队长：剩 1 人")
	Check(_ledger.Team("a").get("leaderId", "") == "b", "移除队长：b 接任")
	# 移除到空队
	_store.RemoveAt(Vector2i(5, 1))
	Check(_ledger.Team("a").is_empty(), "移除：空队销毁")
	Check(not _ledger.IsAlive("a"), "移除：空队不活")
	# 显式 team_kind
	var _e := {"id": "e", "type": "monster", "x": 7, "y": 1, "enemyId": "e3",
		"name": "E", "level": 5, "teamId": "e", "teamKind": "elite"}
	Check(_store.Add(_e), "add e")
	Check(_ledger.Team("e").get("kind", "") == "elite", "显式 team_kind=elite")
	# 非单位不登记
	var _rock := {"id": "rock", "type": "rock", "x": 8, "y": 1}
	Check(_store.Add(_rock), "add rock")
	Check(_ledger.TeamOf("rock") == "", "非移动单位不登记")
	# 最近敌对队伍：排除自己/中立，距离相同按 team_id 排序。
	var _nearStore = STORE_SCRIPT.new()
	_nearStore.LoadFrom([
		{"id": "self", "type": "monster", "x": 0, "y": 0, "enemyId": "e1", "teamId": "self"},
		{"id": "neutral", "type": "npc", "x": 1, "y": 0, "teamId": "neutral"},
		{"id": "nearB", "type": "monster", "x": 2, "y": 0, "enemyId": "e1", "teamId": "bTeam"},
		{"id": "nearA", "type": "monster", "x": 2, "y": 0, "enemyId": "e1", "teamId": "aTeam"},
		{"id": "far", "type": "monster", "x": 5, "y": 0, "enemyId": "e1", "teamId": "farTeam"},
	])
	var _nearLedger = LEDGER_SCRIPT.new()
	_nearLedger.Setup(_nearStore)
	Check(_nearLedger.has_method("NearestHostileTeam"), "账本提供最近敌对队伍查询")
	if _nearLedger.has_method("NearestHostileTeam"):
		Check(str(_nearLedger.call("NearestHostileTeam", Vector2i(0, 0), "self")) == "aTeam",
			"最近敌对队伍排除自身/中立并按 id 破平局")
		Check(str(_nearLedger.call("NearestHostileTeam", Vector2i(4, 0), "self")) == "farTeam",
			"最近敌对队伍随查询位置变化")
	# clear
	_ledger.Clear()
	Check(_ledger.TeamOf("c") == "" and _ledger.TeamIds().is_empty(), "clear：清空")
	Finish()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d passed, %d failed)" % [passCount, fail])
		quit(1)
