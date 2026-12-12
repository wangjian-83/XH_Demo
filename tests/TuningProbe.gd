extends Node

## 手感参数探针：Editor 四个参数条 → 地图 JSON 的 tuning 段 → 进游戏真的生效。
##
##   a) 编辑器：改 SpinBox → _collect_tuning() 读得出来（一位/两位小数、视野取整）；
##   b) 编辑器：_apply_tuning() 能把 JSON 里的值填回 SpinBox；
##   c) 运行时：读地图 tuning → 角色移速、视野半径、鸟速倍率、风速倍率四个件都变了。
##
## 用法：
##   Godot --headless --path . res://tests/TuningProbe.tscn

const PANEL_SCENE := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"
const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(180.0)
	_timer.timeout.connect(OnWatchdog)
	Run.call_deferred()


func Run() -> void:
	CheckEditor()
	await CheckRuntime()
	Finish()


## a/b) 只验编辑器这一层：控件 <-> 字典。
func CheckEditor() -> void:
	var _packed := load(PANEL_SCENE) as PackedScene
	Check(_packed != null, "a1PanelScene", "编辑器场景没加载出来")
	if _packed == null:
		return
	var _panel := _packed.instantiate()
	add_child(_panel)
	# 场景脚本是 @tool，实例化后 onready 变量已就绪。
	_panel.set("heroSpeedSpin", _panel.get_node("%HeroSpeedSpin"))
	_panel.set("revealRadiusSpin", _panel.get_node("%RevealRadiusSpin"))
	_panel.set("birdSpeedSpin", _panel.get_node("%BirdSpeedSpin"))
	_panel.set("windLightSpin", _panel.get_node("%WindLightSpin"))
	_panel.set("windModerateSpin", _panel.get_node("%WindModerateSpin"))
	_panel.call("ApplyTuning", {})
	var _defaults: Dictionary = _panel.call("CollectTuning")
	print("PROBE editor defaults=%s" % str(_defaults))
	Check(float(_defaults.get("heroSpeed", 0.0)) == 300.0, "a2DefaultHeroSpeed",
		"默认角色速度 %s" % str(_defaults.get("heroSpeed")))
	Check(int(_defaults.get("revealRadius", 0)) == 6, "a3DefaultReveal",
		"默认视野 %s" % str(_defaults.get("revealRadius")))
	# 改成非默认值，确认能读回来（并且小数位按约定截断）。
	(_panel.get_node("%HeroSpeedSpin") as SpinBox).value = 437.0
	(_panel.get_node("%RevealRadiusSpin") as SpinBox).value = 9
	(_panel.get_node("%BirdSpeedSpin") as SpinBox).value = 1.35
	(_panel.get_node("%WindLightSpin") as SpinBox).value = 1.8
	(_panel.get_node("%WindModerateSpin") as SpinBox).value = 3.4
	var _tuned: Dictionary = _panel.call("CollectTuning")
	print("PROBE editor tuned=%s" % str(_tuned))
	Check(float(_tuned.get("heroSpeed", 0.0)) == 437.0, "a4CollectHero",
		"%s" % str(_tuned.get("heroSpeed")))
	Check(int(_tuned.get("revealRadius", 0)) == 9, "a5CollectReveal",
		"%s" % str(_tuned.get("revealRadius")))
	Check(absf(float(_tuned.get("birdSpeed", 0.0)) - 1.35) < 0.001, "a6CollectBird",
		"%s" % str(_tuned.get("birdSpeed")))
	Check(absf(float(_tuned.get("windSpeedLight", 0.0)) - 1.8) < 0.001, "a7CollectWindLight",
		"%s" % str(_tuned.get("windSpeedLight")))
	Check(absf(float(_tuned.get("windSpeedModerate", 0.0)) - 3.4) < 0.001,
		"a7bCollectWindModerate", "%s" % str(_tuned.get("windSpeedModerate")))
	# 反向：从字典填回控件。
	_panel.call("ApplyTuning", {"heroSpeed": 210.0, "revealRadius": 4,
		"birdSpeed": 0.8, "windSpeedLight": 1.6, "windSpeedModerate": 2.4})
	var _back: Dictionary = _panel.call("CollectTuning")
	print("PROBE editor applied=%s" % str(_back))
	Check(float(_back.get("heroSpeed", 0.0)) == 210.0, "a8ApplyHero", str(_back))
	Check(int(_back.get("revealRadius", 0)) == 4, "a9ApplyReveal", str(_back))
	Check(absf(float(_back.get("birdSpeed", 1.0)) - 0.8) < 0.001, "a10ApplyBird", str(_back))
	Check(absf(float(_back.get("windSpeedLight", 1.0)) - 1.6) < 0.001, "a11ApplyWindLight",
		str(_back))
	Check(absf(float(_back.get("windSpeedModerate", 1.0)) - 2.4) < 0.001,
		"a11bApplyWindModerate", str(_back))
	_panel.queue_free()


## c) 运行时：把 tuning 灌进真世界，四个件都得变。
func CheckRuntime() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "Kernel.boot 失败")
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate() as Control
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 20000
	while _view != null and not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(_view != null and bool(_view.get("loaded")), "c1WorldLoaded", "世界没加载完")
	if _view == null:
		return
	var _tuning := {
		"heroSpeed": 260.0,
		"revealRadius": 9,
		"birdSpeed": 1.5,
		"windSpeedLight": 1.8,
		"windSpeedModerate": 3.2,
	}
	_view.get("loader").set("mapTuning", _tuning)
	_view.get("loader").call("ApplyTuning")
	var _heroSpeed := float(_view.get("loader").get("heroSpeedPx"))
	var _fog = _view.get("_fogLayer")
	var _reveal := int(_fog.call("RevealRadius"))
	var _birdScale := float(BIRD_BRAIN.SpeedScale)
	var _weather = _view.get("WeatherLayer")
	var _windLight := float(_weather.get("windScaleLight"))
	var _windModerate := float(_weather.get("windScaleModerate"))
	print("PROBE runtime hero=%.0f reveal=%d bird=%.2f wind_light=%.2f wind_moderate=%.2f" % [
		_heroSpeed, _reveal, _birdScale, _windLight, _windModerate])
	Check(absf(_heroSpeed - 260.0) < 0.01, "c2HeroSpeed", "%.1f" % _heroSpeed)
	Check(_reveal == 9, "c3RevealRadius", "%d" % _reveal)
	Check(absf(_birdScale - 1.5) < 0.001, "c4BirdSpeed", "%.3f" % _birdScale)
	Check(absf(_windLight - 1.8) < 0.001, "c5WindSpeedLight", "%.3f" % _windLight)
	Check(absf(_windModerate - 3.2) < 0.001, "c5bWindSpeedModerate", "%.3f" % _windModerate)
	# 视野半径真的换成了 9 格：正侧方伸展约 9×98=882 像素。
	var _cells: Array = WorldLogic.RevealCells(Vector2i(20, 20), _reveal, {}, 64, 64,
		Vector2(176.0, 88.0))
	var _maxPx := 0.0
	for _raw in _cells:
		var _cell: Vector2i = _raw
		var _dx := _cell.x - 20
		var _dy := _cell.y - 20
		_maxPx = maxf(_maxPx, Vector2((_dx - _dy) * 88.0, (_dx + _dy) * 44.0).length())
	print("PROBE runtime reveal_cells=%d max_extent=%.0fpx" % [_cells.size(), _maxPx])
	Check(_maxPx > 800.0 and _maxPx < 900.0, "c7RevealRadiusApplied",
		"最远 %.0f 像素（9 格应约 882）" % _maxPx)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL")
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
