extends Node

## 世界怪尺寸核对：打印怪 spec 尺寸与主角绘制尺寸，并把镜头挪到一只怪旁边截图。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/WorldNpcSizeProbe.tscn


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/npc_size_probe_slot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "npcSizeProbeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("WNP boot failed")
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
	if not bool(_view.get("loaded")):
		print("WNP world not loaded")
		get_tree().quit(1)
		return

	var _specsByCell: Dictionary = _view.get("loader").get("objectStream").Specs()
	for _c in _specsByCell:
		for _spec in _specsByCell[_c]:
			if _spec is Dictionary and str(_spec.get("key", "")).begins_with("monster:"):
				print("WNP spec %s size=%s shadow=%s" % [_spec.get("key"), _spec.get("size"), _spec.get("shadow")])
	var _heroSprite: TextureRect = _view.get("heroView").get("heroSprite")
	var _drawn: Rect2 = _view.call("FitTexture", _heroSprite.size, _heroSprite.texture, Vector2.ZERO)
	print("WNP hero box=%s drawn=%s scale=%s" % [_heroSprite.size, _drawn.size, _heroSprite.scale])

	var _byCell: Dictionary = _view.get("loader").get("_objectsByCell")
	var _target := Vector2i(-1, -1)
	for _c in _byCell:
		var _obj: Variant = _byCell[_c]
		if _obj is Dictionary and str(_obj.get("type", "")) == "monster":
			_target = _c
			break
	print("WNP monster cell=%s objects=%d" % [_target, _byCell.size()])
	if _target.x >= 0 and DisplayServer.get_name() != "headless":
		var _stand := _target + Vector2i(2, 0)
		_view.get("heroView").set("_heroCell", _stand)
		var _token: Control = _view.get("heroView").get("_heroToken")
		_token.position = _view.call("HeroPos", _stand)
		await get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		var _image := get_viewport().get_texture().get_image()
		print("WNP_SAVE ", _image.save_png("res://tests/worldNpcSize.png"))
	print("WNP_DONE")
	get_tree().quit(0)
