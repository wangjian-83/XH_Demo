extends Node

## 敌方装备探针（十四节第四步验收）：
##  1) 掉落展开成真实装备实例（uid/slot/stats/affixes/skill_ids/mods），直接上身。
##  2) 自动穿最优：优先空槽，装备少的成员；同槽更好才替换，旧件丢弃（敌人没有背包）。
##  3) 成员装备互不串槽；decorate_units 只带已穿戴；MetaService.build_enemy 应用属性与附带技能。
##  4) 非装备掉落直接丢弃；成长关闭不写入；clear 清空；玩家存档/背包零变化。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EnemyEquipProbe.tscn

const GROWTH := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _meta = Kernel.GetService("meta")
	var _data = Kernel.GetService("data")
	if _meta == null or _data == null:
		Check(false, "data/meta 服务存在")
		Finish()
		return
	ProbeRewards(_meta, _data)
	Finish()


func ProbeRewards(meta, data) -> void:
	var _playerMetaBefore := JSON.stringify((Kernel.Saves.Data.get("meta", {}) as Dictionary))
	var _playerItemsBefore: int = data.AllStacks().size()
	var _growth = GROWTH.new()
	_growth.Setup(true, true)
	var _members := [
		{"worldMemberId": "m1", "level": 3},
		{"worldMemberId": "m2", "level": 3},
	]
	var _rewards := {"exp": 0, "gold": 0, "lootLists": [
		[{"id": "青锋剑", "weight": 1}],
		[{"id": "铁盔", "weight": 1}],
		[{"id": "青锋剑", "weight": 1}],
	]}
	var _applied: Dictionary = _growth.ApplyReward("teamA", _rewards, _members)
	Check(bool(_applied.get("ok", false)), "成长开启：结算成功")
	var _row: Dictionary = _growth.TeamGrowth("teamA")
	var _teamMembers: Dictionary = _row.get("members", {})
	Check(_teamMembers.size() == 2, "两名成员都有成长记录")
	var _m1: Dictionary = _teamMembers.get("m1", {})
	var _m2: Dictionary = _teamMembers.get("m2", {})
	Check(not _m1.has("items") and not _m2.has("items")
		and not _m1.has("equipment") and not _m2.has("equipment"),
		"敌人没有背包：成员只有穿戴槽")
	var _m1Equipped: Dictionary = _m1.get("equipped", {})
	var _m2Equipped: Dictionary = _m2.get("equipped", {})
	Check(_m1Equipped.size() == 1 and _m2Equipped.size() == 2,
		"自动分配：先填空槽（m1=%d / m2=%d）" % [_m1Equipped.size(), _m2Equipped.size()])
	var _m1Weapon: Dictionary = _m1Equipped.get("weapon", {})
	var _m2Weapon: Dictionary = _m2Equipped.get("weapon", {})
	Check(str(_m1Weapon.get("uid", "")) != str(_m2Weapon.get("uid", "")),
		"两名成员武器槽互不串")
	Check(not _m1Weapon.is_empty(), "实例直接挂在穿戴槽里")
	Check(_m1Weapon.has("uid") and _m1Weapon.has("slot") and _m1Weapon.has("stats")
		and _m1Weapon.has("affixes") and _m1Weapon.has("skillIds") and _m1Weapon.has("mods"),
		"实例字段完整（含预解析 mods）")

	# 同槽反复掉：好就换（旧件直接丢），差就丢新件；穿戴数恒定，不积累备用件。
	var _keepNoPool := true
	var _improveOnly := true
	for _i in range(6):
		var _before := WeaponState(_growth, "teamA")
		_growth.ApplyReward("teamA", {"lootLists": [
			[{"id": "青锋剑", "weight": 1}],
		]}, _members)
		var _after := WeaponState(_growth, "teamA")
		for _mid in _before.keys():
			var _oldRow: Dictionary = _before[_mid]
			var _newRow: Dictionary = _after.get(_mid, {})
			if str(_oldRow.get("uid", "")) != str(_newRow.get("uid", "")) \
					and float(_newRow.get("score", 0.0)) <= float(_oldRow.get("score", 0.0)):
				_improveOnly = false
		if WornTotal(_growth, "teamA") != 3:
			_keepNoPool = false
		var _rowNow: Dictionary = _growth.TeamGrowth("teamA")
		for _mid in (_rowNow.get("members", {}) as Dictionary).keys():
			var _memberNow: Dictionary = (_rowNow.get("members", {}) as Dictionary)[_mid]
			if _memberNow.size() != 1 or _memberNow.has("equipment") or _memberNow.has("items"):
				_keepNoPool = false
	Check(_keepNoPool, "同槽反复掉：穿戴数恒为 3，无备用池/无背包")
	Check(_improveOnly, "同槽换装只在更好时发生（换上的分数必高于旧件）")

	# decorate_units 只带已穿戴，且等级按队伍行。
	var _units: Array = _growth.DecorateUnits("teamA", [
		{"worldMemberId": "m1", "enemyId": "白泽", "level": 1},
		{"worldMemberId": "m2", "enemyId": "白泽", "level": 1},
	])
	var _unit1: Dictionary = _units[0]
	var _equippedList: Array = _unit1.get("equipped", [])
	Check(int(_unit1.get("level", 0)) == 3, "decorate_units：等级按队伍行")
	Check(_equippedList.size() == 1, "decorate_units：只带已穿戴（%d）" % _equippedList.size())

	# 属性进战斗：同一敌人带装备后攻击更高，附带技能出现。
	var _baseUnit: Dictionary = meta.BuildEnemy("白泽", 3, "base", [])
	var _armedUnit: Dictionary = meta.BuildEnemy("白泽", 3, "armed", _equippedList)
	Check(float(_armedUnit.get("atk", 0.0)) > float(_baseUnit.get("atk", 0.0)),
		"战斗单位：装备属性生效（%.1f > %.1f）" % [
			float(_armedUnit.get("atk", 0.0)), float(_baseUnit.get("atk", 0.0))])
	Check(HasSkill(_armedUnit, "3"), "战斗单位：附带技能进技能列表")

	# 非装备掉落：直接丢弃，不留背包。
	var _rawApplied: Dictionary = _growth.ApplyReward("teamA", {"lootLists": [
		[{"id": "青锋剑粗胚", "weight": 1}],
	]}, _members)
	Check(bool(_rawApplied.get("ok", false)), "非装备掉落：结算成功")
	Check(WornTotal(_growth, "teamA") == 3, "非装备掉落：不改变穿戴")
	var _row3: Dictionary = _growth.TeamGrowth("teamA")
	var _cleanMembers := true
	for _mid in (_row3.get("members", {}) as Dictionary).keys():
		var _member3: Dictionary = (_row3.get("members", {}) as Dictionary)[_mid]
		if _member3.has("items") or _member3.has("equipment"):
			_cleanMembers = false
	Check(_cleanMembers, "非装备掉落：成员无 items/备用池字段")

	Check(_playerMetaBefore == JSON.stringify((Kernel.Saves.Data.get("meta", {}) as Dictionary)),
		"玩家存档零变化")
	Check(data.AllStacks().size() == _playerItemsBefore, "玩家背包零变化")

	_growth.clear()
	Check(_growth.TeamGrowth("teamA").is_empty(), "clear 清空")

	var _disabled = GROWTH.new()
	_disabled.Setup(false, true)
	var _blocked: Dictionary = _disabled.ApplyReward("teamX", {"lootLists": [
		[{"id": "青锋剑", "weight": 1}],
	]}, _members)
	Check(not bool(_blocked.get("ok", true)), "成长关闭：不写入")


func WeaponState(growth, teamId: String) -> Dictionary:
	var _row: Dictionary = growth.TeamGrowth(teamId)
	var _out := {}
	for _mid in (_row.get("members", {}) as Dictionary).keys():
		var _member: Dictionary = (_row.get("members", {}) as Dictionary)[_mid]
		var _equipped: Dictionary = _member.get("equipped", {})
		var _weapon: Dictionary = _equipped.get("weapon", {}) if _equipped.get("weapon") is Dictionary else {}
		_out[str(_mid)] = {"uid": str(_weapon.get("uid", "")), "score": float(growth.call("Score", _weapon))}
	return _out


func WornTotal(growth, teamId: String) -> int:
	var _row: Dictionary = growth.TeamGrowth(teamId)
	var _total := 0
	for _mid in (_row.get("members", {}) as Dictionary).keys():
		_total += ((_row.get("members", {}) as Dictionary)[_mid] as Dictionary).get("equipped", {}).size()
	return _total


func HasSkill(unit: Dictionary, skillId: String) -> bool:
	for _raw in unit.get("skills", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == skillId:
			return true
	return false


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
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
