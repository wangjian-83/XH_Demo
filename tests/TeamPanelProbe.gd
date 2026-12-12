extends Node

## 队伍面板探针：用真实服务读队伍/背包，再用假 Meta 验拖拽落点，不写玩家存档。

const PANEL_SCENE := preload("res://Assets/Resources/UI/Team/TeamEditPanel.tscn")
const BADGE_SCENE := preload("res://Assets/Resources/UI/Team/RoleBadge.tscn")

var checks := 0
var failed := 0


class FakeMeta:
	var heroes: Array = []
	var teamIds: Array = []
	var splitIds: Array = []
	var writes := 0

	func OwnedHeroIds() -> Array:
		return heroes

	func Team() -> Array:
		return teamIds

	func SplitTeam() -> Array:
		return splitIds

	func HeroLevel(_heroId: String) -> int:
		return 1

	func SetTeams(nextTeam: Array, nextSplit: Array) -> void:
		teamIds = nextTeam.duplicate()
		splitIds = nextSplit.duplicate()
		writes += 1


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "模块装载")
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	if _data == null or _meta == null:
		Finish()
		return
	print("[TEAM_PROBE] max_team=%d max_split=%d" % [MetaService.MAX_TEAM, MetaService.MAX_SPLIT_TEAM])
	Check(load("res://Assets/Scene/World/WorldView.tscn") != null, "WorldView 场景可加载")

	var _clean: Dictionary = MetaLogic.CleanTeams(
		{"a": {}, "b": {}, "c": {}}, ["a", "b", "a"], ["b", "c", "c"], 6, 6)
	Check(_clean["team"] == ["a", "b"], "clean_teams 主队去重")
	Check(_clean["splitTeam"] == ["c"], "clean_teams 分队剔除主队成员")

	var _owned: Array = _meta.OwnedHeroIds()
	var _team: Array = _meta.Team()
	var _split: Array = _meta.SplitTeam()
	print("[TEAM_PROBE] owned=%d team=%s split=%s stacks=%d" % [
		_owned.size(), str(_team), str(_split), _data.AllStacks().size()])

	var _panel := PANEL_SCENE.instantiate()
	add_child(_panel)
	await get_tree().process_frame
	await get_tree().process_frame

	var _poolCells: Array = _panel.get("poolCells")
	var _teamCells: Array = _panel.get("teamACells")
	var _splitCells: Array = _panel.get("teamBCells")
	var _itemCells: Array = _panel.get("itemCells")
	Check(Filled(_poolCells) == _owned.size(), "卡池显示全部已拥有角色 %d" % _owned.size())
	Check(Filled(_teamCells) == _team.size(), "当前队伍显示 %d 人" % _team.size())
	Check(Filled(_splitCells) == _split.size(), "分离队伍显示 %d 人" % _split.size())

	var _allExpected := StacksOf(_data, "")
	Check(Filled(_itemCells) == _allExpected, "物品列表显示全部 %d 件" % _allExpected)
	_panel.call("OnCategoryPressed", "CategoryMaterial")
	await get_tree().process_frame
	Check(Filled(_itemCells) == StacksOf(_data, "material"), "材料分类过滤")
	_panel.call("OnCategoryPressed", "CategoryCharacter")
	await get_tree().process_frame
	Check(Filled(_itemCells) == StacksOf(_data, "character"), "角色分类过滤")
	_panel.call("OnCategoryPressed", "CategoryAll")
	await get_tree().process_frame

	var _badge := BADGE_SCENE.instantiate()
	add_child(_badge)
	await get_tree().process_frame
	var _badgeName := _badge.find_child("Name", true, false) as Label
	var _badgeLevel := _badge.find_child("Level", true, false) as Label
	Check(_badgeName != null and _badgeName.text == str(_data.Hero(str(_team[0])).get("name", "")), "左上角名片姓名")
	# 名片当前格式是「称号 · Lv.N」；有称号时不能整串相等，只校验等级尾段。
	Check(_badgeLevel != null and str(_badgeLevel.text).ends_with("Lv.%d" % int(_meta.HeroLevel(str(_team[0])))),
		"左上角名片等级")

	var _previousSlot := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "teamProbeSlot"
	Kernel.Saves.LoadGame()
	_meta.SetTeams(["狐灵", "剑客"], ["蚌精"])
	Check(_meta.Team() == ["狐灵", "剑客"], "真实服务写入主队")
	Check(_meta.SplitTeam() == ["蚌精"], "真实服务写入分离队伍")
	Check(_badgeName.text == "狐灵", "队伍变更后名片跟着刷新")
	# 存档已改为上传服务器，本地不再落 saves/*.json；
	# 这里改为校验待上传体里带出了分离队伍，不依赖本地文件。
	var _body: Dictionary = Kernel.Saves.UploadBody()
	Check((_body.get("meta", {}) as Dictionary).get("splitTeam") == ["蚌精"], "分离队伍进入存档体")
	Kernel.Saves.MarkDirty()
	Check(Kernel.Saves.Dirty, "队伍变更标脏待上传")
	Kernel.Saves.SlotId = _previousSlot
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/_team_probe_slot.json"))

	var _fake := FakeMeta.new()
	_fake.heroes = ["h1", "h2", "h3"]
	_fake.TeamIds = ["h1", "h2"]
	_fake.splitIds = ["h3"]
	_panel.set("meta", _fake)
	_panel.set("heroIds", _fake.heroes.duplicate())
	_panel.set("teamIds", _fake.TeamIds.duplicate())
	_panel.set("splitIds", _fake.splitIds.duplicate())
	Check(bool(_panel.call("CanDropAt", Vector2.ZERO, {"heroId": "h3"}, "team", 1)), "分队角色可拖进主队")
	_panel.call("DropAt", Vector2.ZERO, {"heroId": "h3"}, "team", 1)
	Check(_fake.TeamIds == ["h1", "h3", "h2"], "拖进主队按落点插入")
	Check(_fake.splitIds.is_empty(), "拖走后从分离队伍移除")

	_fake.TeamIds = ["a", "b", "c", "d", "e", "f"]
	_fake.splitIds = ["g"]
	_panel.set("teamIds", _fake.TeamIds.duplicate())
	_panel.set("splitIds", _fake.splitIds.duplicate())
	Check(not bool(_panel.call("CanDropAt", Vector2.ZERO, {"heroId": "g"}, "team", 0)), "主队满 6 人拒绝外来角色")
	Check(bool(_panel.call("CanDropAt", Vector2.ZERO, {"heroId": "a"}, "team", 4)), "队内换位不受满员限制")

	_panel.call("DropAt", Vector2.ZERO, {"heroId": "a"}, "pool", 0)
	Check(not _fake.TeamIds.has("a"), "拖回卡池即卸下")
	Check(_fake.writes == 2, "每次落点只写一次队伍数据")
	Finish()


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


func Check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("[CHECK] OK  ", label)
	else:
		failed += 1
		print("[CHECK] FAIL ", label)


func Finish() -> void:
	print("[TEAM_PROBE] checks=%d failed=%d" % [checks, failed])
	get_tree().quit(1 if failed > 0 else 0)
