extends Node

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready() -> void:
	runProbe.call_deferred()


func runProbe() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var characterView = load("res://Assets/Resources/UI/Views/CharacterView.tscn") as PackedScene
	checkResult(characterView != null and characterView.can_instantiate(), "character view loads shared balance display")
	Kernel.Account.uid = -int(Time.get_ticks_usec()) - 1000
	Kernel.Account.token = "probe"
	var config: Dictionary = Kernel.Config.LoadJson("res://Assets/Config/game.json")
	config["debug"]["craftTestSeed"] = false
	Kernel.Saves.FeatherAuthorityOverride = "local"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.hydrated = true
	Kernel.Saves.offline = true
	Kernel.Roster.prepareLoadedCharacters(false)
	var first: Dictionary = Kernel.Roster.Create("剑客", "剑客")
	var second: Dictionary = Kernel.Roster.Create("蚌精", "蚌精")
	var firstId := str(first["id"])
	var secondId := str(second["id"])
	Kernel.Roster.Select(firstId)
	Kernel.Roster.startFreshCharacter(firstId)
	DataMgr.Instance.AddItem("玄铁甲粗胚", 3)
	DataMgr.Instance.AddCurrency("shard", 7)
	DataMgr.Instance.AddCurrency("gold", 40)
	DataMgr.Instance.AddCurrency("feather", 12)
	DataMgr.Instance.AddItem("羽毛", 5)
	Kernel.Saves.Data["meta"]["heroes"]["狐灵"] = {"level": 2, "exp": 0}
	Kernel.Saves.Data["meta"]["team"] = ["剑客", "狐灵"]
	Kernel.Saves.Data["flags"]["firstFlag"] = true
	Kernel.Saves.Data["battlefield"]["cleared"] = ["firstBattle"]
	Kernel.Roster.SetCharacterQuests({"firstQuest": 1})
	var gold: int = DataMgr.Instance.GetCurrency("gold")
	var feather: int = DataMgr.Instance.GetCurrency("feather")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	checkResult(DataMgr.Instance.CountItem("玄铁甲粗胚") == 0, "second has no first inventory")
	checkResult(Kernel.Saves.Data["meta"]["team"] == ["蚌精"], "second has independent team")
	checkResult(DataMgr.Instance.GetCurrency("shard") == 30, "other currencies start separately")
	checkResult(DataMgr.Instance.GetCurrency("gold") == gold and DataMgr.Instance.GetCurrency("feather") == feather, "gold and feather shared")
	checkResult(DataMgr.Instance.CountItem("羽毛") == feather, "feather item uses shared balance")
	checkResult(not Kernel.Saves.Data["flags"].has("firstFlag") and Kernel.Roster.CharacterQuests().is_empty(), "flags and quests isolated")
	checkResult(not Kernel.Saves.Data["battlefield"]["cleared"].has("firstBattle"), "battle progress isolated")
	DataMgr.Instance.AddItem("疾风靴粗胚", 2)
	DataMgr.Instance.AddCurrency("shard", 4)
	DataMgr.Instance.SpendCurrency("gold", 5)
	DataMgr.Instance.SpendCurrency("feather", 2)
	DataMgr.Instance.TakeItem("羽毛", 1)
	Kernel.Saves.MarkDirty()
	var body: Dictionary = Kernel.Saves.UploadBody()
	Kernel.Saves.Data = body.duplicate(true)
	Kernel.Saves.Migrate()
	checkResult(Kernel.Roster.CurrentId() == secondId and DataMgr.Instance.CountItem("疾风靴粗胚") == 2, "second survives save reload")
	Kernel.Roster.Select(firstId)
	Kernel.Roster.startFreshCharacter(firstId)
	checkResult(DataMgr.Instance.CountItem("玄铁甲粗胚") == 3 and DataMgr.Instance.CountItem("疾风靴粗胚") == 0, "first inventory restored independently")
	checkResult(Kernel.Saves.Data["meta"]["team"] == ["剑客", "狐灵"], "first team restored")
	checkResult(DataMgr.Instance.GetCurrency("shard") == 37, "first personal currency restored")
	checkResult(DataMgr.Instance.GetCurrency("gold") == gold - 5 and DataMgr.Instance.GetCurrency("feather") == feather - 3, "shared spending visible to first")
	checkResult(Kernel.Saves.Data["flags"].get("firstFlag", false) and Kernel.Roster.CharacterQuests().has("firstQuest"), "first flags and quests restored")
	# D4: battlefield 不进入 characterState / 上传体，切角色时重置为空内存结构。
	checkResult(not Kernel.Saves.Data["battlefield"]["cleared"].has("firstBattle"), "battlefield excluded from characterState (D4)")
	var state: Dictionary = Kernel.Roster.characterState(firstId)
	checkResult(not (state["profile"]["currencies"] as Dictionary).has("gold") and not (state["profile"]["currencies"] as Dictionary).has("feather"), "shared balances excluded from character state")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	checkResult(DataMgr.Instance.CountItem("疾风靴粗胚") == 2 and DataMgr.Instance.GetCurrency("shard") == 34, "second retains own changes")
	var legacy: Dictionary = Kernel.Saves.DefaultData()
	legacy["version"] = 4
	legacy["profile"]["name"] = firstId
	legacy["profile"]["currencies"]["feather"] = 4
	legacy["meta"]["currentCharacter"] = firstId
	var oldSecond: Dictionary = Kernel.Roster.characterState(secondId)
	oldSecond["board"] = [{"defId": "羽毛", "qty": 3}]
	legacy["meta"]["characters"] = [first, {"id": secondId, "hero": "蚌精", "campState": oldSecond}]
	legacy["board"] = [{"defId": "羽毛", "qty": 5}]
	Kernel.Saves.Data = legacy
	Kernel.Saves.Migrate()
	checkResult(DataMgr.Instance.GetCurrency("feather") == 12, "legacy feather stacks migrate once")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	checkResult(DataMgr.Instance.CountItem("羽毛") == 12, "migrated feather balance shared")
	Kernel.Saves.Migrate()
	checkResult(DataMgr.Instance.GetCurrency("feather") == 12, "migration is idempotent")
	print("characterIsolationProbe failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
