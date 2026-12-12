extends SceneTree

## 中药测试数据探针：编辑器表可加载、种子发图纸（不直写已学会）、双击学习后
## 面板才出现配方、读条制作扣材料出成品。全在内存里跑，不写盘。


class FakeUI:
	extends RefCounted
	var opened: Array = []

	func IsViewOpen(_viewId: StringName) -> bool:
		return false

	func OpenPopup(viewId: StringName, _args: Dictionary = {}, _modal: bool = false) -> void:
		opened.append(str(viewId))

	func NotifyViewClosing(_view, _result: Dictionary = {}) -> void:
		pass


class FakeModule:
	extends Node

	static func Kernel():
		var _loop = Engine.get_main_loop()
		if _loop == null:
			return null
		return _loop.root.get_node_or_null("kernel")

	func Saves():
		var _kernel = Kernel()
		return _kernel.Saves if _kernel != null else null

	func Assets():
		var _kernel = Kernel()
		return _kernel.Assets if _kernel != null else null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _storeScript = load("res://Addons/DataEditor/DataStore.gd")
	var _validator = load("res://Addons/DataEditor/DataValidator.gd")
	if _storeScript == null or _validator == null:
		printerr("数据编辑器脚本加载失败")
		quit(1)
		return
	var _store = _storeScript.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("编辑器读表失败: ", _loaded.get("errors", {}))
		_ok = false
	var _tables: Dictionary = _store._tables
	var _recipes: Array = _tables.get("alchemyRecipes", [])
	if _recipes.size() != 10:
		printerr("密炼配方应为 10 条，实际 %d" % _recipes.size())
		_ok = false
	var _bad: Dictionary = {}
	for _finding in _validator.validate(_tables, "res://Assets/Config/data"):
		if str(_finding.get("level", "")) != "error":
			continue
		if str(_finding.get("table", "")) in ["alchemyRecipes", "items"]:
			_bad[str(_finding.get("row", ""))] = str(_finding.get("message", ""))
	if not _bad.is_empty():
		printerr("新数据校验错误: ", _bad)
		_ok = false

	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _rules = load("res://Assets/Scripts/Craft/CraftRules.gd")
	var _landingBag = load("res://Assets/Scripts/Craft/LandingBag.gd")
	var _data = _dataServiceScript.new()
	if not _data.setup(FakeModule.new()):
		printerr("DataService.setup 失败")
		quit(1)
		return
	DataMgr.Bind(_data)

	# 模拟旧版种子错误直写的已学会，载入时应被撤销。
	_data.LearnRecipe("bpFangGuizhi")
	_data.OnPlayerLoaded()
	if not _data.CraftLearned().is_empty():
		printerr("旧版直写的已学会没有被撤销: ", _data.CraftLearned())
		_ok = false
	for _tag in ["bpFangSijunzi", "bpFangSiwu", "bpFangLiuwei", "bpFangGuizhi", "bpFangXiaochaihu"]:
		if int(_data.CountItem(_tag)) != 1:
			printerr("图纸没发到背包: %s = %d" % [_tag, int(_data.CountItem(_tag))])
			_ok = false
	if int(_data.CountItem("herbGuizhi")) != 12:
		printerr("药材数量不对: ", _data.CountItem("herbGuizhi"))
		_ok = false

	var _scene: PackedScene = load("res://Assets/Resources/UI/Craft/CraftView.tscn")
	var _view = _scene.instantiate()
	root.add_child(_view)
	_view.open({}, FakeUI.new())
	var _recipeBox: VBoxContainer = _view.get("recipeBox")
	if _recipeBox.get_child_count() != 1 or not (_recipeBox.get_child(0) is Label):
		printerr("未学会时应只显示空状态，实际子节点 %d" % _recipeBox.get_child_count())
		_ok = false

	# 模拟背包双击图纸：写入已学会并消耗一张；面板应立刻出现该配方。
	if not _data.LearnRecipe("bpFangGuizhi"):
		printerr("学习图纸失败")
		_ok = false
	if not _data.TakeItem("bpFangGuizhi", 1):
		printerr("消耗图纸物品失败")
		_ok = false
	var _kernel = root.get_node_or_null("kernel")
	if _kernel != null:
		_kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "probe"})
	await process_frame
	if int(_data.CountItem("bpFangGuizhi")) != 0:
		printerr("图纸物品应已消耗: ", _data.CountItem("bpFangGuizhi"))
		_ok = false
	if not (_recipeBox.get_child_count() == 1 and not (_recipeBox.get_child(0) is Label)):
		printerr("学会后面板应出现 1 条配方，实际子节点 %d" % _recipeBox.get_child_count())
		_ok = false
	var _craftButton: Button = _view.get("craftButton")
	if _craftButton == null or _craftButton.disabled:
		printerr("学会且材料够时制作按钮不应禁用")
		_ok = false

	var _recipe := {}
	for _raw in _recipes:
		if str(_raw.get("tag", "")) == "alchemyFangGuizhi":
			_recipe = _raw
	if _recipe.is_empty():
		printerr("找不到桂枝汤配方")
		_ok = false
	else:
		var _result: Dictionary = _landingBag.new().run(_data, _recipe)
		if not bool(_result.get("ok", false)):
			printerr("制作失败: ", _result)
			_ok = false
		if int(_data.CountItem("fangGuizhi")) != 1:
			printerr("成品没进包: ", _data.CountItem("fangGuizhi"))
			_ok = false
		if int(_data.CountItem("herbGuizhi")) != 9:
			printerr("桂枝扣减不对: ", _data.CountItem("herbGuizhi"))
			_ok = false
		if not bool(_rules.Check(_data, _recipe).get("ok", false)):
			printerr("做完第一份后校验应仍通过: ", _rules.Check(_data, _recipe))
			_ok = false

	print("CRAFT_SEED_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)