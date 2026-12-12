extends Node

## 端到端探针：真实 world_view 加载后核对 NPC 立绘朝向（art_face）与翻面结果。
## 用法：--headless --path <项目> res://Temp/probe_npc_artface_facing.tscn -- --seed=777

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SCENE_PATH := "user://scenes/scene_1024.json"


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	get_tree().create_timer(360.0).timeout.connect(func() -> void:
		print("ARTFACE WATCHDOG TIMEOUT")
		get_tree().quit(1))
	Kernel.Saves.SlotId = "artfaceProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	print("ARTFACE boot=", _bootOk)
	AdventureMgr.Instance.SetPendingMapPath(SCENE_PATH)
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _started := Time.get_ticks_msec()
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() - _started < 300000:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("ARTFACE FAIL 世界没加载完")
		get_tree().quit(1)
		return
	var _npcView: Node = _view.get("_npc")
	var _units: Dictionary = _npcView.get("npcUnits") if _npcView != null else {}
	print("ARTFACE units=%d" % _units.size())
	var _herb: Dictionary = {}
	for _key in _units.keys():
		var _unit: Dictionary = _units[_key]
		var _row: Dictionary = _unit.get("row", {})
		var _sprite = _unit.get("sprite")
		print("ARTFACE npc=%s art_face=%s faces_right=%s flip=%s" % [
			str(_row.get("id", "")), str(_row.get("artFace", "")),
			str(_unit.get("facesRight", false)),
			str((_sprite as TextureRect).flip_h if _sprite is TextureRect else "?")])
		if str(_row.get("id", "")) == "npcHerbMaster":
			_herb = _unit
	if _herb.is_empty():
		print("ARTFACE FAIL 场上没有沈药师")
		get_tree().quit(1)
		return
	var _herbSprite := _herb.get("sprite") as TextureRect
	_npcView.call("SetNpcFacing", _herb, -1)
	print("ARTFACE 往左走 flip=%s（应为 true：原图朝右，镜像后朝左）" % str(_herbSprite.flip_h))
	var _leftOk := _herbSprite.flip_h
	_npcView.call("SetNpcFacing", _herb, 1)
	print("ARTFACE 往右走 flip=%s（应为 false：原图朝右）" % str(_herbSprite.flip_h))
	var _rightOk := not _herbSprite.flip_h
	print("ARTFACE RESULT %s" % ("pASS" if _leftOk and _rightOk else "fAIL"))
	get_tree().quit(0 if _leftOk and _rightOk else 1)
