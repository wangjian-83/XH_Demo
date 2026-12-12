extends Node

## 临时：强制点亮英雄描边，截一张确认白色光。

func _ready() -> void:
	await Kernel.Boot()
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := (load("res://Assets/Scene/World/WorldView.tscn") as PackedScene).instantiate()
	_host.add_child(_view)
	while not bool(_view.get("loaded")):
		await get_tree().process_frame
	_view.call("SetHeroGlow", true)
	for _i in range(30):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://glowProbe.png")
	print("PROBE glow=", str(_view.get("heroView").get("glowOn")))
	get_tree().quit(0)
