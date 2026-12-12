extends SceneTree

## 制作面板工作台探针：没有能力禁用，获得能力后刷新并可制作。

const WORLD_SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")


class FakeData:
	var tables := {}
	var counts := {}
	var learned: Array = []
	var added: Array = []

	func Table(name: String) -> Variant:
		return tables.get(name, [])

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
		return {"name": id, "tag": id, "category": "equipment", "icon": ""}


class FakeUI:

	func IsViewOpen(_viewId: StringName) -> bool:
		return false

	func OpenPopup(_viewId: StringName, _args: Dictionary = {}, _modal: bool = false) -> void:
		pass

	func NotifyViewClosing(_view, _result: Dictionary = {}) -> void:
		pass


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _data := FakeData.new()
	_data.learned = ["bpSword"]
	_data.counts = {"iron": 2}
	_data.tables = {"forgeRecipes": [{
		"id": 1,
		"tag": "forgeSword",
		"name": "铁剑",
		"door": "forge",
		"output": {"sword": 1},
		"materials": {"iron": 2},
		"blueprint": "bpSword",
		"durationSeconds": 0.05,
		"workbench": "anvil",
	}]}
	DataMgr.Bind(_data)

	var _sim = WORLD_SIM_SCRIPT.new()
	_sim.Setup({"seed": 123})
	var _adventureServiceScript = load("res://Assets/Scripts/Adventure/AdventureService.gd")
	var _service = _adventureServiceScript.new()
	_service.BindWorldSim(_sim)
	AdventureMgr.Bind(_service)

	var _scene: PackedScene = load("res://Assets/Resources/UI/Craft/CraftView.tscn")
	var _view = _scene.instantiate()
	root.add_child(_view)
	_view.Open({}, FakeUI.new())
	_view.call("SelectDoor", "forge")
	var _button: Button = _view.get("craftButton")
	_ok = _ok and _button != null and _button.disabled

	_service.AddCraftCapability("anvil")
	var _kernel = root.get_node_or_null("Kernel")
	if _kernel != null:
		_kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "probe"})
	_ok = _ok and _button != null and not _button.disabled
	if _button != null and not _button.disabled:
		_view.call("StartCraft")
		await create_timer(0.2).timeout
	_ok = _ok and int(_data.counts.get("iron", -1)) == 0
	_ok = _ok and _data.added.size() == 1 and str(_data.added[0].get("id", "")) == "sword"

	_view.Close()
	AdventureMgr.Unbind(_service)
	DataMgr.Unbind(_data)
	print("CRAFT_WORKBENCH_UI_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
