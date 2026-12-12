extends Node

## 树交互真实路径探针：站到树旁 → 看交互范围/触发方式 → 按 E → 点树 → 读条 → 入账。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TreeInteractProbe.tscn

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var view: Node = null
var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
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
	await get_tree().create_timer(0.5).timeout

	var _store = view.get("loader").get("objectStore")
	var _interaction = view.get("loader").get("interaction")
	var _tree := FindPropTree(_store)
	Check(not _tree.is_empty(), "世界里能找到 prop 树（TREE_PROPS）")
	if _tree.is_empty():
		Finish()
		return
	var _treeId := str(_tree.get("id", ""))
	var _treeCell := Vector2i(int(_tree.get("x", -1)), int(_tree.get("y", -1)))
	# 森林树也吃 E 之后，E 会挑最近的那个：这里只验“按 E 能采到树并给木材”，
	# 具体是哪一棵由后面的点击用例精确验证。
	var _stand := FindStand(_store, _treeCell, 1, 3)
	Check(_stand.x >= 0, "树旁边有可站格")
	if _stand.x < 0:
		Finish()
		return
	print("PROBE 树 %s variant=%s cell=%s stand=%s" % [
		_treeId, str(_tree.get("variant", "")), str(_treeCell), str(_stand)])
	view.get("inputView").call("TeleportHero", _stand)
	await get_tree().process_frame
	await get_tree().process_frame

	var _inRange: Dictionary = _interaction.call("InRangeObjects")
	Check(_inRange.has(_treeId), "树进了交互范围（in_range）")
	var _provider = _interaction.call("ProviderFor", _tree)
	var _pname := "" if _provider == null else str(_provider.get_script().resource_path).get_file()
	Check(_pname == "gather_provider.gd", "树由采集 provider 认领（%s）" % _pname)
	var _hit: Dictionary = _interaction.call("ObjectAt", _treeCell)
	Check(str(_hit.get("id", "")) == _treeId, "点树格命中这棵树（%s）" % str(_hit.get("id", "")))
	var _info: Variant = _interaction.get("pointInfo").get(_treeId, null)
	print("PROBE 树交互点 info=%s" % ("无" if _info == null else str(_info)))

	var _woodBefore := ItemQty("matWood")
	var _eOk: bool = bool(view.call("InputInteract"))
	Check(_eOk, "树旁按 E 受理")
	await get_tree().create_timer(1.6).timeout
	Check(ItemQty("matWood") > _woodBefore, "E 采集给木材（%d → %d）" % [_woodBefore, ItemQty("matWood")])

	# 另一棵：走点击路径。
	var _tree2 := FindPropTree(_store, _treeId)
	if _tree2.is_empty():
		print("PROBE 没有第二棵树，跳过点击路径")
	else:
		var _tree2Id := str(_tree2.get("id", ""))
		var _stand2 := FindStand(_store, Vector2i(int(_tree2.get("x", -1)), int(_tree2.get("y", -1))), 1, 3)
		if _stand2.x >= 0:
			view.get("inputView").call("TeleportHero", _stand2)
			await get_tree().process_frame
			await get_tree().process_frame
			var _before2 := int(_store.Count())
			var _wood2 := ItemQty("matWood")
			var _cell2 := Vector2i(int(_tree2.get("x", -1)), int(_tree2.get("y", -1)))
			var _click: Dictionary = _interaction.call("HandleCellClick", _cell2, _stand2, true)
			if not bool(_click.get("handled", false)):
				# 点击 = 一条连续指令：够不着先走位，走到位由 update_hero_cell 结算。
				var _walkTo: Vector2i = _click.get("walkTo", _cell2)
				Check(_walkTo.x >= 0, "点树先走位（%s）" % str(_walkTo))
				view.get("inputView").call("TeleportHero", _walkTo)
				_interaction.call("UpdateHeroCell", _walkTo, true)
			await get_tree().create_timer(1.6).timeout
			Check(int(_store.Count()) == _before2 - 1, "点击采集后树被移除（%d → %d）" % [_before2, int(_store.Count())])
			Check(ItemQty("matWood") > _wood2, "点击采集给木材（%d → %d）" % [_wood2, ItemQty("matWood")])

	# ---------- 森林树（景物层）：没有物件记录，也要能 E 采集 ----------
	var _stream = view.get("loader").get("objectStream")
	var _pick := FindForestTreeSpot(_store, _stream)
	Check(_pick.get("cell", Vector2i(-1, -1)).x >= 0, "世界里能找到森林树格（旁边 3 格无物件）")
	if _pick.get("cell", Vector2i(-1, -1)).x >= 0:
		var _forestCell: Vector2i = _pick["cell"]
		var _stand3: Vector2i = _pick["stand"]
		view.get("inputView").call("TeleportHero", _stand3)
		await get_tree().process_frame
		await get_tree().process_frame
		var _preIds: Array = []
		for _rawId in (_interaction.call("InRangeObjects") as Dictionary).keys():
			if str(_rawId).begins_with("ftree_"):
				_preIds.append(str(_rawId))
		Check(not _preIds.is_empty(), "森林树进交互范围（%d 棵）" % _preIds.size())
		var _wood3 := ItemQty("matWood")
		var _e3: bool = bool(view.call("InputInteract"))
		Check(_e3, "森林树旁按 E 受理")
		await get_tree().create_timer(1.6).timeout
		var _removed := 0
		for _rawId in _preIds:
			var _parts := str(_rawId).split("_")
			if _parts.size() == 3 and not bool(_stream.call("HasTreeAt",
					Vector2i(int(_parts[1]), int(_parts[2])))):
				_removed += 1
		Check(_removed >= 1, "按 E 采掉了森林树（立绘移除 %d 棵）" % _removed)
		Check(ItemQty("matWood") > _wood3, "森林树给木材（%d → %d）" % [_wood3, ItemQty("matWood")])
		Check(not (_interaction.call("InRangeObjects") as Dictionary).has(
			"ftree_%d_%d" % [_forestCell.x, _forestCell.y]) or _removed >= 1,
			"采掉的森林树退出交互范围")
		# 触屏/点击路径：点森林树的树干格（树冠画在树干上方，也测一下回找）。
		var _pick2 := FindForestTreeSpot(_store, _stream)
		if not _pick2.is_empty():
			var _cell2: Vector2i = _pick2["cell"]
			var _stand2: Vector2i = _pick2["stand"]
			view.get("inputView").call("TeleportHero", _stand2)
			await get_tree().process_frame
			await get_tree().process_frame
			var _wood4 := ItemQty("matWood")
			var _hit2: Dictionary = _interaction.call("ObjectAt", _cell2)
			Check(str(_hit2.get("type", "")) == "forestTree", "点森林树格命中这棵树")
			var _canopy: Dictionary = _interaction.call("ObjectAt", _cell2 + Vector2i(-1, -1))
			Check(str(_canopy.get("type", "")) == "forestTree", "点树冠格回找到树干")
			var _click4: Dictionary = _interaction.call("HandleCellClick", _cell2, _stand2, true)
			Check(bool(_click4.get("handled", false)), "点森林树受理采集")
			await get_tree().create_timer(1.6).timeout
			Check(not bool(_stream.call("HasTreeAt", _cell2)), "点击后森林树被采掉")
			Check(ItemQty("matWood") > _wood4, "点击森林树给木材（%d → %d）" % [_wood4, ItemQty("matWood")])

	# 连续指令：点远处的森林树 → 先走位 → 到位自动采集。
	var _farCell := FindForestTreeFar(_stream, 5, 8)
	Check(_farCell.x >= 0, "能找到 5~8 格外的森林树")
	if _farCell.x >= 0:
		var _heroNow: Vector2i = view.get("heroView").get("_heroCell")
		var _wood5 := ItemQty("matWood")
		var _click5: Dictionary = _interaction.call("HandleCellClick", _farCell, _heroNow, true)
		var _walk5: Vector2i = _click5.get("walkTo", Vector2i(-1, -1))
		Check(not bool(_click5.get("handled", true)) and _walk5.x >= 0,
			"点远处森林树先走位（%s）" % str(_walk5))
		view.get("inputView").call("TeleportHero", _walk5)
		_interaction.call("UpdateHeroCell", _walk5, true)
		await get_tree().create_timer(1.6).timeout
		Check(not bool(_stream.call("HasTreeAt", _farCell)), "走到位后森林树自动被采")
		Check(ItemQty("matWood") > _wood5, "连续指令给木材（%d → %d）" % [_wood5, ItemQty("matWood")])
	Finish()


func FindForestTreeFar(stream, minDist: int, maxDist: int) -> Vector2i:
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	for _radius in range(minDist, maxDist + 1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = _hero + (_offset as Vector2i)
			if bool(stream.call("HasTreeAt", _cell)):
				return _cell
	return Vector2i(-1, -1)


## 找一棵“周围 3 格没有仓库物件”的森林树，并给它配一个可站格：这样 E 必定落在森林树上。
func FindForestTreeSpot(store, stream) -> Dictionary:
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	for _radius in range(2, 80):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = _hero + (_offset as Vector2i)
			if not bool(stream.call("HasTreeAt", _cell)):
				continue
			# 这一格的点击命中必须是这棵森林树（不能被别的物件/交互圈抢走）。
			var _hit: Dictionary = view.get("loader").get("interaction").call("ObjectAt", _cell)
			if str(_hit.get("type", "")) != "forestTree":
				continue
			for _step in [
				Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, 1),
			]:
				var _stand: Vector2i = _cell + (_step as Vector2i)
				if store.Has(_stand):
					continue
				if not bool(view.call("InteractionCellWalkable", _stand)):
					continue
				if not CellFarFromObjects(store, _stand, 3):
					continue
				return {"cell": _cell, "stand": _stand}
	return {}


func CellFarFromObjects(store, cell: Vector2i, radius: int) -> bool:
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			if store.Has(cell + Vector2i(_dx, _dy)):
				return false
	return true


func FindPropTree(store, skipId := "") -> Dictionary:
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("id", "")) == skipId:
			continue
		if str(_obj.get("type", "")) == "prop" \
				and MODEL_DEFINE.TREE_PROPS.has(str(_obj.get("variant", ""))):
			return _obj
	return {}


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
	print("PROBE tree_interact done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
