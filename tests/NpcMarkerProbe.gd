extends Node

## 世界 NPC 描边 + 头顶气泡探针：加载真实世界，验证
## 1) NPC 有黄色透视环，遮挡采样能亮/灭；2) 任务 NPC 远处“!”，进范围变“...”；
## 3) 静态可交互目标进范围有“...”；4) 怪物/敌人永远没有头顶挂件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/NpcMarkerProbe.tscn

const TOPICS_SCRIPT := preload("res://Assets/Scripts/Core/events/Topics.gd")

const SAVE_SLOT := "npcMarkerProbeSlot"
const SAVE_PATH := "user://saves/npcMarkerProbeSlot.json"

var view: Node = null
var passCount := 0
var fail := 0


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
		FailNow("Kernel 启动失败")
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
		FailNow("世界装载超时")
		return
	# 冻结世界：NPC 停在原地，探针手动推进交互与气泡，位置才稳定。
	view.set_process(false)
	await get_tree().process_frame

	var _units: Dictionary = view.get("npc").get("NpcUnits")
	Check(not _units.is_empty(), "世界里有 NPC 单位")
	if _units.is_empty():
		Finish()
		return
	var _questUnit := FindQuestUnit(_units)
	Check(not _questUnit.is_empty(), "世界里有带任务的 NPC")
	Check(QuestMgr.IsLive(), "任务模块已装载")
	Check(QuestMgr.QuestAvailable("1"), "任务 1 可接")
	Check(not QuestMgr.QuestAvailable("__missing_quest__"), "不存在的任务不可接")

	var _unit: Dictionary = _units[_units.keys()[0]]
	var _ring := _unit.get("xrayRing") as TextureRect
	var _material := _unit.get("xrayMat") as ShaderMaterial
	Check(_ring != null and _material != null, "NPC 有黄色描边环")
	var _glow: Color = _material.get_shader_parameter("glow_color") if _material != null else Color.WHITE
	Check(_glow.r > 0.9 and _glow.g > 0.7 and _glow.g < 0.95 and _glow.b < 0.45,
		"NPC 描边是黄色（%s）" % str(_glow))
	Check(NoEnemyUnits(_units), "NPC 单位表里没有怪物/敌人（敌人不会挂描边）")

	# 遮挡采样：探针里临时把物件件从视图摘掉，让 _object_children_flat 退回直挂子节点，
	# 这样一张假遮挡贴图就能被采样；测完立刻还原，不跑真实帧。
	var _stream = view.get("loader").get("ObjectStream")
	var _objectsLayer: Node = view.get("ObjectsLayer")
	var _token := _unit.get("token") as Control
	var _fake := MakeOccluder(_token)
	_objectsLayer.add_child(_fake)
	view.get("loader").set("objectStream", null)
	var _covered := bool(view.get("npc").call("NpcOccluded", _unit))
	view.get("loader").set("objectStream", _stream)
	_fake.free()
	Check(_covered, "NPC 被不透明件盖住时判定为遮挡")
	var _clear := not bool(view.get("npc").call("NpcOccluded", _unit))
	Check(_clear, "移走遮挡后判定恢复为未遮挡")

	# 淡入/淡出是 0.18s 的 Tween：无头低帧率下固定 0.25s 等待会赶不上，改成等值到位（带超时）。
	view.get("npc").call("SetNpcGlow", _unit, true)
	await WaitGlow(_material, true)
	Check(_ring != null and _ring.visible and float(_material.get_shader_parameter("strength")) > 0.9,
		"遮挡时黄环亮起")
	view.get("npc").call("SetNpcGlow", _unit, false)
	await WaitGlow(_material, false)
	Check(_ring != null and not _ring.visible and float(_material.get_shader_parameter("strength")) < 0.1,
		"离开遮挡黄环收起")

	var _plainUnit := FindPlainUnit(_units)
	Check(not _plainUnit.is_empty(), "世界里有不带任务的 NPC")
	if not _plainUnit.is_empty():
		var _plainId := str(_plainUnit.get("obj", {}).get("id", ""))
		var _plainCell: Vector2i = _plainUnit.get("cell", Vector2i(-1, -1))
		var _stand := FindStand(_plainCell, 1, 3)
		Check(_stand.x >= 0, "普通 NPC 旁边有可站格")
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
			view.get("loader").get("interaction").UpdateHeroCell(_stand, false)
			view.get("npc").call("TickWorldMarkers", 0.016)
			Check(MarkerText(_plainId) == "...", "普通 NPC 进范围头顶是“...”")
			Check(MarkerKind(_plainId) == "talk", "普通 NPC 进范围气泡类型是 talk")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/npcMarkerNear.png")
			# 退到 5~8 格外：普通 NPC 的“...”必须收掉。
			var _plainFar := FindStand(_plainCell, 5, 8)
			if _plainFar.x >= 0:
				view.get("InputView").call("TeleportHero", _plainFar)
				view.get("loader").get("interaction").UpdateHeroCell(_plainFar, false)
				view.get("npc").call("TickWorldMarkers", 0.016)
				Check(not view.get("loader").get("interaction").InRangeObjects().has(_plainId),
					"远处不在普通 NPC 交互范围")
				Check(MarkerText(_plainId) == "", "普通 NPC 出范围后气泡收掉")

	if not _questUnit.is_empty():
		var _questId := str(view.get("loader").get("interaction").NpcQuestId(_questUnit.get("obj", {})))
		var _questNpcId := str(_questUnit.get("obj", {}).get("id", ""))
		var _questCell: Vector2i = _questUnit.get("cell", Vector2i(-1, -1))
		# 任务 NPC 走近：任务“!”压过“...”，走近也不换。
		view.get("FogLayer").RevealWithRadius(_questCell, 3, false)
		var _questNear := FindStand(_questCell, 1, 3)
		Check(_questNear.x >= 0, "任务 NPC 旁边有可站格")
		if _questNear.x >= 0:
			view.get("InputView").call("TeleportHero", _questNear)
			view.get("loader").get("interaction").UpdateHeroCell(_questNear, false)
			Check(view.get("loader").get("interaction").InRangeObjects().has(_questNpcId),
				"近处处于任务 NPC 交互范围")
			view.get("npc").call("TickWorldMarkers", 0.016)
			Check(MarkerKind(_questNpcId) == "both", "任务 NPC 近处“!”与“...”并列")
			Check(MarkerHas(_questNpcId, "!"), "任务 NPC 近处仍有“!”")
			Check(MarkerHas(_questNpcId, "..."), "任务 NPC 近处同时有“...”")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/npcMarkerBoth.png")
		var _far := FindStand(_questCell, 5, 8)
		Check(_far.x >= 0, "任务 NPC 远处有可站格")
		if _far.x >= 0:
			view.get("InputView").call("TeleportHero", _far)
			view.get("loader").get("interaction").UpdateHeroCell(_far, false)
			Check(not view.get("loader").get("interaction").InRangeObjects().has(_questNpcId),
				"远处不在 NPC 交互范围")
			Check(QuestMgr.QuestAvailable(_questId), "任务 %s 处于可接状态" % _questId)
			view.get("npc").call("TickWorldMarkers", 0.016)
			Check(MarkerText(_questNpcId) == "!", "任务 NPC 远处头顶是“!”")
			Check(MarkerKind(_questNpcId) == "quest", "任务 NPC 远处气泡类型是 quest")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("res://tests/npcMarkerFar.png")

	# 静态目标：直接往交互范围表里塞一条，验证通用“...”；怪物塞同一条不产生气泡。
	var _inRange: Dictionary = view.get("loader").get("interaction").InRangeObjects()
	var _heroCell: Vector2i = view.get("HeroView").get("HeroCell")
	_inRange["probeStatic"] = {"id": "probeStatic", "type": "prop", "x": _heroCell.x, "y": _heroCell.y}
	_inRange["probeMonster"] = {"id": "probeMonster", "type": "monster", "x": _heroCell.x, "y": _heroCell.y}
	view.get("npc").call("TickWorldMarkers", 0.016)
	Check(MarkerText("probeStatic") == "...", "静态可交互目标进范围头顶是“...”")
	Check(MarkerText("probeMonster") == "", "怪物进范围也没有任何头顶气泡")
	_inRange.erase("probeStatic")
	_inRange.erase("probeMonster")
	view.get("npc").call("TickWorldMarkers", 0.016)
	Check(MarkerText("probeStatic") == "" and MarkerText("probeMonster") == "",
		"目标离开范围后气泡收掉")
	Finish()


func FindQuestUnit(units: Dictionary) -> Dictionary:
	for _raw in units.values():
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _questId := str(view.get("loader").get("interaction").NpcQuestId(_unit.get("obj", {})))
		if not _questId.is_empty():
			return _unit
	return {}


func FindPlainUnit(units: Dictionary) -> Dictionary:
	for _raw in units.values():
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		if str(view.get("loader").get("interaction").NpcQuestId(_unit.get("obj", {}))).is_empty():
			return _unit
	return {}


func NoEnemyUnits(units: Dictionary) -> bool:
	for _raw in units.values():
		if _raw is Dictionary and str((_raw as Dictionary).get("obj", {}).get("type", "")) != "npc":
			return false
	return true


func MakeOccluder(token: Control) -> Control:
	var _image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	_image.fill(Color.WHITE)
	var _texture := ImageTexture.create_from_image(_image)
	var _fake := Control.new()
	_fake.position = token.position - Vector2(20, 20)
	_fake.size = token.size + Vector2(40, 40)
	_fake.z_index = token.z_index + 5
	_fake.set_meta("tex", _texture)
	_fake.set_meta("drawnRect", Rect2(Vector2.ZERO, _fake.size))
	return _fake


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


## 等黄环强度到目标（1=亮 / 0=灭），最多 2 秒：无头帧率不稳，不跟固定秒数赛跑。
func WaitGlow(material: ShaderMaterial, on: bool) -> void:
	var _deadline := Time.get_ticks_msec() + 2000
	var _ring: TextureRect = null
	if not on:
		var _units: Dictionary = view.get("npc").get("NpcUnits")
		var _first: Dictionary = _units.get(str(_units.keys()[0]), {})
		_ring = _first.get("xrayRing") as TextureRect
	while Time.get_ticks_msec() < _deadline:
		var _value := float(material.get_shader_parameter("strength"))
		if on and _value > 0.95:
			return
		if not on and _value < 0.05 and (_ring == null or not _ring.visible):
			return
		await get_tree().process_frame


func Marker(id: String) -> Dictionary:
	var _markers = view.get("npc").get("worldMarkers")
	if _markers == null:
		return {}
	var _table: Dictionary = _markers.get("markers")
	var _entry: Variant = _table.get(id, {})
	return _entry if _entry is Dictionary else {}


func MarkerText(id: String) -> String:
	var _texts := MarkerTexts(id)
	return str(_texts[0]) if not _texts.is_empty() else ""


func MarkerHas(id: String, text: String) -> bool:
	return MarkerTexts(id).has(text)


## 标记可能是一组并列气泡：把子树里所有 Label 文本按树序收集。
func MarkerTexts(id: String) -> Array:
	var _out: Array = []
	var _entry := Marker(id)
	var _node := _entry.get("node") as Control
	if _node != null:
		CollectTexts(_node, _out)
	return _out


func CollectTexts(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	for _child in node.get_children():
		CollectTexts(_child, out)


func MarkerKind(id: String) -> String:
	return str(Marker(id).get("kind", ""))


func FailNow(text: String) -> void:
	Check(false, text)
	Finish()


func Finish() -> void:
	print("PROBE npc_marker done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
