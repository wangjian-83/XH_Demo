extends Node

## 交互分线世界探针：真实世界跑一遍
## 1) 认领表：树/石/建筑/NPC/宝箱各归哪个 provider；
## 2) 建筑：配了室内场景的（客栈）能进；没配的（茅屋/瞭望塔/牌坊）不挂交互、点了不挖；
## 3) 挖掘独立：E 不再挖地；挖掘按钮挖面前空地出石头（读条完整走完）；
## 4) 采集映射：树出木材、石头出石料。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/WorldInteractionProbe.tscn

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var view: Node = null
var passCount := 0
var fail := 0
var rooms: Array = []
var gathered: Array = []
var dug: Array = []


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Kernel.Events.Subscribe(Topics.ROOM_ENTER_REQUESTED, OnRoomEnter, 0, false, self)
	Kernel.Events.Subscribe(Topics.RESOURCE_GATHERED, OnResourceGathered, 0, false, self)
	Kernel.Events.Subscribe(Topics.GROUND_DUG, OnGroundDug, 0, false, self)
	if not await Kernel.Boot():
		FailNow("Kernel 启动失败")
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	if view == null:
		FailNow("世界场景实例化失败")
		return
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		FailNow("世界装载超时")
		return
	await get_tree().create_timer(0.5).timeout

	var _store = view.get("loader").get("objectStore")
	var _interaction = view.get("loader").get("interaction")
	Check(_store != null and _interaction != null, "世界物件仓库与交互件就绪")

	# ---------- 1. 认领表总览 ----------
	var _kinds: Dictionary = {}
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _key := "%s:%s" % [str(_obj.get("type", "")), str(_obj.get("variant", ""))]
		var _row: Dictionary = _kinds.get(_key, {"count": 0, "providers": {}})
		_row["count"] = int(_row["count"]) + 1
		var _provider = _interaction.call("ProviderFor", _obj)
		var _pname := "-"
		if _provider != null:
			_pname = str(_provider.get_script().resource_path).get_file()
		var _providers: Dictionary = _row["providers"]
		_providers[_pname] = int(_providers.get(_pname, 0)) + 1
		_kinds[_key] = _row
	for _rawKey in _kinds.keys():
		var _row: Dictionary = _kinds[_rawKey]
		print("PROBE 认领 %s ×%d → %s" % [str(_rawKey), int(_row["count"]), str(_row["providers"])])

	var _treeProvider := false
	for _rawKey in _kinds.keys():
		var _key := str(_rawKey)
		var _row: Dictionary = _kinds[_rawKey]
		var _providers: Dictionary = _row["providers"]
		if _key.begins_with("prop:tree_") or _key == "resource:sawmill":
			_treeProvider = _treeProvider or _providers.has("gather_provider.gd")
	print("PROBE 树由采集 provider 认领=%s" % str(_treeProvider))

	# ---------- 2. 建筑：能交互 == 能进 ----------
	var _inn := FindProp(_store, "inn")
	Check(not _inn.is_empty(), "世界里有客栈（配了室内场景）")
	if not _inn.is_empty():
		var _innCell := StoreCell(_store, _inn)
		var _innProvider = _interaction.call("ProviderFor", _inn)
		var _innName := "" if _innProvider == null else str(_innProvider.get_script().resource_path).get_file()
		Check(_innName == "EnterProvider.gd", "客栈由进入 provider 认领（%s）" % _innName)
		Check(ObjectAtIs(_interaction, _innCell), "客栈占地格点击能命中")
		var _stand := FindStand(_store, _innCell, 1, 3)
		Check(_stand.x >= 0, "客栈旁边有可站格")
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
			await get_tree().process_frame
			rooms.clear()
			var _action: Dictionary = _interaction.call("HandleCellClick", _innCell, _stand, true)
			if not bool(_action.get("handled", false)):
				# 点击 = 走到门口再自动进：模拟走到位后由 update_hero_cell 结算。
				var _walkTo: Vector2i = _action.get("walkTo", _innCell)
				view.get("InputView").call("TeleportHero", _walkTo)
				_interaction.call("UpdateHeroCell", _walkTo, true)
			var _scene := "" if rooms.is_empty() else str(rooms[0].get("scenePath", ""))
			Check(not rooms.is_empty() and _scene.contains("room_"),
				"点客栈走到位自动进室内（%s）" % _scene)
	for _variant in ["cottage", "watchtower"]:
		var _build := FindProp(_store, _variant)
		if _build.is_empty():
			print("PROBE 地图没有 %s，跳过" % _variant)
			continue
		var _cell := StoreCell(_store, _build)
		var _provider = _interaction.call("ProviderFor", _build)
		Check(_provider != null, "%s 仍认领交互（点了有反馈）" % _variant)
		Check(ObjectAtIs(_interaction, _cell), "%s 占地格点击能命中" % _variant)
		var _stand := FindStand(_store, _cell, 1, 2)
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
			await get_tree().process_frame
			var _stoneBefore := ItemQty("matStone")
			# E 与点击是同一套交互：E 会受理（进室内或提示没配场景），但绝不产石头。
			view.call("InputInteract")
			Check(ItemQty("matStone") == _stoneBefore, "%s 旁边按 E 不产出石头" % _variant)
			rooms.clear()
			var _click: Dictionary = _interaction.call("HandleCellClick", _cell, _stand, true)
			var _acted := bool(_click.get("handled", false))
			if not _acted:
				# 够不着就先走位：walk_to 必须是有效格，且点击不产石头。
				var _walkTo: Vector2i = _click.get("walkTo", Vector2i(-1, -1))
				Check(_walkTo.x >= 0, "%s 点击挂上走位（%s）" % [_variant, str(_walkTo)])
			Check(ItemQty("matStone") == _stoneBefore, "%s 点击不产出石头" % _variant)
	var _gate := FindProp(_store, "paifang")
	if not _gate.is_empty():
		Check(_interaction.call("ProviderFor", _gate) == null, "牌坊是门洞通道，不认领交互")

	# ---------- 3. 挖掘独立：按钮挖面前空地 ----------
	Check(view.get("HudView").get("DigButton") != null, "HUD 上有挖掘按钮（AI 下方）")
	var _grass := FindGrassStand(_store)
	Check(_grass.x >= 0, "找到可挖的草地块")
	if _grass.x >= 0:
		view.get("InputView").call("TeleportHero", _grass)
		view.get("HeroView").set("heroFacing", 1)
		await get_tree().process_frame
		var _face := _grass + Vector2i(1, 0)
		print("PROBE 挖掘目标格=%s 地形=%d 有物件=%s" % [str(_face),
			int(_interaction.call("TerrainAt", _face)), str(_store.Has(_face))])
		var _stoneBefore := ItemQty("matStone")
		# E 不再挖：站在四周 6 格无物件的空地上按 E，石头不变、也不发 GROUND_DUG。
		dug.clear()
		view.call("InputInteract")
		await get_tree().create_timer(1.6).timeout
		Check(ItemQty("matStone") == _stoneBefore, "空地按 E 不产出石头")
		Check(dug.is_empty(), "空地按 E 不发挖掘事件（%d）" % dug.size())
		# 按钮挖
		view.call("DigGround")
		var _loading = view.get("HudView").get("gatherLoading")
		Check(_loading != null and _loading.call("IsRunning") == true, "挖掘按钮点出读条")
		await get_tree().create_timer(1.6).timeout
		Check(ItemQty("matStone") == _stoneBefore + 1,
			"挖掘读条结束石头 +1（%d → %d）" % [_stoneBefore, ItemQty("matStone")])

	# ---------- 4. 采集映射：树→木材，石→石料 ----------
	var _tree := FindTree(_store)
	if _tree.is_empty():
		print("PROBE 地图没有可采树，跳过木材检查")
	else:
		var _treeCell := StoreCell(_store, _tree)
		var _stand := FindStand(_store, _treeCell, 1, 3)
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
			await get_tree().process_frame
			gathered.clear()
			var _woodBefore := ItemQty("matWood")
			var _handled: bool = bool(_interaction.call("Interact", _tree, _stand))
			Check(_handled, "树受理采集（%s）" % str(_tree.get("variant", "")))
			await get_tree().create_timer(1.6).timeout
			Check(ItemQty("matWood") > _woodBefore, "树采出木材（%d → %d）" % [_woodBefore, ItemQty("matWood")])
			var _lines := "" if gathered.is_empty() else str(gathered[0].get("lines", []))
			print("PROBE 采集事件 lines=%s" % _lines)

	# ---------- 5. 石类：假山/石阵/山石/石丛/石堆/山脉 → 石料 ----------
	var _stoneObj := FindStone(_store)
	if _stoneObj.is_empty():
		print("PROBE 地图没有可采石，跳过石料检查")
	else:
		var _stoneCell := StoreCell(_store, _stoneObj)
		var _stand := FindStand(_store, _stoneCell, 1, 3)
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
			await get_tree().process_frame
			var _stoneBefore := ItemQty("matStone")
			var _handled: bool = bool(_interaction.call("Interact", _stoneObj, _stand))
			Check(_handled, "石类受理采集（%s）" % str(_stoneObj.get("variant", _stoneObj.get("type", ""))))
			await get_tree().create_timer(1.6).timeout
			Check(ItemQty("matStone") > _stoneBefore,
				"石类采出石料（%d → %d）" % [_stoneBefore, ItemQty("matStone")])
	Finish()


func FindStone(store) -> Dictionary:
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type == "rock" or _type == "mountain":
			return _obj
		if _type == "prop" and MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(str(_obj.get("variant", ""))):
			return _obj
	return {}


func OnResourceGathered(payload: Dictionary) -> void:
	gathered.append(payload)


func OnGroundDug(payload: Dictionary) -> void:
	dug.append(payload)


func OnRoomEnter(payload: Dictionary) -> void:
	rooms.append(payload)


func ObjectAtIs(interaction, cell: Vector2i) -> bool:
	return not (interaction.call("ObjectAt", cell) as Dictionary).is_empty()


func StoreCell(store, obj: Dictionary) -> Vector2i:
	return store.call("CellOf", obj)


func FindProp(store, variant: String) -> Dictionary:
	for _raw in store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "prop" \
				and str((_raw as Dictionary).get("variant", "")) == variant:
			return _raw
	return {}


func FindTree(store) -> Dictionary:
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "prop" and MODEL_DEFINE.TREE_PROPS.has(str(_obj.get("variant", ""))):
			return _obj
		if str(_obj.get("type", "")) == "resource" and str(_obj.get("resource", "")) == "sawmill":
			return _obj
	return {}


## 四周 radius 格内没有物件锚点，避免 E 被邻居抢走。
func CellFarFromObjects(store, cell: Vector2i, radius: int) -> bool:
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			if store.Has(cell + Vector2i(_dx, _dy)):
				return false
	return true


func FindGrassStand(store) -> Vector2i:
	var _interaction = view.get("loader").get("interaction")
	var _w: int = int(view.get("loader").get("MapW"))
	var _h: int = int(view.get("loader").get("MapH"))
	var _hero: Vector2i = view.get("HeroView").get("heroCell")
	for _radius in range(2, 30):
		for _offset in [Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius)]:
			var _cell: Vector2i = _hero + _offset
			var _face: Vector2i = _cell + Vector2i(1, 0)
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= _w - 1 or _cell.y >= _h - 1:
				continue
			if _face.x < 1 or _face.y < 1 or _face.x >= _w - 1 or _face.y >= _h - 1:
				continue
			if store.Has(_cell) or store.Has(_face):
				continue
			if not CellFarFromObjects(store, _cell, 6):
				continue
			if not bool(view.call("InteractionCellWalkable", _cell)):
				continue
			if not bool(view.call("InteractionCellWalkable", _face)):
				continue
			var _terrain := int(_interaction.call("TerrainAt", _face))
			if _terrain >= 0 and _terrain < MODEL_DEFINE.TERRAIN_NAMES.size() \
					and str(MODEL_DEFINE.TERRAIN_NAMES[_terrain]) in ["草地", "泥土", "森林"]:
				return _cell
	return Vector2i(-1, -1)


func FindStand(store, center: Vector2i, minDist: int, maxDist: int) -> Vector2i:
	for _radius in range(minDist, maxDist + 1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = center + (_offset as Vector2i)
			if store.Has(_cell):
				continue
			if bool(view.call("InteractionCellWalkable", _cell)):
				return _cell
	return Vector2i(-1, -1)


func ItemQty(defId: String) -> int:
	var _mgr = DataMgr.Instance
	var _total := 0
	for _raw in _mgr.Board():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			_total += int((_raw as Dictionary).get("qty", 0))
	var _overflow: Variant = _mgr.Saves.Data.get("inventory", [])
	if _overflow is Array:
		for _raw in _overflow:
			if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
				_total += int((_raw as Dictionary).get("qty", 0))
	return _total


func FailNow(text: String) -> void:
	Check(false, text)
	Finish()


func Finish() -> void:
	print("PROBE world_interaction done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
