extends Node

## 环境桥模块自测：fake host 直接 setup，不拉世界场景——证明只靠注入就能建，能收。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldEnvModuleProbe.tscn

const WORLD_ENV_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldEnvBridge.gd")

var passCount := 0
var fail := 0


class WeatherSpy:
	var torn := 0

	func Teardown() -> void:
		torn += 1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestSetupAlone()
	TestTeardownReachesWeather()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func TestSetupAlone() -> void:
	var _env = WORLD_ENV_BRIDGE.new()
	_env.name = "EnvProbe"
	add_child(_env)
	_env.Setup({})
	Check(_env.MusicLayer != null, "空 host 也能建出音乐区域件")
	_env.MusicLayer.ConfigureRegions([])
	Check(str(_env.MusicLayer.TrackOf({})) == ConstDefine.MUSIC_WORLD_DEFAULT,
		"无区域时回落世界默认曲")
	# 没有天气层时收尾不炸。
	_env.Teardown()
	Check(true, "无天气层时 teardown 安全")
	_env.queue_free()


func TestTeardownReachesWeather() -> void:
	var _env = WORLD_ENV_BRIDGE.new()
	_env.name = "EnvProbeTeardown"
	add_child(_env)
	_env.Setup({})
	var _spy := WeatherSpy.new()
	_env.AttachWeather(_spy)
	Check(_env.WeatherLayer == _spy, "attach_weather 记住天气层")
	_env.Teardown()
	Check(_spy.torn == 1, "teardown 收到天气层（一次）")
	_env.queue_free()
