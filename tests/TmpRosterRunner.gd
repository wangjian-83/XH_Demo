extends Node

## 离开世界探针 v8：进世界加载完成后走统一收尾，应回到角色选择页（场景页）。

func _ready() -> void:
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _store := SaveStore.new()
	_store.name = "ProbeSaveStore"
	get_tree().root.add_child(_store)
	await get_tree().process_frame
	_store.Backend = null
	var _roster: Node = load("res://Assets/Scripts/Core/save/CharacterRoster.gd").new()
	_roster.name = "ProbeRoster"
	get_tree().root.add_child(_roster)
	_roster.Setup(_store)
	_roster.Create("剑客", "剑客")

	var _bootOk: bool = await Kernel.Boot()
	print("BOOT ok=", _bootOk)
	Kernel.Roster.Setup(_store)

	# 探针自己就是启动场景（current_scene）：change_scene 会把 current_scene 释放掉，
	# 探针协程会跟着断。先把自己从 current_scene 槽摘下来（仍挂在 root 下），切场景不影响探针。
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	Kernel.Scene.NextPayload = {}
	await Kernel.Scene.ChangeScene(ConstDefine.SCENE_CHARACTER_SELECT)
	await get_tree().process_frame
	await get_tree().process_frame
	var _view: Control = get_tree().current_scene
	(_view.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	(_view.get_node("%EnterSceneBtn") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	print("ENTER path=", Kernel.Scene.CurrentPath.get_file())

	var _worldLoaded := false
	var _deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		var _cur := get_tree().current_scene
		if _cur != null and bool(_cur.get("loaded")):
			_worldLoaded = true
			break
	print("WORLD loaded=", _worldLoaded)
	var _worldNode: Node = get_tree().current_scene

	# 走统一收尾（离开/返回共用）
	_worldNode.call("EndRunAndBack")
	var _left := false
	var _deadline2 := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < _deadline2:
		await get_tree().process_frame
		if str(Kernel.Scene.CurrentPath) == ConstDefine.SCENE_CHARACTER_SELECT:
			_left = true
			break
	print("LEAVE path=", Kernel.Scene.CurrentPath.get_file(), " expect_select=", _left)
	await get_tree().process_frame
	await get_tree().process_frame
	var _backView: Control = get_tree().current_scene
	var _scenePageVisible: bool = (_backView.get_node("%SceneSelectPage") as Control).visible
	var _saves: int = (_backView.get_node("%SaveCellBox") as VBoxContainer).get_child_count()
	print("BACK scene_page=", _scenePageVisible, " save_cells=", _saves)
	print("RESULT_DONE")
	get_tree().quit(0)
