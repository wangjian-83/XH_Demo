extends Control

## 世界队伍探针：分离后队员各站各的格子（主控走远不带动）；
## 左侧 1 号队长 + 队员编号槽；点槽切换控制与镜头到该队员自己的格子；
## 战斗名单 = 队长 + 分离队员。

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
		if _world != null and bool(_world.get("_loaded")):
			break
	if _world == null or not bool(_world.get("_loaded")):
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
	var _cells: Dictionary = _world.get("memberCells")
	var _swordCell: Vector2i = _cells.get("heroSword", Vector2i(-1, -1))
	var _archerCell: Vector2i = _cells.get("heroArcher", Vector2i(-1, -1))
	var _mageCell: Vector2i = _cells.get("heroMage", Vector2i(-1, -1))
	Check(_swordCell != _archerCell and _swordCell != _mageCell and _archerCell != _mageCell,
		"三人各占自己的格子（%s/%s/%s）" % [str(_swordCell), str(_archerCell), str(_mageCell)])
	var _archerPos: Vector2 = (_followers.get("heroArcher") as Control).position
	var _magePos: Vector2 = (_followers.get("heroMage") as Control).position
	Check(_archerPos == (_world.call("heroPos", _archerCell) as Vector2), "2 号站在自己格子上")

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

	# 队长走远（传送模拟位移）：分离队员必须原地不动，不跟着滑。
	var _mapW := int(_world.get("mapW"))
	var _mapH := int(_world.get("mapH"))
	var _want := Vector2i(clampi(_swordCell.x + 12, 0, _mapW - 1), clampi(_swordCell.y + 8, 0, _mapH - 1))
	var _farCell: Vector2i = _world.call("nearestOpenCell", _want)
	_world.call("teleportHero", _farCell)
	await get_tree().process_frame
	_followers = _world.get("followerTokens")
	Check((_followers.get("heroArcher") as Control).position == _archerPos, "队长走远后 2 号原地不动")
	Check((_followers.get("heroMage") as Control).position == _magePos, "队长走远后 3 号原地不动")

	# 点 2 号槽：控制与镜头落到 2 号自己的格子；换下的队长留在走远后的格子。
	(_world.get("teamSlotBar") as Control).get_node("Grid/Slot2").emit_signal("pressed")
	await get_tree().process_frame
	Check(str(_world.get("controlledId")) == "heroArcher", "点 2 号槽切到 2 号队员")
	Check(str(_world.get("leaderId")) == "heroArcher", "世界主角立绘跟着换成 2 号")
	Check((_world.get("heroCell") as Vector2i) == _archerCell, "切换后主控落在 2 号自己的格子")
	Check((_world.get("heroToken") as Control).position == (_world.call("heroPos", _archerCell) as Vector2), "主控站桩位置即 2 号格子")
	_followers = _world.get("followerTokens")
	Check(_followers.has("heroSword") and _followers.has("heroMage") and not _followers.has("heroArcher"), "换控制后原队长变成跟随件")
	Check((_followers.get("heroSword") as Control).position == (_world.call("heroPos", _farCell) as Vector2), "换下的队长留在走远后的格子")

	# 点 1 号槽切回：回到队长自己的远格，不是 2 号的格子。
	(_world.get("teamSlotBar") as Control).get_node("Grid/Slot1").emit_signal("pressed")
	await get_tree().process_frame
	Check(str(_world.get("controlledId")) == "heroSword", "点 1 号槽切回队长")
	Check((_world.get("heroCell") as Vector2i) == _farCell, "切回后落在队长自己的远格")

	if DisplayServer.get_name() != "headless":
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
