extends Node

## 玩家装备穿戴探针（十四节第一步验收）：
##  1) 养成层：背包完整形态装备 → 生成实例并穿上；同槽替换把旧实例退回未装备；
##     卸下清槽；未装备实例可再穿；未完成形态拒绝；存档标脏且带实例。
##  2) 面板层：角色面板里双击背包装备穿上，点击纸娃娃槽位卸下，卸下实例在空格显示。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EquipmentWearProbe.tscn

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	if _data == null or _meta == null:
		Check(false, "data/meta 服务存在")
		Finish()
		return
	ResetSave()
	await ProbeUi(_data, _meta)
	ProbeLogic(_data, _meta)
	Finish()


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func ProbeUi(data, meta) -> void:
	data.AddItem("青锋剑", 1)
	var _ui = Kernel.GetService("ui")
	var _view = _ui.OpenPopup(&"character")
	Check(_view != null, "面板：通过 UI 服务打开角色面板")
	if _view == null:
		return
	await get_tree().process_frame
	_view.call("SelectHero", "剑客")
	_view.call("Refresh")
	var _beforeAtk := float((meta.HeroSummary("剑客") as Dictionary).get("atk", 0.0))
	var _cell := FindStackCell(_view, "青锋剑")
	Check(_cell >= 0, "面板：背包里找得到完整形态装备")
	if _cell >= 0:
		_view.call("OnBagCellPressed", _cell)
		_view.call("OnBagCellPressed", _cell)
		await get_tree().process_frame
		var _equipped: Dictionary = meta.Equipped("剑客")
		Check(not str(_equipped.get("weapon", "")).is_empty(), "面板：双击背包装备后武器槽有实例")
		Check(float((meta.HeroSummary("剑客") as Dictionary).get("atk", 0.0)) > _beforeAtk,
			"面板：穿上后攻击立即变高")
	_view.call("OnDollSlotPressed", "weapon")
	await get_tree().process_frame
	var _wornAfterClick: Dictionary = meta.Equipped("剑客")
	Check(not str(_wornAfterClick.get("weapon", "")).is_empty(), "面板：点击纸娃娃槽位不再卸下")
	var _dragData: Variant = _view.call("DollDragData", Vector2.ZERO, "weapon")
	_view.call("BagDrop", Vector2.ZERO, _dragData, 0)
	await get_tree().process_frame
	var _worn: Dictionary = meta.Equipped("剑客")
	Check(str(_worn.get("weapon", "")).is_empty(), "面板：拖到背包后卸下")
	Check(LooseCount(_view) == 1, "面板：卸下的实例出现在背包空格（%d）" % LooseCount(_view))
	var _looseCell := FindInstanceCell(_view)
	Check(_looseCell >= 0, "面板：背包里找得到未装备实例")
	if _looseCell >= 0:
		await get_tree().create_timer(0.7).timeout
		_view.call("OnBagCellPressed", _looseCell)
		_view.call("OnBagCellPressed", _looseCell)
		var _again: Dictionary = meta.Equipped("剑客")
		Check(not str(_again.get("weapon", "")).is_empty(), "面板：双击未装备实例再穿")
	_view.Close()
	await get_tree().process_frame


func ProbeLogic(data, meta) -> void:
	ResetSave()
	data.AddItem("青锋剑", 2)
	data.AddItem("铁盔", 1)
	data.AddItem("青锋剑粗胚", 1)
	var _hero := "剑客"
	var _before: Dictionary = meta.HeroSummary(_hero)
	var _swordUid := FindUid(data, "青锋剑")
	var _helmetUid := FindUid(data, "铁盔")
	var _rawUid := FindUid(data, "青锋剑粗胚")

	var _first: Dictionary = await meta.EquipFromStack(_hero, _swordUid)
	Check(bool(_first.get("ok", false)), "养成：完整形态穿上有返回 ok")
	var _firstUid := str(_first.get("uid", ""))
	Check(not _firstUid.is_empty() and not (meta.EquipmentInstance(_firstUid) as Dictionary).is_empty(),
		"养成：生成了装备实例")
	Check(int((data.StackByUid(_swordUid) as Dictionary).get("qty", 0)) == 1,
		"养成：背包扣掉一件")
	var _after: Dictionary = meta.HeroSummary(_hero)
	Check(float(_after.get("atk", 0.0)) > float(_before.get("atk", 0.0)), "养成：属性立即变高")
	Check(str((meta.Equipped(_hero) as Dictionary).get("weapon", "")) == _firstUid, "养成：武器槽记录实例 uid")

	var _helmet: Dictionary = await meta.EquipFromStack(_hero, _helmetUid)
	Check(bool(_helmet.get("ok", false)), "养成：不同槽位可以再穿一件")
	Check(not str((meta.Equipped(_hero) as Dictionary).get("helmet", "")).is_empty(), "养成：头盔槽有实例")

	var _secondUid := FindUid(data, "青锋剑")
	var _second: Dictionary = await meta.EquipFromStack(_hero, _secondUid)
	Check(bool(_second.get("ok", false)), "养成：同槽第二件可以换")
	Check(str((meta.Equipped(_hero) as Dictionary).get("weapon", "")) == str(_second.get("uid", "")),
		"养成：武器槽换成新实例")
	Check(str(meta.EquipmentOwner(_firstUid)).is_empty(), "养成：旧实例退回未装备")

	meta.Unequip(_hero, "weapon")
	Check(str((meta.Equipped(_hero) as Dictionary).get("weapon", "")).is_empty(), "养成：卸下清空槽位")
	Check(float((meta.HeroSummary(_hero) as Dictionary).get("atk", 0.0)) <= float(_before.get("atk", 0.0)) + 0.01,
		"养成：卸下后攻击回到基础值")

	var _again: Dictionary = meta.EquipEquipment(_hero, _firstUid)
	Check(bool(_again.get("ok", false)), "养成：未装备实例可以再穿")
	var _summary: Dictionary = meta.HeroSummary(_hero)
	Check(str((_summary.get("equipped", {}) as Dictionary).get("weapon", "")) == _firstUid,
		"养成：角色摘要带当前穿戴")

	var _rawResult: Dictionary = await meta.EquipFromStack(_hero, _rawUid)
	Check(not bool(_rawResult.get("ok", false)), "养成：未完成形态拒绝穿戴")
	Check(str(_rawResult.get("error", "")) == "notFinal", "养成：拒绝原因是 not_final")
	Check(int((data.StackByUid(_rawUid) as Dictionary).get("qty", 0)) == 1, "养成：拒绝后背包不扣")

	var _instance: Dictionary = meta.EquipmentInstance(_firstUid)
	Check(_instance.has("stats") and _instance.has("affixes") and _instance.has("skillIds"),
		"养成：实例带属性/词条/附带技能字段")
	Check(Kernel.Saves.Dirty, "养成：穿戴后存档标脏")
	var _encoded := JSON.stringify(Kernel.Saves.UploadBody())
	Check(_encoded.contains(_firstUid), "养成：存档体含装备实例 uid")
	var _reloaded: Variant = JSON.parse_string(_encoded)
	var _savedMeta: Dictionary = (_reloaded as Dictionary).get("meta", {}) if _reloaded is Dictionary else {}
	Check((_savedMeta.get("equipment", {}) as Dictionary).has(_firstUid),
		"养成：存档往返后装备实例仍在")
	Check(str((((_savedMeta.get("equipped", {}) as Dictionary).get(_hero, {}) as Dictionary).get("weapon", ""))) == _firstUid,
		"养成：存档往返后仍保持穿戴")


func FindStackCell(view: Control, defId: String) -> int:
	var _stacks: Array = view.get("bagViewStacks")
	for _i in range(_stacks.size()):
		var _stack: Dictionary = _stacks[_i] as Dictionary
		if not _stack.is_empty() and str(_stack.get("defId", "")) == defId:
			return _i
	return -1


func FindInstanceCell(view: Control) -> int:
	var _instances: Array = view.get("bagViewInstances")
	for _i in range(_instances.size()):
		var _instance: Dictionary = _instances[_i] as Dictionary
		if not _instance.is_empty():
			return _i
	return -1


func LooseCount(view: Control) -> int:
	var _count := 0
	for _raw in view.call("LooseEquipment"):
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			_count += 1
	return _count


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if not (_raw is Dictionary):
			continue
		var _stack: Dictionary = _raw
		if str(_stack.get("defId", "")) == defId and int(_stack.get("qty", 0)) > 0:
			return str(_stack.get("uid", ""))
	return ""


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
