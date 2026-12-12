extends Node

## 制作新物品提醒探针：所有制造业门（密炼/锻造/裁缝/符箓）的产物入包后，
## 新物品在背包里亮成"选中"并显示下方描述，玩家点击后解除；并入旧堆叠同样点亮；
## 关掉背包再打开仍聚焦未点过的物品。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_craft_new_item_highlight_probe.tscn

const CRAFT_RULES_SCRIPT := preload("res://Assets/Scripts/Craft/CraftRules.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _data = Kernel.GetService("data")
	var _craft = Kernel.GetService("craft")
	if _data == null or _craft == null:
		Check(false, "data/craft 服务存在")
		Finish()
		return

	# 1) 各制造业门各做一次：产物入包后 uid 进入新物品提醒。
	var _potionRecipe: Dictionary = {}
	for _door in ["alchemy", "forge", "tailor", "talisman"]:
		var _recipe := PickRecipe(_data, _door)
		if _recipe.is_empty():
			Check(false, "%s 找不到可探针配方" % _door)
			continue
		if _door == "alchemy" and str(_recipe.get("name", "")) == "四君子汤":
			_potionRecipe = _recipe
		var _before: int = _data.NewItemUids().size()
		var _started := await CraftOnce(_craft, _data, _recipe)
		Check(bool(_started.get("ok", false)), "%s 制作完成（%s）" % [_door, str(_started.get("error", "ok"))])
		if not bool(_started.get("ok", false)):
			continue
		Check(_data.NewItemUids().size() > _before, "%s 产物进入新物品提醒" % _door)

	# 1b) 自动生成产物（合成门同款落点）：生成的装备同样进入提醒。
	var _genRecipe := {
		"id": 990, "name": "探针生成戒", "door": "forge",
		"materials": {"铁矿石": 1},
		"outputMode": "generated", "genName": "探针戒", "genCategory": "equipment",
		"genSlot": "ring", "genTag": "probeGenRing", "genIcon": "ring",
		"genAffixPool": [], "blueprint": "探针生成戒·图纸",
		"durationSeconds": 0.05, "workbench": "none", "landing": "bag", "successChance": 1.0,
	}
	var _genBefore: int = _data.NewItemUids().size()
	var _genRes := await CraftOnce(_craft, _data, _genRecipe)
	Check(bool(_genRes.get("ok", false)), "自动生成装备制作完成")
	Check(_data.NewItemUids().size() > _genBefore, "自动生成装备进入新物品提醒")

	# 2) 同一产出入旧堆叠：四君子汤再做一次，堆叠 uid 不变且仍亮。
	if not _potionRecipe.is_empty():
		var _potionUid := UidByDef(_data, "四君子汤")
		var _beforeUids: Array = _data.NewItemUids()
		var _again := await CraftOnce(_craft, _data, _potionRecipe)
		Check(bool(_again.get("ok", false)), "四君子汤第二次制作完成")
		if bool(_again.get("ok", false)):
			Check(SameUids(_beforeUids, _data.NewItemUids()), "并入旧堆叠不重复新增提醒 uid")
			var _stack := StackOf(_data, _potionUid)
			Check(int(_stack.get("qty", 0)) == 2, "四君子汤堆叠数量 2（实测 %d）" % int(_stack.get("qty", 0)))
			Check(_data.IsNewItem(_potionUid), "并入后的旧堆叠仍处提醒状态")

	# 3) 打开背包：最新一件摆成选中并显示描述，所有未点过的新物品格亮选中框。
	var _pending: Array = _data.NewItemUids()
	Check(_pending.size() >= 5, "累计新物品提醒 %d 件" % _pending.size())
	var _newestUid := str(_pending[_pending.size() - 1])
	var _newestName := ItemNameOf(_data, _newestUid)
	var _view = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
	add_child(_view)
	_view.Open({"heroId": "剑客"}, Kernel.GetService("ui"))
	await get_tree().process_frame
	var _hint := str(_view.get("hintLabel").text)
	Check(not _newestName.is_empty() and _hint.contains(_newestName),
		"打开背包自动显示最新新物品的描述（%s）" % _hint.split("\n")[0])
	var _newestIndex := CellIndexOf(_view, _newestUid)
	Check(_newestIndex >= 0, "最新新物品在当前页可见")
	Check(MarkerVisible(_view, _newestIndex), "最新新物品格子亮起选中框")
	Check(MarkerColor(_view, _newestIndex).is_equal_approx(Color(0.30, 0.85, 1.0, 1.0)),
		"新物品提醒框是青蓝色（实测 %s）" % str(MarkerColor(_view, _newestIndex)))
	for _rawUid in _pending:
		var _uid := str(_rawUid)
		var _idx := CellIndexOf(_view, _uid)
		if _idx >= 0:
			Check(MarkerVisible(_view, _idx), "新物品 %s 格子亮框" % ShortUid(_uid))
			Check(MarkerColor(_view, _idx).is_equal_approx(Color(0.30, 0.85, 1.0, 1.0)),
				"新物品 %s 框是青蓝色" % ShortUid(_uid))

	# 4) 点击最新一件：提醒解除，其余仍在。
	_view.call("OnBagCellPressed", _newestIndex)
	await get_tree().process_frame
	Check(not _data.IsNewItem(_newestUid), "点击后最新新物品提醒解除")
	Check(MarkerVisible(_view, _newestIndex), "点击后保持普通选中态")
	Check(MarkerColor(_view, _newestIndex).is_equal_approx(Color(0.91, 0.78, 0.48, 1.0)),
		"点击后恢复金色选中框（实测 %s）" % str(MarkerColor(_view, _newestIndex)))
	for _rawUid in _data.NewItemUids():
		var _other := str(_rawUid)
		if _other == _newestUid:
			continue
		var _idx := CellIndexOf(_view, _other)
		if _idx >= 0:
			Check(MarkerVisible(_view, _idx), "其余新物品提醒保留（%s）" % ShortUid(_other))
			Check(MarkerColor(_view, _idx).is_equal_approx(Color(0.30, 0.85, 1.0, 1.0)),
				"其余新物品框仍是青蓝色（%s）" % ShortUid(_other))

	# 5) 关掉重开：未点过的仍自动选中并显示描述；点它后提醒解除，再点别处恢复普通状态。
	_view.queue_free()
	await get_tree().process_frame
	var _remaining: Array = _data.NewItemUids()
	Check(_remaining.size() == _pending.size() - 1, "剩余未点击 %d 件" % _remaining.size())
	if not _remaining.is_empty():
		var _remainUid := str(_remaining[_remaining.size() - 1])
		var _remainName := ItemNameOf(_data, _remainUid)
		var _view2 = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
		add_child(_view2)
		_view2.Open({"heroId": "剑客"}, Kernel.GetService("ui"))
		await get_tree().process_frame
		var _hint2 := str(_view2.get("hintLabel").text)
		Check(not _remainName.is_empty() and _hint2.contains(_remainName),
			"重开背包仍显示未点过的新物品（%s）" % _remainName)
		var _idx2 := CellIndexOf(_view2, _remainUid)
		Check(_idx2 >= 0 and MarkerVisible(_view2, _idx2), "重开后选中框仍在")
		_view2.call("OnBagCellPressed", _idx2)
		await get_tree().process_frame
		Check(not _data.IsNewItem(_remainUid), "点击后提醒解除")
		var _emptyIdx := EmptyCellIndex(_view2)
		if _emptyIdx >= 0:
			_view2.call("OnBagCellPressed", _emptyIdx)
			await get_tree().process_frame
			Check(not MarkerVisible(_view2, _idx2), "点别处后恢复普通状态")
		_view2.queue_free()
	Finish()


## 做一次：补料、学图纸、压短读条、必成；返回 craft.start 的结果（含"ok"）。
func CraftOnce(craft, data, recipe: Dictionary) -> Dictionary:
	for _entry in CRAFT_RULES_SCRIPT.MaterialEntries(recipe):
		data.AddItem(str(_entry.get("id", "")), int(_entry.get("qty", 0)) + 2)
	var _blueprint := str(recipe.get("blueprint", "")).strip_edges()
	if not _blueprint.is_empty() and not data.IsRecipeLearned(_blueprint):
		data.LearnRecipe(_blueprint)
	var _probeRecipe: Dictionary = recipe.duplicate(true)
	_probeRecipe["durationSeconds"] = 0.05
	_probeRecipe["successChance"] = 1.0
	var _start: Dictionary = craft._start(_probeRecipe, [str(recipe.get("workbench", "none"))], {})
	if not bool(_start.get("ok", false)):
		return _start
	await get_tree().create_timer(0.3).timeout
	if craft.IsActive():
		return {"ok": false, "error": "craftNotSettled"}
	return {"ok": true}


## 找一条能直接跑的配方：落点在背包、非合成盒、材料与产物都能在物品表里解析。
func PickRecipe(data, door: String) -> Dictionary:
	for _raw in CRAFT_RULES_SCRIPT.Recipes(data, door):
		if not (_raw is Dictionary):
			continue
		var _recipe: Dictionary = _raw
		if str(_recipe.get("door", door)) != door:
			continue
		if str(_recipe.get("landing", "bag")) != "bag":
			continue
		if CRAFT_RULES_SCRIPT.IsComponentRecipe(_recipe):
			continue
		if str(_recipe.get("blueprint", "")).strip_edges().is_empty():
			continue
		var _materials := CRAFT_RULES_SCRIPT.MaterialEntries(_recipe)
		if _materials.is_empty():
			continue
		var _usable := true
		for _entry in _materials:
			if data.Item(str(_entry.get("id", ""))).is_empty():
				_usable = false
				break
		if not _usable:
			continue
		if str(_recipe.get("outputMode", "")) != "generated":
			var _outputs := CRAFT_RULES_SCRIPT.OutputEntries(_recipe)
			if _outputs.is_empty():
				continue
			for _entry in _outputs:
				if data.Item(str(_entry.get("id", ""))).is_empty():
					_usable = false
					break
			if not _usable:
				continue
		return _recipe
	return {}


func UidByDef(data, defId: String) -> String:
	for _raw in data.Board():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func StackOf(data, uid: String) -> Dictionary:
	for _raw in data.Board():
		if _raw is Dictionary and str((_raw as Dictionary).get("uid", "")) == uid:
			return _raw
	return {}


func ItemNameOf(data, uid: String) -> String:
	for _raw in data.Board():
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("uid", "")) != uid:
			continue
		var _stack: Dictionary = _raw
		var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
		if not _def.is_empty():
			return str(_def.get("name", _def.get("tag", "")))
		var _equip: Variant = _stack.get("equip")
		if _equip is Dictionary and not (_equip as Dictionary).is_empty():
			return str((_equip as Dictionary).get("name", ""))
	var _meta = Kernel.GetService("meta")
	if _meta != null:
		var _inst: Dictionary = _meta.EquipmentInstance(uid)
		if not _inst.is_empty():
			return str(_inst.get("name", ""))
	return ""


func CellIndexOf(view, uid: String) -> int:
	var _stacks: Array = view.get("bagViewStacks")
	var _instances: Array = view.get("bagViewInstances")
	for _i in range(_stacks.size()):
		if _stacks[_i] is Dictionary and not (_stacks[_i] as Dictionary).is_empty() \
				and str((_stacks[_i] as Dictionary).get("uid", "")) == uid:
			return _i
		if _instances[_i] is Dictionary and not (_instances[_i] as Dictionary).is_empty() \
				and str((_instances[_i] as Dictionary).get("uid", "")) == uid:
			return _i
	return -1


func EmptyCellIndex(view) -> int:
	var _stacks: Array = view.get("bagViewStacks")
	var _instances: Array = view.get("bagViewInstances")
	for _i in range(_stacks.size()):
		var _stackEmpty: bool = not (_stacks[_i] is Dictionary) or (_stacks[_i] as Dictionary).is_empty()
		var _instanceEmpty: bool = not (_instances[_i] is Dictionary) or (_instances[_i] as Dictionary).is_empty()
		if _stackEmpty and _instanceEmpty:
			return _i
	return -1


func MarkerVisible(view, index: int) -> bool:
	var _cells: Array = view.get("bagCells")
	if index < 0 or index >= _cells.size():
		return false
	var _marker := (_cells[index] as Button).get_node_or_null("Select") as Control
	return _marker != null and _marker.visible


func MarkerColor(view, index: int) -> Color:
	var _cells: Array = view.get("bagCells")
	if index < 0 or index >= _cells.size():
		return Color(0, 0, 0, 0)
	var _marker := (_cells[index] as Button).get_node_or_null("Select") as Control
	if _marker == null:
		return Color(0, 0, 0, 0)
	var _style := _marker.get_theme_stylebox("panel")
	if _style is StyleBoxFlat:
		return (_style as StyleBoxFlat).border_color
	return Color(0, 0, 0, 0)


func SameUids(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for _raw in a:
		if not b.has(_raw):
			return false
	return true


func ShortUid(uid: String) -> String:
	return uid.substr(maxi(0, uid.length() - 6))


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
