extends Control

## 世界队伍探针：分离队员在主角身边生成实际角色；左侧 1 号队长 + 队员编号槽；
## 点槽切换控制；战斗名单 = 队长 + 分离队员。

const MAIN_SCENE := preload("res://Assets/Scene/Main/main.tscn")

var checks := 0
var failed := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var _previousSlot := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "worldTeamProbe"
	Kernel.Saves.Data = Kernel.Saves.defaultData()
	Kernel.Saves.MarkDirty()
	var _meta = Kernel.GetService("meta")
	_meta.SetTeams(["heroSword"], ["heroArcher", "heroMage"])

	var _main := MAIN_SCENE.instantiate()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main)
	await get_tree().process_frame
	Kernel.Events.Dispatch(Topics.MAP_OPEN_REQUESTED)
	var _world: Node = null
	var _waited := 0.0
	while _waited < 150.0:
		await get_tree().process_frame
		_waited += get_process_delta_time()
		_world = _main.get_node_or_null("WorldHolder/World")
		if _world != null and bool(_world.get("loaded")):
			break
	if _world == null or not bool(_world.get("loaded")):
		Check(false, "世界加载")
		Finish(_previousSlot)
		return
	await get_tree().create_timer(0.3).timeout

	var _roster: Array = _world.call("worldRoster")
	Check(_roster == ["heroSword", "heroArcher", "heroMage"], "世界名单 = 队长 + 分离队员（%s）" % str(_roster))
	Check(str(_world.get("controlledId")) == "heroSword", "默认控制 1 号队长")
	var _followers: Dictionary = _world.get("followerTokens")
	Check(_followers.size() == 2, "分离队员生成 2 个实际角色")
	Check(_followers.has("heroArcher") and _followers.has("heroMage"), "跟随件对应 B 队成员")
	var _followerToken: Control = _followers.get("heroArcher")
	Check(_followerToken != null and is_instance_valid(_followerToken) and _followerToken.get_parent() != null, "跟随件已挂到物件层")
	var _heroToken = _world.get("heroToken")
	var _gap: float = absf(_followerToken.position.distance_to(_heroToken.position))
	Check(_gap > 0.0 and _gap < 400.0, "跟随件站在主控身边（距离 %.0f）" % _gap)

	var _grid := (_world.get("teamSlotBar") as Control).get_node_or_null("Grid") as GridContainer
	var _visibleSlots := 0
	var _numbers: Array = []
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell != null and _cell.visible:
			_visibleSlots += 1
			var _num := _cell.get_node_or_null("Num") as Label
			_numbers.append("" if _num == null else _num.text)
	Check(_visibleSlots == 3, "左侧编号槽显示 3 格（实测 %d）" % _visibleSlots)
	Check(_numbers == ["1", "2", "3"], "编号按名单顺序 1/2/3（%s）" % str(_numbers))

	var _party: Array = _meta.BuildWorldParty()
	Check(_party.size() == 3, "战斗名单就是队长+分离队员 3 人（实测 %d）" % _party.size())

	(_world.get("teamSlotBar") as Control).get_node("Grid/Slot2").emit_signal("pressed")
	await get_tree().process_frame
	Check(str(_world.get("controlledId")) == "heroArcher", "点 2 号槽切到 2 号队员")
	Check(str(_world.get("leaderId")) == "heroArcher", "世界主角立绘跟着换成 2 号")
	_followers = _world.get("followerTokens")
	Check(_followers.has("heroSword") and _followers.has("heroMage") and not _followers.has("heroArcher"), "换控制后原队长变成跟随件")
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	_image.save_png("user://worldTeamFollow.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://worldTeamFollow.png"))
	Finish(_previousSlot)


func Check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("[CHECK] OK  ", label)
	else:
		failed += 1
		print("[CHECK] FAIL ", label)


func Finish(previousSlot: String) -> void:
	print("[WORLD_TEAM_PROBE] checks=%d failed=%d" % [checks, failed])
	Kernel.Saves.SlotId = previousSlot
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/worldTeamProbe.json"))
	get_tree().quit(1 if failed > 0 else 0)
