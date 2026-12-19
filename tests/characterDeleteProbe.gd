extends Node

const snapshotScript := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const worldSnapshot := preload("res://Assets/Scripts/Adventure/WorldSnapshot.gd")
const selectScene := preload("res://Assets/Resources/UI/Views/CharacterSelectView.tscn")

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready() -> void:
	var oldData := Kernel.Saves.Data
	var oldUid := Kernel.Account.uid
	var oldOffline := Kernel.Saves.offline
	var oldDirty := Kernel.Saves.Dirty
	Kernel.Saves.offline = true
	Kernel.Account.uid = -135792468
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var first: Dictionary = Kernel.Roster.Create("剑客", "probeFirst%d" % Time.get_ticks_usec())
	var second: Dictionary = Kernel.Roster.Create("剑客", "probeSecond%d" % Time.get_ticks_usec())
	var firstId := str(first["id"])
	var secondId := str(second["id"])
	var firstStore = snapshotScript.new(Kernel.Account.uid, firstId, true)
	var secondStore = snapshotScript.new(Kernel.Account.uid, secondId, true)
	var host := {
		"isLoaded": func() -> bool: return true,
		"roomMode": func() -> bool: return false,
		"map": func() -> Dictionary: return {"width": 2, "height": 2, "tiles": [[1, 1], [1, 1]]},
		"mapSize": func() -> Vector2i: return Vector2i(2, 2),
		"heroCell": func() -> Vector2i: return Vector2i(1, 1),
		"accountUid": func() -> int: return -135792468,
	}
	Kernel.Roster.Select(firstId)
	Kernel.Roster.startFreshCharacter(firstId)
	var module = worldSnapshot.new()
	add_child(module)
	module.Setup(host, firstStore, true)
	checkResult(module.saveForHome(), "first home record saved")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	module.Setup(host, secondStore, true)
	checkResult(module.saveForHome(), "second home record saved")
	module.Teardown()
	var view = selectScene.instantiate()
	add_child(view)
	view.rebuildSaveCells(secondId)
	checkResult(view.selectedSaveId == secondId and not view.deleteCharacterButton.disabled, "selected role can be deleted")
	await view.deleteSelectedCharacter(secondId)
	checkResult(not Kernel.Roster.isUniqueId(secondId), "selected role removed")
	checkResult(Kernel.Roster.isUniqueId(firstId) and not firstStore.Load().is_empty(), "other role and map preserved")
	checkResult(secondStore.Load().is_empty() and not secondStore.cache.Exists(), "selected role map removed")
	checkResult(Kernel.Roster.CurrentId().is_empty(), "deleted active role cleared")
	checkResult(view.selectedSaveId == firstId, "remaining role selected")
	var replacement: Dictionary = Kernel.Roster.Create("剑客", str(secondId).left(str(secondId).rfind("_")))
	checkResult(str(replacement["id"]) != secondId, "deleted id is never reused")
	Kernel.Roster.Select(firstId)
	var state: Dictionary = Kernel.Roster.captureCharacterState(firstId)
	checkResult(not Kernel.Roster.restoreCharacterState(secondId, state), "deleted role cannot receive other data")
	await view.deleteSelectedCharacter(firstId)
	checkResult(firstStore.Load().is_empty() and not firstStore.cache.Exists(), "first role map removed")
	view.queue_free()
	module.queue_free()
	firstStore.Clear()
	secondStore.Clear()
	Kernel.Saves.Data = oldData
	Kernel.Account.uid = oldUid
	Kernel.Saves.offline = oldOffline
	Kernel.Saves.Dirty = oldDirty
	print("characterDeleteProbe failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
