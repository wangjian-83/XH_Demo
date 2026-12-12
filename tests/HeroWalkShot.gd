extends Node

## 大世界主角走路截图：加载世界场景，让英雄走一段，途中抓 6 帧到 res://tests/_hero_walk_0..5.png。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/HeroWalkShot.tscn


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/heroWalkSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "heroWalkSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("HERO_WALK boot failed")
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
		print("HERO_WALK world not loaded")
		get_tree().quit(1)
		return
	var _hero: Vector2i = _view.get("heroView").get("_heroCell")
	var _grid: AStarGrid2D = _view.get("loader").get("_grid")
	var _target := _hero
	for _offset in [
		Vector2i(6, 0), Vector2i(0, 6), Vector2i(-6, 0), Vector2i(0, -6),
		Vector2i(6, 3), Vector2i(-6, -3), Vector2i(3, 6), Vector2i(-3, -6),
	]:
		var _cell: Vector2i = _hero + _offset
		if _grid.is_in_boundsv(_cell) and not _grid.is_point_solid(_cell):
			_target = _cell
			break
	print("HERO_WALK from ", _hero, " to ", _target)
	var _started := Time.get_ticks_msec()
	_view.call("MoveHeroTo", _target)
	for _i in 12:
		await get_tree().create_timer(0.04).timeout
		var _legL: TextureRect = _view.get("heroView").get("heroLegL")
		var _t := float(Time.get_ticks_msec() - _started) / 1000.0
		var _phase := float(_view.get("heroView").get("walkPhase"))
		print("HERO_WALK t=%.3f phase=%.3f expect=%.3f angle=%.2f" % [
			_t, _phase, fmod(PI * _t / 0.07, TAU), rad_to_deg(_legL.rotation) if _legL != null else 999.0])
		await RenderingServer.frame_post_draw
		var _image := get_viewport().get_texture().get_image()
		var _file := "res://tests/heroWalk_%02d.png" % _i
		var _result := _image.save_png(_file)
		print("HERO_WALK_SAVE ", _result, " ", _file)
	await get_tree().create_timer(0.4).timeout
	var _legEnd: TextureRect = _view.get("heroView").get("heroLegL")
	print("HERO_WALK_ANGLE_END %.3f" % (rad_to_deg(_legEnd.rotation) if _legEnd != null else 999.0))
	get_tree().quit(0)
