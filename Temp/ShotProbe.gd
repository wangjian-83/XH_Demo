extends Node

## 真窗口截图复核：地面/水域纹理、台风风柱。

var view: Node = null

func _ready() -> void:
	call_deferred("Run")

func Shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var _img := get_viewport().get_texture().get_image()
	var _path := "res://Temp/_shot_%s.png" % name
	_img.save_png(_path)
	print("SHOT ", _path, " size=", _img.get_size())

func Run() -> void:
	if not await Kernel.Boot():
		print("S3 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("S3 world FAIL")
		get_tree().quit(3)
		return
	await get_tree().create_timer(2.0).timeout
	await Shot("ground")
	var _loader = view.get("loader")
	var _env = view.get("env")
	var _dl = _loader.get("DisasterLayer")
	_env.DebugTriggerTyphoon()
	for _i in range(120):
		await get_tree().process_frame
	var _tr = _dl.get("typhoonRect")
	print("S3 typhoon rect size=", (_tr.size if _tr != null else Vector2.ZERO),
		" visible=", (_tr.visible if _tr != null else false),
		" fade=", _dl.get("typhoonFade"))
	var _m := _tr.material as ShaderMaterial
	print("S3 uniforms center=", _m.get_shader_parameter("center"),
		" base_radius=", _m.get_shader_parameter("base_radius"),
		" height_px=", _m.get_shader_parameter("height_px"),
		" rect_px=", _m.get_shader_parameter("rect_px"),
		" strength=", _m.get_shader_parameter("strength"),
		" shader=", (_m.shader.resource_path if _m.shader != null else "NULL"))
	print("S3 disaster=", (_dl.get("disasters") as Array)[0].get("center"),
		" radius=", (_dl.get("disasters") as Array)[0].get("radius"),
		" mapRoot=", _dl.get("MapRoot").position,
		" zoom=", _dl.get("CameraZoom"), " tile=", _dl.get("tile"), " mapH=", _dl.get("MapH"),
		" rectpos=", _tr.position, " rectglobal=", _tr.global_position)
	await Shot("typhoon")
	print("S3 done")
	get_tree().quit(0)
