extends SceneTree




class FakeModule:

	func Saves():
		var _kernel = Engine.get_main_loop().root.get_node_or_null("Kernel")
		return _kernel.Saves if _kernel != null else null

	func Assets():
		var _kernel = Engine.get_main_loop().root.get_node_or_null("Kernel")
		return _kernel.Assets if _kernel != null else null

	func Events():
		var _kernel = Engine.get_main_loop().root.get_node_or_null("Kernel")
		return _kernel.Events if _kernel != null else null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _metaServiceScript = load("res://Assets/Scripts/Meta/MetaService.gd")
	var _data = _dataServiceScript.new()
	if not _data.setup(FakeModule.new()):
		printerr("DataService.setup 失败")
		quit(1)
		return
	DataMgr.Bind(_data)
	var _meta = _metaServiceScript.new()
	if not _meta.Setup(FakeModule.new()):
		printerr("MetaService.setup 失败")
		quit(1)
		return
	MetaMgr.Bind(_meta)

	var _host = (load("res://Assets/Scripts/Adventure/NpcDialogueHost.gd") as GDScript).new()
	root.add_child(_host)
	_host.setup()

	_host.call("RunReward", {"Rewards": [{"Type": "skill", "Id": "6"}]})
	var _unlocked: Array = _meta.Meta().get("unlockedSkills", [])
	_ok = _ok and _unlocked.has("6")

	_host.call("RunReward", {"Rewards": [{"Type": "skill", "Id": "6"}]})
	_unlocked = _meta.Meta().get("unlockedSkills", [])
	_ok = _ok and _unlocked.size() == 1

	_host.call("RunReward", {"Rewards": [{"Type": "skill", "Id": "9999"}]})
	_unlocked = _meta.Meta().get("unlockedSkills", [])
	_ok = _ok and _unlocked.size() == 1 and not _unlocked.has("9999")

	print("EVENT_SKILL_REWARD_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
