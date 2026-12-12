extends Node

## 背包分类分页探针：选分类后自动落到有该分类物品的页，不显示整页空白。
## 运行：godot --headless --path . res://tests/BagCategoryPageProbe.tscn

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
	_data.AddItem("左手套·属性附魔图纸", 1)
	_data.AddItem("主手武器·触发效果图纸", 1, 90)
	_data.AddItem("副手武器·触发效果图纸", 1, 135)
	_data.AddItem("头盔·触发效果图纸", 1, 180)
	_data.AddItem("左肩甲·触发效果图纸", 1, 225)
	await get_tree().process_frame
	var _scene: PackedScene = load("res://Assets/Resources/UI/Views/CharacterView.tscn")
	var _view = _scene.instantiate()
	add_child(_view)
	_view.Open({}, Kernel.GetService("ui"))
	await get_tree().process_frame
	_view.call("SelectBag", 0)
	_view.call("SelectCategory", "blueprint")
	await get_tree().process_frame
	var _page := int(_view.get("bag"))
	var _found := false
	var _blueprintCount := 0
	for _raw in (_view.get("bagViewStacks") as Array):
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			_found = true
			_blueprintCount += 1
	Check(_page == 0, "图纸分类从第一页开始（实测第 %d 页）" % (_page + 1))
	Check(_found, "图纸分类第一页有内容")
	Check(_blueprintCount >= 4, "图纸分类汇总所有页图纸（第一页 %d 张）" % _blueprintCount)
	_view.queue_free()
	Finish()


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
