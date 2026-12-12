extends Node

## 实时探针：不解冻世界，让 NPC 自己散步，直接观察头顶气泡在真实帧里的状态。
## 1) 出生点附近：哪些 NPC 的 id 在 in_range 里、气泡是什么；2) 传送到远处后再看一遍。

const SAVE_SLOT := "npcMarkerLiveProbeSlot"
const SAVE_PATH := "user://saves/npcMarkerLiveProbeSlot.json"

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _absPath := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(_absPath):
		DirAccess.remove_absolute(_absPath)
	Kernel.Saves.SlotId = SAVE_SLOT
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("LIVE_PROBE boot fail")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("LIVE_PROBE load timeout")
		get_tree().quit(1)
		return
	# 站到任务 NPC 旁边（看“...”）→ 再退到 9 格左右（看“!”是否同屏可见）。
	var _questCell := QuestNpcCell()
	var _near := FindStand(_questCell, 1, 2)
	var _far := FindStand(_questCell, 8, 12)
	print("LIVE_PROBE quest_cell=%s near=%s far=%s" % [str(_questCell), str(_near), str(_far)])
	# 先测“黑雾里的 NPC”：直接站到 10~14 格外的未探索区，看 NPC 立绘与“!”是否同屏。
	var _dark := FindStand(_questCell, 10, 14)
	if _dark.x >= 0:
		view.get("InputView").call("TeleportHero", _dark)
		await get_tree().create_timer(1.5).timeout
		var _explored := bool(view.get("FogLayer").call("IsExplored", _questCell))
		print("LIVE_PROBE dark stand=%s quest_explored=%s" % [str(_dark), str(_explored)])
		Dump("dark")
		await Shot("res://tests/npcMarkerLiveDark.png")
	if _near.x >= 0:
		view.get("InputView").call("TeleportHero", _near)
		await get_tree().create_timer(1.5).timeout
		Dump("near")
		await Shot("res://tests/npcMarkerLiveNear.png")
	if _far.x >= 0:
		view.get("InputView").call("TeleportHero", _far)
		await get_tree().create_timer(1.5).timeout
		Dump("far")
		await Shot("res://tests/npcMarkerLiveFar.png")
	Finish()


func Shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func FindStand(center: Vector2i, minDist: int, maxDist: int) -> Vector2i:
	var _store = view.get("loader").get("ObjectStore")
	for _radius in range(minDist, maxDist + 1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = center + (_offset as Vector2i)
			if _store.Has(_cell):
				continue
			if bool(view.call("InteractionCellWalkable", _cell)):
				return _cell
	return Vector2i(-1, -1)


func QuestNpcCell() -> Vector2i:
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _interaction = view.get("loader").get("interaction")
	for _raw in _units.values():
		if _raw is Dictionary:
			var _unit: Dictionary = _raw
			if not str(_interaction.NpcQuestId(_unit.get("obj", {}))).is_empty():
				return _unit.get("cell", Vector2i(-1, -1))
	return NpcsCenter()


func NpcsCenter() -> Vector2i:
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _sum := Vector2i.ZERO
	var _n := 0
	for _raw in _units.values():
		if _raw is Dictionary:
			_sum += (_raw as Dictionary).get("cell", Vector2i.ZERO)
			_n += 1
	return _sum / maxi(_n, 1)


func FirstNpcCell() -> Vector2i:
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	for _raw in _units.values():
		if _raw is Dictionary:
			return (_raw as Dictionary).get("cell", Vector2i(-1, -1))
	return Vector2i(-1, -1)


func FindFar(center: Vector2i, minDist: int, maxDist: int) -> Vector2i:
	var _v = view
	for _radius in range(maxDist, minDist - 1, -1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = center + (_offset as Vector2i)
			var _store = _v.get("loader").get("ObjectStore")
			if _store.Has(_cell):
				continue
			if bool(_v.call("InteractionCellWalkable", _cell)):
				return _cell
	return Vector2i(-1, -1)


func Dump(tag: String) -> void:
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _interaction = view.get("loader").get("interaction")
	var _inRange: Dictionary = _interaction.InRangeObjects()
	var _markers = view.get("npc").get("worldMarkers")
	var _table: Dictionary = _markers.get("markers") if _markers != null else {}
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	print("LIVE_PROBE [%s] hero=%s in_range=%d markers=%d" % [
		tag, str(_hero), _inRange.size(), _table.size()])
	for _raw in _units.values():
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _obj: Dictionary = _unit.get("obj", {})
		var _id := str(_obj.get("id", ""))
		var _cell: Vector2i = _unit.get("cell", Vector2i(-1, -1))
		var _dist := maxi(absi(_cell.x - _hero.x), absi(_cell.y - _hero.y))
		var _entry: Variant = _table.get(_id, null)
		var _text := ""
		var _kind := ""
		if _entry is Dictionary:
			_kind = str((_entry as Dictionary).get("kind", ""))
			var _node := (_entry as Dictionary).get("node") as Control
			if _node != null:
				var _texts: Array = []
				CollectTexts(_node, _texts)
				_text = "+".join(_texts)
		print("LIVE_PROBE   npc id=%s cell=%s dist=%d in_range=%s marker=%s:%s" % [
			_id, str(_cell), _dist, str(_inRange.has(_id)), _kind, _text])
	for _rawKey in _inRange.keys():
		var _key := str(_rawKey)
		var _obj2: Dictionary = _inRange[_rawKey]
		print("LIVE_PROBE   in_range_key=%s type=%s" % [_key, str(_obj2.get("type", ""))])


func Finish() -> void:
	print("LIVE_PROBE done")
	get_tree().quit(0)


func CollectTexts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	for _child in node.get_children():
		CollectTexts(_child, out)
