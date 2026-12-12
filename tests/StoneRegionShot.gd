extends Node

## 碎石分区对照：同一张地图用两组 region_seed 各截一张，看同一片砖石路是否换石料大小。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/StoneRegionShot.tscn

func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/stoneRegionSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "stoneRegionSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("STONE_REGION boot failed")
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
	var _ground: Control = _view.get("ground") as Control
	var _material := _ground._material as ShaderMaterial
	var _forced := OS.get_environment("STONE_SEED")
	if not _forced.is_empty():
		_material.set_shader_parameter("regionSeed", float(_forced))
	print("STONE_REGION hero=", _view.get("heroView").get("_heroCell"), " seed=", int((_view.get("loader").get("map") as Dictionary).get("seed", 0)))
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/stoneSeedA.png")
	_material.set_shader_parameter("regionSeed", 37.0)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://tests/stoneSeedB.png")
	print("STONE_REGION_SAVE ok seed=", int((_view.get("loader").get("map") as Dictionary).get("seed", 0)))
	get_tree().quit(0)
