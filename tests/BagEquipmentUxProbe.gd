extends Node

## 背包三问题探针：页签自动跳有货页；已穿戴装备点击显示详情；拖到任意背包格都卸下。
## 运行：godot --headless --path . res://tests/BagEquipmentUxProbe.tscn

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
	var _meta = Kernel.GetService("meta")
	var _fillers := []
	for _raw in (_data.Table("items") as Array):
		if not (_raw is Dictionary):
			continue
		var _category := str((_raw as Dictionary).get("category", ""))
		if _category in ["material", "character", "skill", "artifact", "talent", "heart"]:
			var _ident := str((_raw as Dictionary).get("tag", "")).strip_edges()
			if _ident.is_empty():
				_ident = str((_raw as Dictionary).get("name", "")).strip_edges()
			_fillers.append(_ident)
		if _fillers.size() >= 45:
			break
	for _tag in _fillers:
		_data.AddItem(str(_tag), 1)
	_data.AddItem("青锋剑", 1)
	var _uid := FindUid(_data, "青锋剑")
	await _meta.EquipFromStack("剑客", _uid)
	var _view = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
	add_child(_view)
	_view.Open({"heroId": "剑客"}, Kernel.GetService("ui"))
	await get_tree().process_frame

	# 1 页签：第1页没有装备，切到“装备”应自动跳第2页。
	_view.call("SelectBag", 0)
	_view.call("SelectCategory", "equipment")
	await get_tree().process_frame
	var _page := int(_view.get("bag"))
	var _hasEquipment := false
	for _raw in (_view.get("bagViewStacks") as Array):
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			_hasEquipment = true
			break
	if not _hasEquipment:
		for _raw in (_view.get("bagViewInstances") as Array):
			if _raw is Dictionary and not (_raw as Dictionary).is_empty():
				_hasEquipment = true
				break
	Check(_page == 0, "装备页从第一页开始显示（第 %d 页）" % (_page + 1))
	Check(_hasEquipment, "装备页显示已穿戴装备")

	# 2 已穿戴装备点击显示详情。
	_view.call("SelectCategory", "")
	await get_tree().process_frame
	_view.call("OnDollSlotPressed", "weapon")
	await get_tree().process_frame
	var _hint := str(_view.get("hintLabel").text)
	Check(_hint.contains("剑") or _hint.contains("青锋"), "已穿戴装备点击显示装备详情（实测 %s）" % _hint)

	# 3 拖到分类页的任意格也卸下。
	_view.call("SelectCategory", "equipment")
	await get_tree().process_frame
	var _dragData: Variant = _view.call("DollDragData", Vector2.ZERO, "weapon")
	var _canDrop := bool(_view.call("BagCanDrop", Vector2.ZERO, _dragData, 44))
	Check(_canDrop, "装备分类页的格子也能接收卸下")
	_view.call("BagDrop", Vector2.ZERO, _dragData, 44)
	await get_tree().process_frame
	Check(str(_meta.Equipped("剑客").get("weapon", "")) == "", "拖到分类页后已卸下")
	_view.queue_free()
	Finish()


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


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
