extends Node

## 背包双击入口探针：面板里点两下符，增益真挂上、物品真扣掉、提示栏有反馈。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/TalismanDblclickProbe.tscn --quit-after 900

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	ResetSave()
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = DataMgr.Instance
	_data.AddItem("神行符", 1)
	var _view: Variant = UIMgr.Instance.OpenPopup(&"character")
	Check(_view != null, "角色面板能弹出")
	if _view == null:
		Finish()
		return
	var _index := FindStackIndex(_view, "神行符")
	Check(_index >= 0, "背包格上能看到神行符")
	if _index < 0:
		Finish()
		return
	_view.OnBagCellPressed(_index)
	Check(_view.hintLabel.text.contains("再点一次"), "第一下只提示，不消耗")
	Check(not MetaMgr.Instance.HasBuff("swift"), "第一下不挂增益")
	_view.OnBagCellPressed(_index)
	Check(MetaMgr.Instance.HasBuff("swift"), "第二下挂上神行增益")
	Check(_view.hintLabel.text.contains("已使用"), "提示栏显示已使用")
	Check(FindStackIndex(_view, "神行符") < 0, "使用后背包里没有了")
	Finish()


func FindStackIndex(view, defId: String) -> int:
	for _i in range(view.bagViewStacks.size()):
		var _stack: Variant = view.bagViewStacks[_i]
		if _stack is Dictionary and str((_stack as Dictionary).get("defId", "")) == defId:
			return _i
	return -1


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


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
