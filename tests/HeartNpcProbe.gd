extends Node

## 心法 NPC 探针：两个 NPC 行 / 对话事件编辑器校验 / 世界组配置 / 对话奖励「心法(manual)」只教对话的队长。
## 运行：godot --headless --path . res://tests/HeartNpcProbe.tscn

const GRAPH_STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")
const NPC_HOST := preload("res://Assets/Scripts/Adventure/NpcDialogueHost.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	CheckData()
	await CheckRuntime()
	Finish()


func CheckData() -> void:
	var _npcs: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/npcs.json"))
	var _ids := {}
	if _npcs is Array:
		for _raw in (_npcs as Array):
			if _raw is Dictionary:
				_ids[str((_raw as Dictionary).get("id", ""))] = _raw
	Check(_ids.has("npcHeartGrant") and _ids.has("npcHeartTeach"), "人物表有传功长老/武学师父两行")
	Check(_ids.has("npcHeartGrant") and str((_ids["npcHeartGrant"] as Dictionary).get("dialogue", "")) == "npcHeartGrant" \
		and _ids.has("npcHeartTeach") and str((_ids["npcHeartTeach"] as Dictionary).get("dialogue", "")) == "npcHeartTeach",
		"两个 NPC 绑定了各自对话")
	var _store = GRAPH_STORE.new()
	for _pair in [["npcHeartGrant", "grantHeart", "流云心法"], ["npcHeartTeach", "teachHeart", "碧木心法"]]:
		var _tag := str(_pair[0])
		var _triggerId := str(_pair[1])
		var _heartId := str(_pair[2])
		var _loaded: Dictionary = _store.LoadFile("res://Assets/Config/data/dialogues/%s.json" % _tag)
		Check(not _loaded.is_empty() and _store.Validate(_loaded).is_empty(), "对话 %s 通过事件编辑器校验" % _tag)
		var _trigger: Dictionary = (_loaded.get("EditorTriggers", {}) as Dictionary).get(_triggerId, {})
		var _rewards: Array = _trigger.get("Rewards", [])
		var _hasManual := false
		for _reward in _rewards:
			if _reward is Dictionary and str((_reward as Dictionary).get("Type", "")) == "manual" \
					and str((_reward as Dictionary).get("Id", "")) == _heartId:
				_hasManual = true
		Check(_hasManual, "对话 %s 的 %s 配了心法奖励 %s" % [_tag, _triggerId, _heartId])
	var _world: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Resources/MapData/world.json"))
	var _groupOk := false
	if _world is Dictionary:
		for _raw in ((_world as Dictionary).get("groups", []) as Array):
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_heart_npcs":
				var _names: Array = []
				for _el in ((_raw as Dictionary).get("elements", []) as Array):
					if _el is Dictionary and str((_el as Dictionary).get("kind", "")) == "npc":
						_names.append(str((_el as Dictionary).get("npc", "")))
				_groupOk = _names.has("npcHeartGrant") and _names.has("npcHeartTeach")
	Check(_groupOk, "世界模板 groups 里有 grp_heart_npcs 两个 NPC")


func CheckRuntime() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _meta = Kernel.GetService("meta")
	_meta.EnsureStructure()
	var _host = NPC_HOST.new()
	add_child(_host)
	await get_tree().process_frame
	# 对话 npcHeartTeach：主控角色狐灵对话 → 狐灵学碧木心法，队长剑客不受影响
	var _teachDoc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/dialogues/npcHeartTeach.json"))
	_host.set("ControlledId", "狐灵")
	_host.call("RunTrigger", _teachDoc, "teachHeart")
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("狐灵") as Array).has("碧木心法"), "与武学师父对话后对话队长（狐灵）学会碧木心法")
	Check(not (_meta.HeroHeartMethods("剑客") as Array).has("碧木心法"), "队伍队长（剑客）不代学")
	# 对话 npcHeartGrant：无主控 → 回退队伍队长剑客学流云心法
	var _grantDoc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/dialogues/npcHeartGrant.json"))
	_host.set("ControlledId", "")
	_host.call("RunTrigger", _grantDoc, "grantHeart")
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("剑客") as Array).has("流云心法"), "与传功长老对话后队伍队长（剑客）学会流云心法")
	# 重复学习被拒、不崩溃
	_host.set("ControlledId", "狐灵")
	_host.call("RunTrigger", _teachDoc, "teachHeart")
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("狐灵") as Array).size() == 1, "重复学习不增加条目")
	_host.queue_free()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
