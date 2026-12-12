extends Node

## 随机地图组编辑器探针：可配置怪物队伍本场出战人数下限/上限并写回组数据。

const PANEL_SCENE := preload("res://Addons/RandomMapEditor/MapEditorPanel.tscn")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _panel = PANEL_SCENE.instantiate()
	add_child(_panel)
	await get_tree().process_frame
	Check(_panel.get("groupBattleMin") != null and _panel.get("groupBattleMax") != null,
		"组编辑器提供出战人数上下限")
	Check(_panel.get("groupBattleMin") != null and _panel.get("groupBattleMax") != null,
		"随机地图面板提供随机怪每队人数上下限")
	if _panel.get("groupBattleMin") != null and _panel.get("groupBattleMax") != null:
		_panel.set("map", {"options": {}})
		_panel.get("groupBattleMin").value = 3
		_panel.get("groupBattleMax").value = 5
		_panel.call("ApplyParamsToMap")
		var _map: Dictionary = _panel.get("map")
		Check(int(_map.get("monsterTeamMin", 0)) == 3 and int(_map.get("monsterTeamMax", 0)) == 5,
			"编辑器把随机怪队伍人数写回地图")
	if _panel.get("groupBattleMin") != null and _panel.get("groupBattleMax") != null:
		_panel.call("ApplyGroups", [{"id": "grp_probe", "name": "探针", "elements": [
			{"kind": "monster", "enemy": "白泽"}, {"kind": "monster", "enemy": "白泽"},
			{"kind": "monster", "enemy": "白泽"}, {"kind": "monster", "enemy": "白泽"},
		], "battleCountMin": 2, "battleCountMax": 4}])
		Check(int(_panel.get("groupBattleMin").value) == 2 and int(_panel.get("groupBattleMax").value) == 4,
			"编辑器回读人数区间")
		_panel.get("groupBattleMin").value = 3
		_panel.get("groupBattleMax").value = 5
		_panel.call("SyncGroupBattleSize")
		var _def: Dictionary = _panel.call("GroupDef", "grp_probe")
		Check(int(_def.get("battleCountMin", 0)) == 3 and int(_def.get("battleCountMax", 0)) == 5,
			"编辑器修改写回组配置")
	_panel.queue_free()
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
