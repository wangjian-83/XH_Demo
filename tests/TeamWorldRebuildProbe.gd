extends Control

## 世界主角换人与滚轮缩放探针：真世界，临时存档槽，不动主存档。

var checks := 0
var failed := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AdventureMgr.Instance.SetPendingMapPath("")
	var _world: Node = (load(ConstDefine.SCENE_WORLD) as PackedScene).instantiate()
	add_child(_world)
	var _waited := 0.0
	while _waited < 150.0:
		await get_tree().process_frame
		_waited += get_process_delta_time()
		if _world == null or not is_instance_valid(_world):
			break
		if bool(_world.get("loaded")):
			break
	if _world == null or not bool(_world.get("loaded")):
		Check(false, "世界加载")
		Finish()
		return
	await get_tree().create_timer(0.3).timeout

	var _previousSlot := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "teamRebuildProbeSlot"
	Kernel.Saves.LoadGame()
	var _meta = Kernel.GetService("meta")
	var _currentLeader := str(_world.get("heroView").get("_leaderId"))
	var _firstTarget := "剑客" if _currentLeader != "剑客" else "狐灵"
	SetLeader(_meta, _firstTarget)
	await get_tree().process_frame
	Check(str(_world.get("heroView").get("_leaderId")) == _firstTarget, "A1 换人后世界主角 id 跟随")
	Check(str(_world.get("heroView").get("_heroName")) == HeroNameOf(_firstTarget), "A1 换人后世界主角姓名跟随")
	var _firstToken = _world.get("heroView").get("_heroToken")
	Check(_firstToken != null and is_instance_valid(_firstToken) and _firstToken.get_parent() != null, "新主角 token 已挂回物件层")
	Check(ArtMatches(_world, _firstTarget), "%s 立绘图层正确" % HeroNameOf(_firstTarget))
	await Shot("team_rebuild_%s" % _firstTarget)

	var _secondTarget := "狐灵" if _firstTarget == "剑客" else "剑客"
	SetLeader(_meta, _secondTarget)
	await get_tree().process_frame
	Check(str(_world.get("heroView").get("_heroName")) == HeroNameOf(_secondTarget), "第二次换人立绘再次重建")
	var _secondToken = _world.get("heroView").get("_heroToken")
	Check(_secondToken != _firstToken, "换人后 token 不是旧实例")
	Check(_secondToken != null and _secondToken.get_parent() != null, "第二次 token 已挂回物件层")
	Check(ArtMatches(_world, _secondTarget), "%s 立绘图层正确" % HeroNameOf(_secondTarget))
	await Shot("team_rebuild_%s" % _secondTarget)

	# 滚轮缩放：直接调档位 + 真实滚轮事件两条都验。
	var _baseZoom := float(_world.get("inputView").get("cameraZoom"))
	_world.get("inputView").call("ZoomCamera", 1)
	await get_tree().process_frame
	var _zoomed := float(_world.get("inputView").get("cameraZoom"))
	Check(_zoomed > _baseZoom, "放大档位生效")
	var _mapRoot: Node2D = _world.get("MapRoot")
	Check(is_equal_approx(_mapRoot.scale.x, _zoomed), "地图缩放与档位一致")
	Check(is_equal_approx(float((_world.get("loader").get("objectStream") as Node).get("cameraZoom")), _zoomed), "流式件收到新缩放")
	Check(is_equal_approx(float((_world.get("WeatherLayer") as Node).get("cameraZoom")), _zoomed), "天气件收到新缩放")
	Check(is_equal_approx(float((_world.get("loader").get("birdLayer") as Node).get("cameraZoom")), _zoomed), "鸟件收到新缩放")
	Check(is_equal_approx(float((_world.get("loader").get("fishLayer") as Node).get("cameraZoom")), _zoomed), "鱼件收到新缩放")
	_world.get("inputView").call("ZoomCamera", -1)
	await get_tree().process_frame
	Check(is_equal_approx(float(_world.get("inputView").get("cameraZoom")), _baseZoom), "缩回原档")

	var _clip: Control = _world.get("MapClip")
	var _wheelPos := _clip.get_global_rect().get_center()
	var _wheel := InputEventMouseButton.new()
	_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	_wheel.pressed = true
	_wheel.position = _wheelPos
	_wheel.global_position = _wheelPos
	Input.parse_input_event(_wheel)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(float(_world.get("inputView").get("cameraZoom")) > _baseZoom, "鼠标滚轮放大")
	await Shot("teamZoomIn")

	Kernel.Saves.SlotId = _previousSlot
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/teamRebuildProbeSlot.json"))
	Finish()


func SetLeader(meta, heroId: String) -> void:
	var _team: Array = [heroId]
	var _split: Array = []
	for _other in ["剑客", "蚌精", "狐灵"]:
		if _other != heroId:
			_split.append(_other)
	meta.SetTeams(_team, _split)


func HeroNameOf(heroId: String) -> String:
	var _data = Kernel.GetService("data")
	return str(_data.Hero(heroId).get("name", ""))


## 剑客有 rig 三层；其余角色走单张全身立绘。看实际挂上的贴图名。
func ArtMatches(world: Node, heroId: String) -> bool:
	var _data = Kernel.GetService("data")
	var _spriteName := str(_data.Hero(heroId).get("sprite", "")).get_file().get_basename()
	if _spriteName == "swordsmanMale":
		var _upper = world.get("heroView").get("heroUpper")
		if _upper == null or _upper.texture == null:
			return false
		return str(_upper.texture.resource_path).get_file().begins_with(_spriteName + "_upper")
	var _sprite = world.get("heroView").get("heroSprite")
	if _sprite == null or _sprite.texture == null:
		return false
	return str(_sprite.texture.resource_path).get_file().begins_with(_spriteName)


func Shot(shotName: String) -> void:
	# 无头没有绘制循环，frame_post_draw 不发射：截图只在真窗口跑。
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	_image.save_png("user://%s.png" % shotName)
	print("[SHOT] ", ProjectSettings.globalize_path("user://%s.png" % shotName))


func Check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("[CHECK] OK  ", label)
	else:
		failed += 1
		print("[CHECK] FAIL ", label)


func Finish() -> void:
	print("[REBUILD_PROBE] checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed > 0 else 0)
