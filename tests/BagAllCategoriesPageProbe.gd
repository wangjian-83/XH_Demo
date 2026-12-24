extends Node

## 通用分页探针：任意分类都要先铺满第一页，再进第二页。
## 运行：godot --headless --path . res://tests/BagAllCategoriesPageProbe.tscn

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	var _fillers := []
	for _raw in (_data.Table("items") as Array):
		if not (_raw is Dictionary):
			continue
		var _cat := str((_raw as Dictionary).get("category", ""))
		if _cat in ["material", "character", "skill", "artifact", "talent", "heart", "blueprint"]:
			var _identity := str((_raw as Dictionary).get("tag", "")).strip_edges()
			if _identity.is_empty():
				_identity = str((_raw as Dictionary).get("name", "")).strip_edges()
			_fillers.append({"tag": _identity, "cat": _cat})
	var _view = load("res://Assets/Resources/UI/Views/CharacterView.tscn").instantiate()
	add_child(_view)
	_view.Open({}, Kernel.GetService("ui"))
	await get_tree().process_frame

	# 全部页同样紧凑：留下空洞的原始格号不能把物品推到后面页。
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _holey = Kernel.GetService("data")
	for _i in range(10):
		_holey.AddItem("铁矿石", 1, _i)
	_holey.AddItem("石料", 1, 100)
	_view.call("Refresh")
	await get_tree().process_frame
	_view.call("SelectBag", 0)
	await get_tree().process_frame
	Check(Filled(_view) == 11, "全部页第一页装下全部物品（%d/11）" % Filled(_view))
	Check(int(_view.get("bag")) == 0, "全部页默认第一页")

	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	_holey = Kernel.GetService("data")
	_view.call("Refresh")
	await get_tree().process_frame

	for _cat in ["blueprint", "material", "character", "skill", "artifact", "talent", "heart"]:
		var _added := 0
		for _f in _fillers:
			if str(_f["cat"]) != _cat:
				continue
			_holey.AddItem(str(_f.tag), 1)
			_added += 1
			if _added >= 50:
				break
		if _added == 0:
			continue
		_view.call("SelectCategory", _cat)
		await get_tree().process_frame
		var _first := Filled(_view)
		var _page1 := int(_view.get("bag"))
		_view.call("SelectBag", 1)
		await get_tree().process_frame
		var _second := Filled(_view)
		var _expectFirst := mini(_added, 45)
		Check(_page1 == 0, "%s 分类从第一页开始" % _cat)
		Check(_first == _expectFirst, "%s 第一页铺满（%d/%d）" % [_cat, _first, _expectFirst])
		Check(_second == maxi(0, _added - 45), "%s 多出的才进第二页（%d/%d）" % [_cat, _second, maxi(0, _added - 45)])
		_view.call("SelectBag", 0)
		await get_tree().process_frame
	_view.queue_free()
	Finish()


func Filled(view) -> int:
	var _n := 0
	for _raw in (view.get("bagViewStacks") as Array):
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			_n += 1
	for _raw in (view.get("bagViewInstances") as Array):
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			_n += 1
	return _n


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
