extends Node

## 一次性探针：在草色底上铺云影图集（4×2 格），看 8 朵的剪影/大小/镜像是否正常。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/CloudAtlasProbe.tscn

const VIEW := Vector2i(1280, 720)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _vp := SubViewport.new()
	_vp.size = VIEW
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var _bg := ColorRect.new()
	_bg.size = Vector2(VIEW)
	_bg.color = Color(0.36, 0.55, 0.30, 1.0)
	_vp.add_child(_bg)
	var _rect := ColorRect.new()
	_rect.size = Vector2(VIEW)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _mat := ShaderMaterial.new()
	_mat.shader = load("res://Assets/Resources/Shaders/WeatherCloud.gdshader")
	_mat.set_shader_parameter("map_size", Vector2(VIEW))
	var _tex := []
	for _i in 6:
		_tex.append(load("res://Assets/Resources/Texture/weather/clouds/cloud%d.webp" % _i))
	for _i in 6:
		_mat.set_shader_parameter("cloud_tex%d" % _i, _tex[_i])
	_mat.set_shader_parameter("cloud0", Vector4(360, 260, 260, 0.5))
	_mat.set_shader_parameter("cloud1", Vector4(880, 190, 300, 0.45))
	_mat.set_shader_parameter("cloud2", Vector4(760, 540, 220, 0.45))
	_mat.set_shader_parameter("cloud3", Vector4.ZERO)
	_mat.set_shader_parameter("cloud4", Vector4.ZERO)
	_mat.set_shader_parameter("cloud5", Vector4.ZERO)
	for _i in 6:
		_mat.set_shader_parameter("cloud%d_variant" % _i, float(_i))
	_rect.material = _mat
	_vp.add_child(_rect)
	await RenderingServer.frame_post_draw
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png("user://cloudAtlasProbe.png")
	# 等 8 秒再抓一帧，看低频形变有没有在慢慢动（速率 0.10 ≈ 10 秒一个起伏）。
	await get_tree().create_timer(5.0).timeout
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png("user://cloudAtlasProbe2.png")
	print("CLOUDPROBE_DONE")
	get_tree().quit(0)
