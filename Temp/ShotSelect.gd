extends Node

## 真窗口截图复核：选人界面立绘。

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	if not await Kernel.Boot():
		print("C3 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Resources/UI/Views/CharacterSelectView.tscn") as PackedScene
	if _packed == null:
		print("C3 scene FAIL")
		get_tree().quit(3)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	for _i in range(90):
		await get_tree().process_frame
	var _box = _view.get("heroBox")
	var _cells := 0
	var _withTex := 0
	if _box != null:
		for _c in _box.get_children():
			_cells += 1
			var _tex = _c.get("tex") if _c is Object else null
			if _tex == null:
				for _ch in _c.get_children():
					if _ch is TextureRect and _ch.texture != null:
						_tex = _ch.texture
			if _tex != null:
				_withTex += 1
	print("C3 cells=", _cells, " withTex=", _withTex)
	await RenderingServer.frame_post_draw
	var _img := get_viewport().get_texture().get_image()
	_img.save_png("res://Temp/_shot_select.png")
	print("C3 shot saved")
	get_tree().quit(0)
