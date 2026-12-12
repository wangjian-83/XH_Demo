extends Node

## 端到端探针：按角色选择页的真实场景档（user://scenes/scene_<尺寸>.json）进图，
## 核对编辑器模板里的组是否真的落成 NPC/组物件。带 --seed= 时不读跑局快照。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://Temp/probe_world_scene_entry.tscn -- --seed=777

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SCENE_PATH_FMT := "user://scenes/scene_%d.json"

var size := 1024


func _ready() -> void:
	ParseArgs()
	call_deferred("Run")


func ParseArgs() -> void:
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--size="):
			size = maxi(16, int(_text.trim_prefix("--size=")))


func Run() -> void:
	get_tree().create_timer(360.0).timeout.connect(func() -> void:
		print("SCENEENTRY WATCHDOG TIMEOUT")
		get_tree().quit(1))
	Kernel.Saves.SlotId = "sceneEntryProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	print("SCENEENTRY boot=", _bootOk, " size=", size, " display=", DisplayServer.get_name())
	var _scenePath := SCENE_PATH_FMT % size
	if not FileAccess.file_exists(_scenePath):
		print("SCENEENTRY FAIL 场景档不存在 " + _scenePath)
		get_tree().quit(1)
		return
	AdventureMgr.Instance.SetPendingMapPath(_scenePath)
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("SCENEENTRY FAIL world scene load")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.name = "sceneEntryProbeHost"
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _started := Time.get_ticks_msec()
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() - _started < 300000:
		await get_tree().process_frame
	var _loaded := bool(_view.get("loaded"))
	var _map: Dictionary = _view.get("map") if _loaded else {}
	var _objects: Array = _map.get("objects", [])
	var _npcs := 0
	var _grouped := 0
	var _groupNpcs := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _groupId := str(_obj.get("group", ""))
		if str(_obj.get("type", "")) == "npc":
			_npcs += 1
			if not _groupId.is_empty():
				_groupNpcs += 1
		if not _groupId.is_empty():
			_grouped += 1
	print("SCENEENTRY loaded=%s ms=%d size=%dx%d objects=%d npcs=%d group_npcs=%d grouped=%d" % [
		str(_loaded), Time.get_ticks_msec() - _started, int(_map.get("width", 0)),
		int(_map.get("height", 0)), _objects.size(), _npcs, _groupNpcs, _grouped])
	for _raw in _objects:
		if _raw is Dictionary and not str((_raw as Dictionary).get("group", "")).is_empty():
			var _obj: Dictionary = _raw
			print("SCENEENTRY GROUP_OBJ %s %s group=%s (%d,%d)" % [
				str(_obj.get("type", "")), str(_obj.get("variant", "")),
				str(_obj.get("group", "")),
				int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
	get_tree().quit(0)
