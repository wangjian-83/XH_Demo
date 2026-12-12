extends Node

## 大世界英雄遮挡描边截图：加载世界场景，强制点亮描边，截图到 res://tests/_hero_glow.png。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/HeroGlowShot.tscn

func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/heroGlowSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "heroGlowSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("HERO_GLOW boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	_view.call("SetHeroGlow", true)
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _result := _image.save_png("res://tests/heroGlow.png")
	print("HERO_GLOW_SAVE ", _result, " ", _image.get_width(), "x", _image.get_height())
	get_tree().quit(0 if _result == OK else 1)
