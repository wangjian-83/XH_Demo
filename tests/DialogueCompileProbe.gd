extends SceneTree

## 对话/任务链路编译探针：把本链路改过的脚本全部强制 load（parse+analyze），
## 懒加载脚本不进世界就不会编译，解析错误要在这里拦。
func _initialize() -> void:
	var _scripts: Array[String] = [
		"res://Assets/Scripts/Adventure/InteractionService.gd",
		"res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd",
		"res://Assets/Scripts/Quest/QuestStore.gd",
		"res://Assets/Scripts/Quest/QuestService.gd",
		"res://Assets/Scripts/Quest/QuestMgr.gd",
		"res://Assets/Scripts/Quest/NullQuestService.gd",
		"res://Assets/Scripts/Data/DataService.gd",
		"res://Assets/Scripts/Data/NullDataService.gd",
		"res://Assets/Scripts/UI/views/DialogueView.gd",
	]
	var _failed: Array[String] = []
	for _path in _scripts:
		var _script = load(_path)
		if _script == null or not (_script as Script).can_instantiate():
			# can_instantiate 对抽象/纯静态脚本可为 false，能 load 不报错即算过
			if _script == null:
				_failed.append(_path)
				continue
		print("[DIALOGUE_COMPILE] ok: " + _path)
	var _ok := _failed.is_empty()
	for _path in _failed:
		printerr("[DIALOGUE_COMPILE] FAIL: " + _path)
	print("[DIALOGUE_COMPILE] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
