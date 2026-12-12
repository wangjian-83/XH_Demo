extends SceneTree



const MATERIALS := [
	"matReusableParts", "matArcaneDust", "matVeiledCrystal", "matIron", "matLeather",
	"matLinen", "matLinenBolt", "matCoarseThread", "matSilk", "matFineThread",
	"matDreamDust", "matStarRuby", "matRuneThread", "matPeacebloom", "matSilverleaf",
	"matBriarthorn", "matMageroyal", "matStranglekelp", "matEmptyVial", "matRoyalRuby",
]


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
	var _kernel = root.get_node_or_null("Kernel")
	if _kernel == null:
		quit(1)
		return
	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _metaServiceScript = load("res://Assets/Scripts/Meta/MetaService.gd")
	var _data = _dataServiceScript.new()
	if not _data.Setup(FakeModule.new()):
		quit(1)
		return
	DataMgr.Bind(_data)
	var _meta = _metaServiceScript.new()
	if not _meta.Setup(FakeModule.new()):
		quit(1)
		return
	MetaMgr.Bind(_meta)

	var _uiModuleScript = load("res://Assets/Scripts/UI/Module.gd")
	var _uiModule = _uiModuleScript.new()
	_uiModule.Configure(_kernel, {"id": "ui", "deps": []})
	root.add_child(_uiModule)
	if not _uiModule.Setup() or not _uiModule.Activate():
		quit(1)
		return
	var _host = (load("res://Assets/Scripts/Adventure/NpcDialogueHost.gd") as GDScript).new()
	root.add_child(_host)
	_host.Setup()
	var _popupRoot: Node = UIMgr.Instance.get_node_or_null("UILayer_popup/Root")

	var _before := {}
	for _tag in MATERIALS:
		_before[_tag] = int(_data.CountItem(_tag))
	_kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": "npcHerbMaster", "name": "百草堂·沈药师", "object": {},
	})
	await process_frame
	var _dialogueView: Node = _popupRoot.get_node_or_null("DialogueView")
	if _dialogueView == null:
		_ok = false
	else:
		_dialogueView.call("OnOption", 1)
		await process_frame
	for _tag in MATERIALS:
		if int(_data.CountItem(_tag)) != int(_before[_tag]) + 20:
			printerr("材料领取数量不对：%s %d -> %d" % [_tag, _before[_tag], _data.CountItem(_tag)])
			_ok = false

	_kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": "npcHerbMaster", "name": "百草堂·沈药师", "object": {},
	})
	await process_frame
	_dialogueView = _popupRoot.get_node_or_null("DialogueView")
	if _dialogueView == null:
		_ok = false
	else:
		_dialogueView.call("OnOption", 2)
		await process_frame
	var _unlocked: Array = _meta.Meta().get("unlockedSkills", [])
	_ok = _ok and _unlocked.has("6")

	_kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": "npcHerbMaster", "name": "百草堂·沈药师", "object": {},
	})
	await process_frame
	_dialogueView = _popupRoot.get_node_or_null("DialogueView")
	if _dialogueView == null:
		_ok = false
	else:
		_dialogueView.call("OnOption", 2)
		await process_frame
	_unlocked = _meta.Meta().get("unlockedSkills", [])
	_ok = _ok and _unlocked.size() == 1

	print("NPC_TEST_REWARDS_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
