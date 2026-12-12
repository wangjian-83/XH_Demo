extends Node

## 大地图实机截图探针（11-10 大地图改版第 4 步，窗口模式运行）：
## 1) 开局原样开大地图 → tests/bigMapShotStart.png
## 2) 探针沿一条线模拟走 80 步揭雾 → 再开大地图 → tests/bigMapShotExplored.png
## 3) 退出。模拟揭雾只为看清标记，不代表玩家存档。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/BigMapShotProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = get_viewport().get_visible_rect().size
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return
	var _loading := _view.get("hudView").get("loadingRoot") as Control
	var _fadeDeadline := Time.get_ticks_msec() + 10000
	while _loading != null and _loading.visible and Time.get_ticks_msec() < _fadeDeadline:
		await get_tree().process_frame
	Check(_loading == null or not _loading.visible, "读条遮罩已撤")
	await get_tree().process_frame
	_view.get("hudView").call("OpenBigMap")
	await Shot("res://tests/bigMapShotStart.png")
	_view.get("hudView").call("CloseBigMap")
	await Shot("res://tests/bigMapShotMinimap.png")

	var _fog: Node = _view.get("_fogLayer")
	var _hero: Vector2i = _view.get("heroView").get("_heroCell")
	var _mapW := int(_view.get("loader").get("_mapW"))
	var _mapH := int(_view.get("loader").get("_mapH"))
	# 朝地图中心走一条线，保证探针的演示区域不贴边。
	var _dir := Vector2i(1 if _hero.x < _mapW / 2 else -1, 1 if _hero.y < _mapH / 2 else -1)
	var _revealed := 0
	for _step in range(90):
		var _cell := _hero + _dir * _step
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= _mapW or _cell.y >= _mapH:
			break
		_fog.call("RevealWithRadius", _cell, 6, false)
		_revealed += 1
	print("INFO revealed_pulse=%d" % _revealed)
	_view.get("hudView").call("UpdateMinimap")
	await Shot("res://tests/bigMapShotMinimapExplored.png")
	_view.get("hudView").call("OpenBigMap")
	await Shot("res://tests/bigMapShotExplored.png")
	_view.get("hudView").call("CloseBigMap")

	# 第三张只做视觉验收：探针强制揭满全图（白雾图 + 物件格全算已探索），
	# 看新底图与全部标记在真实渲染里是什么样；不是玩家存档状态。
	var _fogImage: Image = _fog.get("fogImage")
	_fogImage.fill(Color.WHITE)
	var _explored: Dictionary = _fog.get("_explored")
	var _store: Variant = _view.get("loader").get("objectStore")
	for _raw in _store.call("All"):
		if _raw is Dictionary:
			var _obj: Dictionary = _raw
			_explored[Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))] = true
	var _fogTexture: ImageTexture = _fog.get("fogTexture")
	_fogTexture.update(_fogImage)
	_view.get("hudView").call("UpdateMinimap")
	_view.get("hudView").call("OpenBigMap")
	await Shot("res://tests/bigMapShotFull.png")
	Finish()


func Shot(resPath: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _err := _image.save_png(resPath)
	Check(_err == OK, "截图 %s" % resPath)
	print("INFO shot=%s size=%s" % [ProjectSettings.globalize_path(resPath), str(_image.get_size())])


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)