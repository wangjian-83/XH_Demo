extends SceneTree

const GROWTH_PATH := "res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd"

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	Run()


func Run() -> void:
	Check(FileAccess.file_exists(GROWTH_PATH), "敌方成长容器文件存在")
	if not FileAccess.file_exists(GROWTH_PATH):
		Finish()
		return
	var _script := load(GROWTH_PATH)
	var _growth = _script.new()
	Check(_growth.has_method("ApplyReward"), "成长容器提供奖励入口")
	if not _growth.has_method("ApplyReward"):
		Finish()
		return
	_growth.Setup(true)
	Check(bool(_growth.call("IsEnabled")), "成长开关可开启")
	var _applied: Dictionary = _growth.call("ApplyReward", "heroTeam", {
		"exp": 40, "gold": 12,
	}, [{"worldMemberId": "heroTeam1", "level": 1}])
	Check(bool(_applied.get("ok", false)), "归属奖励写入敌方容器")
	var _row: Dictionary = _growth.call("TeamGrowth", "heroTeam")
	Check(int(_row.get("level", 0)) == 2 and int(_row.get("exp", 0)) == 0,
		"经验按现有纯规则升级")
	Check(int(_row.get("gold", 0)) == 12, "敌方金币独立存储")
	# 装备实例依赖 DataMgr 解析物品定义，纯逻辑探针没有数据表；成员级装备实例与穿戴
	# 由 tests/EnemyEquipProbe.tscn 覆盖，这里只确认成员容器已按 world_member_id 建好。
	var _members: Dictionary = _row.get("members", {})
	Check(_members.has("heroTeam1"), "敌方成员按 world_member_id 建档")
	_growth.Setup(false)
	var _disabled: Dictionary = _growth.call("ApplyReward", "otherTeam", {"exp": 40, "gold": 5},
		[{"worldMemberId": "otherTeam1", "level": 1}])
	Check(not bool(_disabled.get("ok", true)), "关闭时不产生成长")
	Check((_growth.call("TeamGrowth", "otherTeam") as Dictionary).is_empty(),
		"关闭时不创建成长数据")
	_growth.Clear()
	Check((_growth.call("TeamGrowth", "heroTeam") as Dictionary).is_empty(), "清图丢弃全部敌方成长")
	Finish()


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
	quit(0 if fail == 0 else 1)
