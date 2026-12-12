extends Node

## 战斗名单探针：当前队伍全员都要上阵，同时保留“世界出场 = 队长 + 分离队员”的旧规则。

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _meta = Kernel.GetService("meta")

	var _party: Array = _meta.BuildWorldParty()
	Check(_party.size() == 3, "默认当前队伍 3 人全部上阵（实际 %d）" % _party.size())
	Check(UnitIds(_party) == ["剑客", "蚌精", "狐灵"],
		"上阵顺序按当前队伍顺序（%s）" % str(UnitIds(_party)))
	Check(_meta.WorldRoster() == ["剑客"], "世界出场仍是队长 + 分离队员（默认只有队长）")

	var _battleService = BATTLE_SERVICE_SCRIPT.new()
	var _resolved: Dictionary = _battleService.ResolveRequestTeams({"enemies": ["1"], "level": 1}, _meta)
	Check((_resolved.get("party", []) as Array).size() == 3,
		"战斗服务实际解析出当前队伍 3 人（实际 %d）" % (_resolved.get("party", []) as Array).size())

	_meta.SetTeams(["剑客"], ["蚌精", "狐灵"])
	_party = _meta.BuildWorldParty()
	Check(_party.size() == 3, "队长 + 分离队员也都上阵（实际 %d）" % _party.size())
	Check(UnitIds(_party) == ["剑客", "蚌精", "狐灵"],
		"分离队员继续参战（%s）" % str(UnitIds(_party)))
	Check(_meta.WorldRoster() == ["剑客", "蚌精", "狐灵"],
		"世界出场规则未被改动")

	_meta.SetTeams(["剑客", "蚌精"], ["狐灵"])
	_party = _meta.BuildWorldParty()
	Check(UnitIds(_party) == ["剑客", "蚌精", "狐灵"],
		"当前队伍两人 + 分离一人全部上阵（%s）" % str(UnitIds(_party)))
	Check(_meta.WorldRoster() == ["剑客", "狐灵"],
		"世界只显示队长和分离队员")

	_meta.Meta()["heroes"]["蚌精"]["hp"] = 0.0
	_party = _meta.BuildWorldParty()
	Check(UnitIds(_party) == ["剑客", "狐灵"], "0 血角色仍不参战")
	Finish()


func UnitIds(party: Array) -> Array:
	var _ids: Array = []
	for _unit in party:
		_ids.append(str((_unit as Dictionary).get("heroId", "")))
	return _ids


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