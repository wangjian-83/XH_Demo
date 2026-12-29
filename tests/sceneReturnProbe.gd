extends Node

const runSnapshot := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const worldSnapshot := preload("res://Assets/Scripts/Adventure/WorldSnapshot.gd")
const exitResumeStore := preload("res://Assets/Scripts/Adventure/ExitResumeStore.gd")

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready() -> void:
	for path in [
		"res://Assets/Scripts/Boot/Login.gd",
		"res://Assets/Scripts/UI/CharacterSelectView.gd",
		"res://Assets/Scripts/Adventure/WorldLoader.gd",
		"res://Assets/Scripts/Adventure/WorldView.gd",
		"res://Assets/Scripts/Adventure/AdventureService.gd",
	]:
		var script = load(path)
		checkResult(script != null and script.can_instantiate(), "load " + path)

	var oldData := Kernel.Saves.Data
	var oldUid := Kernel.Account.uid
	Kernel.Account.uid = -987654321
	var suffix := str(Time.get_ticks_usec())
	var firstId := "probeFirst" + suffix
	var secondId := "probeSecond" + suffix
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Data["meta"]["characters"] = [
		{"id": firstId, "hero": "first"}, {"id": secondId, "hero": "second"},
	]
	Kernel.Saves.Data["meta"]["currentCharacter"] = firstId
	Kernel.Roster.startFreshCharacter(firstId)
	Kernel.Saves.Data["inventory"] = [{"id": "firstItem", "qty": 3}]
	var first = runSnapshot.new(Kernel.Account.uid, firstId, true)
	var second = runSnapshot.new(Kernel.Account.uid, secondId, true)
	var automatic = runSnapshot.new(Kernel.Account.uid, firstId)
	first.Clear()
	second.Clear()
	automatic.Clear()
	var service = load("res://Assets/Scripts/Adventure/AdventureService.gd").new()
	var ordinary := {"v": 1, "uid": Kernel.Account.uid, "characterId": firstId, "atSceneSelect": true}
	checkResult(automatic.Save(ordinary), "ordinary snapshot stored separately")
	checkResult(service.runForCharacter(firstId).is_empty(), "ordinary snapshot cannot resume from camp")
	checkResult(not first.Save(ordinary), "home store rejects unmarked record")
	checkResult(not first.Save({"v": 1, "uid": Kernel.Account.uid, "characterId": secondId, "returnHome": true}), "home store rejects another owner")
	var host := {
		"isLoaded": func() -> bool: return true,
		"roomMode": func() -> bool: return false,
		"map": func() -> Dictionary: return {"width": 2, "height": 2, "tiles": [[1, 1], [1, 1]]},
		"mapSize": func() -> Vector2i: return Vector2i(2, 2),
		"heroCell": func() -> Vector2i: return Vector2i(1, 1),
		"accountUid": func() -> int: return -987654321,
	}
	var module = worldSnapshot.new()
	add_child(module)
	module.Setup(host, first, true)
	module.Activate()
	module.Teardown()
	checkResult(first.Load().is_empty(), "teardown does not create home record")
	module.Setup(host, first, true)
	checkResult(module.Take(false).is_empty(), "new game never loads home record")
	var prepared: Dictionary = module.prepareHomeRecord()
	var written: bool = await module.writeHomeRecord(prepared)
	checkResult(written and not first.Load().is_empty(), "background home snapshot write completes")
	checkResult(module.saveForHome(), "explicit home save")
	checkResult(not service.runForCharacter(firstId).is_empty(), "owner can resume")
	checkResult(service.runForCharacter(secondId).is_empty(), "other character cannot resume")
	Kernel.Roster.Select(secondId)
	Kernel.Saves.Data["inventory"] = [{"id": "secondItem", "qty": 8}]
	checkResult(not module.saveForHome(), "world owner cannot be reassigned")
	checkResult(module.Take(true).is_empty(), "wrong current character cannot load")
	checkResult(Kernel.Roster.startFreshCharacter(secondId), "start second character separately")
	checkResult(Kernel.Saves.Data["inventory"] != [{"id": "firstItem", "qty": 3}], "new character does not inherit inventory")
	var firstRecord: Dictionary = service.runForCharacter(firstId)
	checkResult(not Kernel.Roster.restoreCharacterState(secondId, firstRecord.get("characterState", {})), "reject mismatched character state")
	checkResult(Kernel.Roster.Select(firstId), "select exact owner")
	var record: Dictionary = service.runForCharacter(firstId)
	checkResult(Kernel.Roster.restoreCharacterState(firstId, record.get("characterState", {})), "restore owner state")
	checkResult(Kernel.Saves.Data["inventory"][0]["id"] == "firstItem", "restore matching inventory")
	checkResult(not module.Take(true).is_empty(), "load matching home record")
	module.markPlaying()
	checkResult(service.runForCharacter(firstId).is_empty(), "resume consumes home record")
	checkResult(module.saveForExit(), "direct exit saves separate world record")
	checkResult(service.runForCharacter(firstId).is_empty(), "exit record does not enable camp resume")
	checkResult(exitResumeStore.LoadRecord(Kernel.Account.uid).get("characterId") == firstId, "exit pointer identifies exact owner")
	var _staleRev := int(DataMgr.Instance.Saves.SaveRev) + 1 if DataMgr.IsLive() and DataMgr.Instance.Saves != null else 99
	checkResult(exitResumeStore.StampSaveRev(Kernel.Account.uid, _staleRev), "stamp saveRev succeeds after local flush")
	checkResult(exitResumeStore.LoadRecord(Kernel.Account.uid, _staleRev).get("characterId") == firstId, "stamped exit pointer matches post-flush saveRev")
	checkResult(exitResumeStore.LoadRecord(Kernel.Account.uid, _staleRev + 1).is_empty(), "stale exit pointer discarded when cloud saveRev is newer")
	checkResult(module.saveForExit(), "re-save exit record after stale check")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	var exitRecord := exitResumeStore.Prepare(Kernel.Account.uid)
	checkResult(not exitRecord.is_empty() and Kernel.Roster.CurrentId() == firstId, "login prepares exact exiting character")
	checkResult(Kernel.Saves.Data["inventory"][0]["id"] == "firstItem", "exit restores character inventory")
	var exitWorld: Dictionary = module.Take(true, true)
	checkResult(runSnapshot.CellOf(exitWorld.get("hero")) == Vector2i(1, 1), "exit restores world position")
	module.markPlaying()
	checkResult(exitResumeStore.LoadRecord(Kernel.Account.uid).is_empty(), "successful exit resume consumes pointer")
	module.queue_free()
	automatic.Clear()
	first.Clear()
	second.Clear()
	Kernel.Saves.Data = oldData
	Kernel.Account.uid = oldUid
	print("sceneReturnProbe failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
