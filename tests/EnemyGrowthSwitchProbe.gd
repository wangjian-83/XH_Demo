extends Node

## 敌方经验开关探针（十四节第三步验收）：
##  1) 地图编辑器保存参数时保留 options 里其它键（growth_enabled 不再被覆盖丢失）。
##  2) 地图文档能读回 enemy_exp_enabled / growth_enabled。
##  3) 敌方成长开关：经验开关关闭时经验不涨、金币照涨；总开关关闭时整块不增长。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EnemyGrowthSwitchProbe.tscn

const EDITOR_SCENE := preload("res://Addons/RandomMapEditor/MapEditorPanel.tscn")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const GROWTH := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")

const TEMP_MAP := "user://mapDocProbe.json"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await ProbeEditorMerge()
	ProbeMapDocument()
	ProbeGrowthSwitch()
	Finish()


func ProbeEditorMerge() -> void:
	var _panel: Control = EDITOR_SCENE.instantiate()
	add_child(_panel)
	var _deadline := Time.get_ticks_msec() + 30000
	while (_panel.get("map") as Dictionary).is_empty() and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	var _map: Dictionary = _panel.get("map")
	if _map.is_empty():
		Check(false, "编辑器：世界地图已载入")
		_panel.queue_free()
		return
	var _options: Dictionary = _map.get("options", {})
	_options["growthEnabled"] = false
	_map["options"] = _options
	_map["enemyExpEnabled"] = true
	_panel.get_node("%EnemyExpCheck").set_pressed_no_signal(false)
	_panel.call("ApplyParamsToMap")
	var _savedOptions: Dictionary = (_panel.get("map") as Dictionary).get("options", {})
	Check(_savedOptions.get("growthEnabled") == false, "编辑器：保存后 growth_enabled 不丢")
	Check((_panel.get("map") as Dictionary).get("enemyExpEnabled") == false, "编辑器：复选框写入 enemy_exp_enabled")
	Check(_savedOptions.has("water") and _savedOptions.has("showWeatherDebug"), "编辑器：原有参数照常写入")
	_panel.queue_free()
	await get_tree().process_frame


func ProbeMapDocument() -> void:
	var _data := {
		"id": "probeMap",
		"width": 32,
		"height": 32,
		"options": {"water": 0.1, "growthEnabled": false},
		"enemyExpEnabled": false,
		"tiles": [],
	}
	var _file := FileAccess.open(TEMP_MAP, FileAccess.WRITE)
	if _file == null:
		Check(false, "地图文档：临时文件可写")
		return
	_file.store_string(JSON.stringify(_data))
	_file.close()
	var _doc = MAP_DOC.new()
	var _opened: bool = _doc.OpenMap(TEMP_MAP)
	Check(_opened, "地图文档：读取成功")
	Check(_doc.GrowthEnabled == false, "地图文档：growth_enabled 读回 false")
	Check(_doc.EnemyExpEnabled == false, "地图文档：enemy_exp_enabled 读回 false")
	var _options: Dictionary = _doc.Options()
	Check(_options.get("enemyExpEnabled") == false, "地图文档：options 带敌方经验开关")
	Check(_options.get("growthEnabled") == false, "地图文档：options 带成长总开关")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_MAP))


func ProbeGrowthSwitch() -> void:
	var _growth = GROWTH.new()
	_growth.Setup(true, false)
	Check(_growth.IsEnabled() and not _growth.IsExpEnabled(), "成长开关：总开/经验关")
	var _row: Dictionary = _growth.ApplyReward("teamA", {"exp": 10, "gold": 5}, [{"worldMemberId": "m1", "level": 1}])
	Check(bool(_row.get("ok", false)), "经验关：奖励仍可写入")
	var _state: Dictionary = _growth.TeamGrowth("teamA")
	Check(int(_state.get("level", 0)) == 1 and int(_state.get("exp", 0)) == 0, "经验关：经验不增长")
	Check(int(_state.get("gold", 0)) == 5, "经验关：金币照涨")

	_growth.Setup(true, true)
	_growth.ApplyReward("teamB", {"exp": 10, "gold": 0}, [{"worldMemberId": "m1", "level": 1}])
	var _grown: Dictionary = _growth.TeamGrowth("teamB")
	Check(int(_grown.get("exp", 0)) == 10, "经验开：经验正常增长")

	_growth.Setup(false, true)
	var _blocked: Dictionary = _growth.ApplyReward("teamC", {"exp": 10, "gold": 5}, [{"worldMemberId": "m1", "level": 1}])
	Check(not bool(_blocked.get("ok", true)), "总关：奖励被拒")
	Check(_growth.TeamGrowth("teamC").is_empty(), "总关：不产生成长数据")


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
