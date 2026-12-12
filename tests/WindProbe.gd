extends Node

## 风方向量测：雨、雪在 wind=1 下的实际运动方向。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/WindProbe.tscn

const RAIN_SHADER := preload("res://Assets/Resources/Shaders/WeatherRain.gdshader")
const SNOW_SHADER := preload("res://Assets/Resources/Shaders/WeatherSnow.gdshader")

var rain: ColorRect
var snow: ColorRect
var snowPhase := 0.0


func _process(delta: float) -> void:
	# 雪的风程由天气件积分后推下来（wind_time）；独立的截图探针自己按 wind=1 积一份。
	if snow == null or not snow.visible:
		return
	snowPhase += 1.0 * delta
	var _material := snow._material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("wind_time", snowPhase)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bg := ColorRect.new()
	_bg.color = Color(0, 0, 0, 1)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)

	rain = ColorRect.new()
	rain.set_anchors_preset(Control.PRESET_FULL_RECT)
	rain.material = MakeMaterial(RAIN_SHADER)
	add_child(rain)

	snow = ColorRect.new()
	snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	snow.material = MakeMaterial(SNOW_SHADER)
	snow.visible = false
	add_child(snow)

	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	Save("res://tests/windRainA.png")
	await RenderingServer.frame_post_draw
	Save("res://tests/windRainB.png")

	rain.visible = false
	snow.visible = true
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	Save("res://tests/windSnowA.png")
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	Save("res://tests/windSnowB.png")
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	Save("res://tests/windSnowC.png")

	print("WINDPROBE_DONE")
	get_tree().quit(0)


func MakeMaterial(shader: Shader) -> ShaderMaterial:
	var _material := ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("wind", 1.0)
	_material.set_shader_parameter("intensity", 1.0)
	_material.set_shader_parameter("tint", Color(1, 1, 1, 1))
	_material.set_shader_parameter("density", 160.0)
	return _material


func Save(path: String) -> void:
	var _image := get_viewport().get_texture().get_image()
	print("WINDPROBE_SAVE ", _image.save_png(path), " ", path)
