extends Control

## 世界内队伍面板探针：直载真实世界，按 T 开面板，检查名片与列表并截图。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	print("[WORLD_PROBE] modules ready")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AdventureMgr.Instance.SetPendingMapPath("")
	var _world: Node = (load(ConstDefine.SCENE_WORLD) as PackedScene).instantiate()
	add_child(_world)
	print("[WORLD_PROBE] world added")
	var _elapsed := 0.0
	while _elapsed < 150.0:
		await get_tree().process_frame
		_elapsed += get_process_delta_time()
		if _world == null or not is_instance_valid(_world):
			break
		if bool(_world.get("loaded")):
			break
	if _world == null or not bool(_world.get("loaded")):
		print("[WORLD_PROBE] FAIL 世界未加载")
		get_tree().quit(2)
		return
	print("[WORLD_PROBE] world loaded after %.1fs" % _elapsed)
	await get_tree().create_timer(0.5).timeout
	for _i in range(3):
		await get_tree().process_frame

	var _opened := bool(_world.call("InputToggleTeamEdit"))
	var _panel: Control = _world.get("hudView").get("TeamEditPanel")
	var _badge := _world.get_node("UIViewCenter/WorldHud/RoleBadge") as Control
	var _badgeName := _badge.find_child("Name", true, false) as Label
	var _badgeLevel := _badge.find_child("Level", true, false) as Label
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	var _team: Array = _meta.Team()
	var _expectedName := str(_data.Hero(str(_team[0])).get("name", "")) if not _team.is_empty() else "领主"
	print("[WORLD_PROBE] opened=%s panel=%s badge=%s/%s expected=%s" % [
		str(_opened), str(_panel.visible), _badgeName.text, _badgeLevel.text, _expectedName])
	var _poolOk: bool = Filled(_panel.get("poolCells")) == _meta.OwnedHeroIds().size()
	var _teamOk: bool = Filled(_panel.get("teamACells")) == _team.size()
	var _itemOk: bool = Filled(_panel.get("itemCells")) == StacksOf(_data, "")
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _shotPath := "user://teamWorldShot.png"
	_image.save_png(_shotPath)
	var _passed: bool = _opened and _panel.visible and _badgeName.text == _expectedName and _poolOk and _teamOk and _itemOk
	print("[WORLD_PROBE] pool=%s team=%s items=%s shot=%s" % [
		str(_poolOk), str(_teamOk), str(_itemOk), ProjectSettings.globalize_path(_shotPath)])
	print("[WORLD_PROBE] %s checks: badge=%s pool=%s team=%s items=%s" % [
		"PASS" if _passed else "FAIL",
		str(_badgeName.text == _expectedName), str(_poolOk), str(_teamOk), str(_itemOk)])
	get_tree().quit(0 if _passed else 3)


func StacksOf(data, category: String) -> int:
	var _count := 0
	for _raw in data.AllStacks():
		if not (_raw is Dictionary):
			continue
		var _def: Dictionary = data.Item(str((_raw as Dictionary).get("defId", "")))
		if _def.is_empty():
			continue
		if category.is_empty() or str(_def.get("category", "")) == category:
			_count += 1
	return _count


func Filled(cells: Array) -> int:
	var _count := 0
	for _raw in cells:
		var _cell := _raw as Button
		if _cell != null and _cell.visible and not _cell.tooltip_text.is_empty():
			_count += 1
	return _count
