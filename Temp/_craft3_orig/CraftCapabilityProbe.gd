extends SceneTree

## 工作台能力探针：配方校验与执行都必须以本场能力为准。

const RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")


class FakeData:
	func IsRecipeLearned(tag: String):
		return IsRecipeLearned(tag)

	func CountItem(id: String):
		return CountItem(id)

	func TakeItem(id: String, qty: int):
		TakeItem(id, qty)

	func AddItem(id: String, qty: int):
		return AddItem(id, qty)

	func Item(id: String):
		return Item(id)

	extends RefCounted
	var counts := {}
	var learned: Array = []
	var added: Array = []

	func IsRecipeLearned(tag: String) -> bool:
		return learned.has(tag)

	func CountItem(id: String) -> int:
		return int(counts.get(id, 0))

	func TakeItem(id: String, qty: int) -> bool:
		if int(counts.get(id, 0)) < qty:
			return false
		counts[id] = int(counts.get(id, 0)) - qty
		return true

	func AddItem(id: String, qty: int) -> Dictionary:
		added.append({"id": id, "qty": qty})
		return {"ok": true}

	func Item(id: String) -> Dictionary:
		return {"name": id, "tag": id}


func _initialize() -> void:
	var _ok := true
	var _data := FakeData.new()
	_data.learned = ["bpSword"]
	_data.counts = {"iron": 2}
	var _recipe := {
		"tag": "forgeSword",
		"door": "forge",
		"output": {"sword": 1},
		"materials": {"iron": 2},
		"blueprint": "bpSword",
		"durationSeconds": 1.0,
		"workbench": "anvil",
	}

	var _denied: Dictionary = RULES.Check(_data, _recipe, [])
	_ok = _ok and str(_denied.get("error", "")) == "workbenchMissing"
	var _allowed: Dictionary = RULES.Check(_data, _recipe, ["anvil"])
	_ok = _ok and bool(_allowed.get("ok", false))

	var _runDenied: Dictionary = LANDING_BAG.new().Run(_data, _recipe, [])
	_ok = _ok and str(_runDenied.get("error", "")) == "workbenchMissing"
	_ok = _ok and int(_data.counts.get("iron", -1)) == 2 and _data.added.is_empty()

	var _runAllowed: Dictionary = LANDING_BAG.new().Run(_data, _recipe, ["anvil"])
	_ok = _ok and bool(_runAllowed.get("ok", false))
	_ok = _ok and int(_data.counts.get("iron", -1)) == 0
	_ok = _ok and _data.added.size() == 1 and str(_data.added[0].get("id", "")) == "sword"

	var _worldSimScript = load("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
	var _configuredSim = _worldSimScript.new()
	_configuredSim.Setup({"seed": 123, "CraftCapabilities": ["loom", "", "loom"]})
	_ok = _ok and _configuredSim.CraftCapabilities() == ["loom"]

	var _sim = _worldSimScript.new()
	_sim.Setup({"seed": 123})
	var _initialCaps: Variant = _sim.GetState().get("CraftCapabilities", [])
	_ok = _ok and _initialCaps is Array and (_initialCaps as Array).is_empty()

	var _addCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "add", "capability": "anvil",
	})
	_ok = _ok and bool(_addCap.get("ok", false))
	var _afterAdd: Variant = _sim.GetState().get("CraftCapabilities", [])
	_ok = _ok and _afterAdd is Array and (_afterAdd as Array) == ["anvil"]

	var _duplicateCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "add", "capability": "anvil",
	})
	_ok = _ok and bool(_duplicateCap.get("ok", false))
	var _afterDuplicate: Variant = _sim.GetState().get("CraftCapabilities", [])
	_ok = _ok and _afterDuplicate is Array and (_afterDuplicate as Array) == ["anvil"]

	var _snapshot: Dictionary = _sim.Snapshot()
	var _restored = _worldSimScript.new()
	_restored.Setup({"seed": 123})
	_ok = _ok and bool(_restored.LoadCheckpoint(_snapshot))
	var _restoredCaps: Variant = _restored.GetState().get("CraftCapabilities", [])
	_ok = _ok and _restoredCaps is Array and (_restoredCaps as Array) == ["anvil"]

	var _removeCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "remove", "capability": "anvil",
	})
	_ok = _ok and bool(_removeCap.get("ok", false))
	var _afterRemove: Variant = _sim.GetState().get("CraftCapabilities", [])
	_ok = _ok and _afterRemove is Array and (_afterRemove as Array).is_empty()

	var _clearCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "clear",
	})
	_ok = _ok and bool(_clearCap.get("ok", false))
	var _badCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "unknown", "capability": "anvil",
	})
	_ok = _ok and str(_badCap.get("error", "")) == "badCommand"
	var _emptyCap: Dictionary = _sim.ApplyCommand({
		"kind": "craftCapability", "action": "add", "capability": "  ",
	})
	_ok = _ok and str(_emptyCap.get("error", "")) == "badCommand"
	_ok = _ok and _sim.CraftCapabilities().is_empty()

	var _adventureServiceScript = load("res://Assets/Scripts/Adventure/AdventureService.gd")
	var _service = _adventureServiceScript.new()
	_service.BindWorldSim(_sim)
	_ok = _ok and _service.CraftCapabilities().is_empty()
	_ok = _ok and bool(_service.AddCraftCapability("furnace"))
	_ok = _ok and bool(_service.HasCraftCapability("furnace"))
	_ok = _ok and _sim.HasCraftCapability("furnace")
	_ok = _ok and bool(_service.RemoveCraftCapability("furnace"))
	_ok = _ok and not _sim.HasCraftCapability("furnace")
	_ok = _ok and bool(_service.AddCraftCapability("loom"))
	_ok = _ok and bool(_service.ClearCraftCapabilities())
	_ok = _ok and _sim.CraftCapabilities().is_empty()
	_service.UnbindWorldSim()
	_ok = _ok and _service.CraftCapabilities().is_empty()
	_ok = _ok and not bool(_service.AddCraftCapability("anvil"))

	var _worldSnapshotScript = load("res://Assets/Scripts/Adventure/WorldSnapshot.gd")
	var _snapshotModule = _worldSnapshotScript.new()
	root.add_child(_snapshotModule)
	var _snapshotRestoredCaps: Array = []
	var _snapshotHost := {
		"RoomMode": func() -> bool: return false,
		"IsLoaded": func() -> bool: return true,
		"map": func() -> Dictionary: return {"width": 8, "height": 8, "tiles": [], "objects": []},
		"MapSize": func() -> Vector2i: return Vector2i(8, 8),
		"ObjectStore": func(): return null,
		"ObjectStream": func(): return null,
		"FogLayer": func(): return null,
		"clock": func(): return null,
		"DisasterLayer": func(): return null,
		"HeroCell": func() -> Vector2i: return Vector2i(3, 3),
		"AccountUid": func() -> int: return 0,
		"CraftCapabilities": func() -> Array: return ["anvil"],
		"RestoreCraftCapabilities": func(values: Variant) -> void:
			_snapshotRestoredCaps.clear()
			if values is Array:
				_snapshotRestoredCaps.append_array(values),
	}
	_snapshotModule.Setup(_snapshotHost, null, true)
	var _captured: Dictionary = _snapshotModule.call("CaptureSnapshot")
	_ok = _ok and _captured.get("CraftCapabilities", null) == ["anvil"]
	_snapshotModule.Apply({"CraftCapabilities": ["loom"], "fogW": 8, "fogH": 8})
	_ok = _ok and _snapshotRestoredCaps == ["loom"]
	_snapshotModule.queue_free()

	print("CRAFT_CAPABILITY_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
