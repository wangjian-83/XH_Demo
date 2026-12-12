extends SceneTree

## NPC 对话宿主接线编译检查：宿主/模块/provider/world_view/话题表全部可加载。


func _initialize() -> void:
	var _ok := true
	var _scripts := [
		"res://Assets/Scripts/Adventure/NpcDialogueHost.gd",
		"res://Assets/Scripts/Adventure/Module.gd",
		"res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd",
		"res://Assets/Scripts/Adventure/WorldView.gd",
		"res://Assets/Scripts/Core/events/Topics.gd",
		"res://Assets/Scripts/UI/Module.gd",
		"res://Assets/Scripts/UI/views/NpcShopView.gd",
		"res://Assets/Scripts/UI/views/LearnListView.gd",
		"res://Assets/Scripts/Adventure/InteractionService.gd",
	]
	for _path in _scripts:
		var _script = load(_path)
		if _script == null:
			printerr("加载失败: ", _path)
			_ok = false
		elif _script is GDScript and not (_script as GDScript).can_instantiate():
			printerr("编译失败: ", _path)
			_ok = false
	print("NPC_HOST_COMPILE_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)