extends Node

## 装备格交互探针：点击只选中不卸下；拖到背包格才卸下。
## 运行：godot --headless --path . res://tests/EquipmentSlotDragProbe.tscn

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
	_data.AddItem("青锋剑", 1)
	var _uid := FindUid(_data, "青锋剑")
	var _worn: Dictionary = await _meta.EquipFromStack("剑客", _uid)
	Check(bool(_worn.get("ok", false)), "测试装备已穿上")
	var _weaponUid := str(_meta.Equipped("剑客").get("weapon", ""))
	Check(not _weaponUid.is_empty(), "武器槽有装备")
	var _view = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
	add_child(_view)
	_view.Open({"heroId": "剑客"}, Kernel.GetService("ui"))
	await get_tree().process_frame
	_view.call("OnDollSlotPressed", "weapon")
	await get_tree().process_frame
	Check(str(_meta.Equipped("剑客").get("weapon", "")) == _weaponUid, "点击装备格不卸下")
	Check(str(_view.get("bagSelectedInstance")) == _weaponUid, "点击装备格只选中")
	var _dragData: Variant = _view.call("DollDragData", Vector2.ZERO, "weapon")
	Check(_dragData is Dictionary and str((_dragData as Dictionary).get("uid", "")) == _weaponUid,
		"装备格能拖出装备数据")
	var _canDrop: bool = bool(_view.call("BagCanDrop", Vector2.ZERO, _dragData, 0))
	Check(_canDrop, "背包空格可接收装备")
	_view.call("BagDrop", Vector2.ZERO, _dragData, 0)
	await get_tree().process_frame
	Check(str(_meta.Equipped("剑客").get("weapon", "")) == "", "拖进背包后卸下")
	Check(not _meta.EquipmentInstance(_weaponUid).is_empty(), "卸下装备实例仍在背包")
	Check(str(_meta.EquipmentOwner(_weaponUid)) == "", "卸下装备不再属于角色")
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
