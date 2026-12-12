extends Node

## 临时探针：随机地图编辑器的"飞鸟"那一块面板——控件齐全、填的值能存、存了能读回来。
## 用法：Godot --headless --path . res://tests/BirdPanelProbe.tscn

const PANEL_SCENE := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	var _timer := get_tree().create_timer(120.0)
	_timer.timeout.connect(Finish)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE FAIL boot")
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(560.0, 900.0)
	add_child(_host)
	var _panel := (load(PANEL_SCENE) as PackedScene).instantiate()
	_host.add_child(_panel)
	# 面板 _ready 会去读 current.json 指向的那张图回灌控件；给它几帧。
	for _i in 12:
		await get_tree().process_frame

	var _names: Array = ["BirdWaveMin", "BirdWaveMax",
		"BirdGapMin", "BirdGapMax", "BirdRestMin", "BirdRestMax", "BirdActiveSpin",
		"BirdSpeedSpin", "BirdNightCheck", "BirdRainCheck", "BirdChaseOption",
		"BirdShapeStraight", "BirdShapeLongArc", "BirdShapeShortArc", "BirdShapeSCurve",
		"BirdShapeDoubleBend", "BirdShapeSwoop", "BirdShapeHop", "BirdShapeLoopSmall",
		"BirdShapeLoopBig", "BirdShapeSpiral"]
	var _missing := 0
	for _nodeName in _names:
		if _panel.get_node_or_null("%" + str(_nodeName)) == null:
			_missing += 1
			print("PROBE missing " + str(_nodeName))
	# 横线与标题是装饰节点，没挂唯一名，按路径查。
	for _decor in ["BirdSeparator", "BirdTitle", "BirdNote"]:
		if _panel.get_node_or_null("Scroll/Box/" + str(_decor)) == null:
			_missing += 1
			print("PROBE missing decor " + str(_decor))
	Check(_missing == 0, "controlsPresent", "缺 %d 个控件" % _missing)

	var _defaults: Dictionary = _panel.call("CollectBird")
	print("PROBE default " + Flat(_defaults))
	Check(int(_defaults.get("waveMin", 0)) == 1 and int(_defaults.get("waveMax", 0)) == 3,
		"defaultWave", "默认一波 1~3，实际 %s~%s"
		% [str(_defaults.get("waveMin")), str(_defaults.get("waveMax"))])
	Check(int(_defaults.get("maxActive", 0)) == 3, "defaultActive",
		"默认同屏 3，实际 %s" % str(_defaults.get("maxActive")))
	Check(int(_defaults.get("restMin", 0)) == 15 and int(_defaults.get("restMax", 0)) == 60,
		"defaultRest", "默认波间 15~60 秒")
	Check(float(_defaults.get("speed", 0.0)) == 1.0, "defaultSpeed",
		"默认鸟速 1.0，实际 %s" % str(_defaults.get("speed")))
	Check(bool(_defaults.get("nightSpawn", true)) == false, "defaultNight",
		"默认夜晚不刷鸟")
	Check(bool(_defaults.get("rainSpawn", false)) == true, "defaultRain",
		"默认雨天照刷")
	Check((_defaults.get("shapes", []) as Array).size() == 10, "defaultShapes",
		"默认勾满十条轨迹，实际 %d 条" % (_defaults.get("shapes", []) as Array).size())
	Check(str(_defaults.get("chase", "")) == "flee", "DEFAULTCHASE",
		"默认追鸟行为 flee，实际 %s" % str(_defaults.get("chase")))

	# 填一组非默认值：面板上能改的东西，改完必须原样存出来。
	(_panel.get_node("%BirdWaveMin") as SpinBox).value = 5.0
	(_panel.get_node("%BirdWaveMax") as SpinBox).value = 2.0
	(_panel.get_node("%BirdGapMin") as SpinBox).value = 0.7
	(_panel.get_node("%BirdGapMax") as SpinBox).value = 1.4
	(_panel.get_node("%BirdRestMin") as SpinBox).value = 20.0
	(_panel.get_node("%BirdRestMax") as SpinBox).value = 90.0
	(_panel.get_node("%BirdActiveSpin") as SpinBox).value = 6.0
	(_panel.get_node("%BirdSpeedSpin") as SpinBox).value = 1.35
	(_panel.get_node("%BirdNightCheck") as CheckBox).button_pressed = true
	(_panel.get_node("%BirdRainCheck") as CheckBox).button_pressed = false
	(_panel.get_node("%BirdShapeHop") as CheckBox).button_pressed = false
	(_panel.get_node("%BirdShapeSpiral") as CheckBox).button_pressed = false
	var _chase := _panel.get_node("%BirdChaseOption") as OptionButton
	_chase.selected = IndexOf(_chase, "vanish")
	var _edited: Dictionary = _panel.call("CollectBird")
	print("PROBE edited " + Flat(_edited))
	Check(int(_edited.get("waveMin", 0)) == 2 and int(_edited.get("waveMax", 0)) == 5,
		"rangeSwapped", "区间填反了要对调，实际 %s~%s"
		% [str(_edited.get("waveMin")), str(_edited.get("waveMax"))])
	Check(absf(float(_edited.get("gapMin", 0.0)) - 0.7) < 0.001
		and absf(float(_edited.get("gapMax", 0.0)) - 1.4) < 0.001, "gapSaved",
		"波内间隔没存对：%s~%s" % [str(_edited.get("gapMin")), str(_edited.get("gapMax"))])
	Check(bool(_edited.get("nightSpawn", false)) and not bool(_edited.get("rainSpawn", true)),
		"gatesSaved", "夜晚/雨天两个闸反了")
	Check(str(_edited.get("chase", "")) == "vanish", "chaseSaved",
		"追鸟档位没存成 vanish，实际 %s" % str(_edited.get("chase")))
	var _shapes: Array = _edited.get("shapes", [])
	Check(_shapes.size() == 8 and not _shapes.has("hop") and not _shapes.has("spiral"),
		"shapesSaved", "取消两条后应剩 8 条且不含 hop/spiral，实际 %s" % str(_shapes))

	# 整段进 world_events，且手感那一段不再有鸟速。
	var _we: Dictionary = _panel.call("CollectWorldEvents")
	Check(_we.get("bird", {}) is Dictionary and not (_we.get("bird", {}) as Dictionary).is_empty(),
		"birdInWorldEvents", "world_events 里没有 bird 这一段")
	var _tuning: Dictionary = _panel.call("CollectTuning")
	Check(not _tuning.has("birdSpeed"), "birdSpeedLeftTuning",
		"tuning 段还在写鸟速：%s" % Flat(_tuning))

	# 读回来：面板上的值再存一次必须一模一样。
	_panel.call("ApplyBird", _edited)
	var _again: Dictionary = _panel.call("CollectBird")
	Check(Flat(_again) == Flat(_edited), "roundTrip",
		"存→读→存 变了\n     存 %s\n     读 %s" % [Flat(_edited), Flat(_again)])
	Check(int((_panel.get_node("%BirdWaveMin") as SpinBox).value) == 2
		and not (_panel.get_node("%BirdShapeHop") as CheckBox).button_pressed,
		"widgetsReflected", "控件没跟着回读的值走")

	# 空段（改动之前存的图）不许把控件清空：保持面板自带的显示值。
	_panel.call("ApplyBird", {})
	var _untouched: Dictionary = _panel.call("CollectBird")
	Check(int(_untouched.get("waveMin", 0)) == 2, "emptyKeepsWidgets",
		"没配 bird 段时把控件也改了：wave_min=%s" % str(_untouched.get("waveMin")))
	Finish()


func IndexOf(option: OptionButton, id: String) -> int:
	for _i in option.item_count:
		if str(option.get_item_metadata(_i)) == id:
			return _i
	return 0


func Flat(data: Dictionary) -> String:
	var _keys: Array = data.keys()
	_keys.sort()
	var _out := ""
	for _key in _keys:
		_out += "%s=%s " % [str(_key), str(data[_key])]
	return _out


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
