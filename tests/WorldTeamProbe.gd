extends Control

## 世界队伍探针（2026-11-29 口径）：分离状态不跨会话——
## 进世界前预置的分离队会在载入时收回角色池，世界里只出主队代表；
## 本探针校验这条并队规则，不再校验旧的"分离队员跨会话跟随"。

var checks := 0
var failed := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 断网：mark_dirty 会触发上传，本地 save_rev 与云端不一致时存档服务回拉云端档整包覆盖，
	# 刚预置的队伍会被冲掉（网络模块接入后的新副作用）。
	Kernel.Saves.Backend = null
	var _previousSlot := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "worldTeamProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	var _meta = Kernel.GetService("meta")
	_meta.SetTeams(["剑客"], ["蚌精", "狐灵"])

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
		Finish(_previousSlot)
		return
	await get_tree().create_timer(0.3).timeout

	var _roster: Array = _world.get("_team").call("WorldRoster")
	# 分离状态不跨会话：载入时整支分离队收回角色池。
	Check(_roster == ["剑客"], "载入后世界名单只剩主队队长（%s）" % str(_roster))
	Check(_meta.SplitTeam().is_empty(), "分离队已在载入时收回角色池（%s）" % str(_meta.SplitTeam()))
	Check(_meta.Team() == ["剑客"], "并队不改变主队编成（%s）" % str(_meta.Team()))
	Check(_meta.OwnsHero("蚌精") and _meta.OwnsHero("狐灵"), "收回的队员仍在角色池里")

	var _followers: Dictionary = _world.get("_team").get("followerTokens")
	Check(_followers.is_empty(), "世界里不再生成分离队员的跟随件（%d）" % _followers.size())

	var _grid := (_world.get("hudView").get("TeamSlotBar") as Control).get_node_or_null("Grid") as GridContainer
	var _visibleSlots := 0
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell != null and _cell.visible:
			_visibleSlots += 1
	Check(_visibleSlots == 1, "左侧编号槽只显示主队 1 格（实测 %d）" % _visibleSlots)

	var _party: Array = _meta.BuildWorldParty()
	Check(_party.size() == 1, "战斗名单只剩主队 1 人（实测 %d）" % _party.size())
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
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/_world_team_probe.json"))
	get_tree().quit(1 if failed > 0 else 0)
