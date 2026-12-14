extends Node

## 心法秘籍探针：物品与心法数据来自数据表；背包双击由当前选中角色学习；每人上限 10；重复/超限拒绝且不消耗。
## 运行：godot --headless --path . res://tests/HeartManualProbe.tscn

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

	# 数据表：9 套心法 + 9 本秘籍
	var _heartNames := ["焚心心法", "玄水心法", "金刚心法", "流云心法", "碧木心法", "裂石心法", "雷鸣心法", "阴阳心法", "星陨心法"]
	var _allHeartsOk := true
	for _name in _heartNames:
		if (_data.HeartMethod(str(_name)) as Dictionary).is_empty():
			_allHeartsOk = false
			print("  MISSING HEART ", _name)
	Check(_allHeartsOk, "9 套心法都能从 heartMethods 表取到")
	var _booksOk := true
	for _name in _heartNames:
		var _bookName := "心法秘籍·" + str(_name).trim_suffix("心法")
		var _def: Dictionary = _data.Item(_bookName)
		var _grant: Dictionary = _def.get("grant", {}) if _def.get("grant", {}) is Dictionary else {}
		if _def.is_empty() or str(_grant.get("type", "")) != "heartMethod" or str(_grant.get("heartId", "")) != str(_name):
			_booksOk = false
			print("  MISSING BOOK ", _bookName)
	Check(_booksOk, "9 本心法秘籍存在且发放配置指向对应心法")

	# 背包双击：剑客学焚心
	_data.AddItem("心法秘籍·焚心", 2)
	var _view = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
	add_child(_view)
	_view.Open({"heroId": "剑客"}, Kernel.GetService("ui"))
	await get_tree().process_frame
	var _index := FindBagIndex(_view, "心法秘籍·焚心")
	Check(_index >= 0, "秘籍出现在背包（格 %d）" % _index)
	Check((_meta.HeroHeartMethods("剑客") as Array).is_empty(), "初始没有掌握任何心法")
	_view.call("OnBagCellPressed", _index)
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("剑客") as Array).is_empty(), "单击只选中不学习")
	Check(int(_data.CountItem("心法秘籍·焚心")) == 2, "单击不消耗秘籍")
	_view.call("OnBagCellPressed", _index)
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("剑客") as Array).has("焚心心法"), "双击后剑客掌握焚心心法")
	Check(int(_data.CountItem("心法秘籍·焚心")) == 1, "学习成功消耗秘籍 ×1")
	Check((_meta.HeroHeartMethods("蚌精") as Array).is_empty(), "其他角色不受影响")

	# 重复学习：拒绝且不消耗
	_view.call("OnBagCellPressed", _index)
	_view.call("OnBagCellPressed", _index)
	await get_tree().process_frame
	Check(int(_data.CountItem("心法秘籍·焚心")) == 1, "重复学习被拒绝，秘籍不消耗")
	Check((_meta.HeroHeartMethods("剑客") as Array).size() == 1, "重复学习不会增加条目")

	# 上限 10：预置 10 个后学新心法被拒
	var _root: Dictionary = _meta.Meta()
	var _seed: Array = ["心法1", "心法2", "心法3", "心法4", "心法5", "心法6", "心法7", "心法8", "心法9", "心法10"]
	_root["heroHeartMethods"]["剑客"] = _seed
	_data.AddItem("心法秘籍·玄水", 1)
	_view.call("Refresh")
	await get_tree().process_frame
	var _index2 := FindBagIndex(_view, "心法秘籍·玄水")
	Check(_index2 >= 0, "玄水秘籍出现在背包（格 %d）" % _index2)
	_view.call("OnBagCellPressed", _index2)
	_view.call("OnBagCellPressed", _index2)
	await get_tree().process_frame
	Check((_meta.HeroHeartMethods("剑客") as Array).size() == 10, "心法满 10 个时不能继续学")
	Check(not (_meta.HeroHeartMethods("剑客") as Array).has("玄水心法"), "超上限时未写入新心法")
	Check(int(_data.CountItem("心法秘籍·玄水")) == 1, "超上限时秘籍不消耗")

	# 未满 10 的其他角色可正常学
	var _learn: Dictionary = _meta.LearnHeartMethod("狐灵", "玄水心法")
	Check(bool(_learn.get("ok", false)) and (_meta.HeroHeartMethods("狐灵") as Array).has("玄水心法"), "其他未满角色可正常学习")
	_view.queue_free()
	Finish()


func FindBagIndex(view, defName: String) -> int:
	var _stacks: Array = view.get("bagViewStacks")
	for _i in range(_stacks.size()):
		var _stack: Variant = _stacks[_i]
		if _stack is Dictionary and str((_stack as Dictionary).get("defId", "")) == defName:
			return _i
	return -1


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
