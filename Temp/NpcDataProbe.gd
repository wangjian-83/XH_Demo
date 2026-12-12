extends SceneTree

## NPC 商店/传授数据探针：编辑器 25 张表可加载、新表无校验错、运行时索引可取、
## 商品物品与传授配方引用全部存在。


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
	var _schema = load("res://Addons/DataEditor/DataSchema.gd")
	var _storeScript = load("res://Addons/DataEditor/DataStore.gd")
	var _validator = load("res://Addons/DataEditor/DataValidator.gd")
	if _schema == null or _storeScript == null or _validator == null:
		printerr("编辑器脚本加载失败")
		quit(1)
		return
	if _schema.AllTables().size() != 25:
		printerr("表数量应为 25，实际 %d" % _schema.AllTables().size())
		_ok = false
	var _store = _storeScript.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("编辑器读表失败: ", _loaded.get("errors", {}))
		_ok = false
	var _bad: Dictionary = {}
	for _finding in _validator.validate(_store.tables, "res://Assets/Config/data"):
		if str(_finding.get("level", "")) != "error":
			continue
		if str(_finding.get("table", "")) in ["npcShops", "npcTeach"]:
			_bad[str(_finding.get("row", ""))] = str(_finding.get("message", ""))
	if not _bad.is_empty():
		printerr("新表校验错误: ", _bad)
		_ok = false

	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _rules = load("res://Assets/Scripts/Craft/CraftRules.gd")
	var _data = _dataServiceScript.new()
	if not _data.setup(FakeModule.new()):
		printerr("DataService.setup 失败")
		quit(1)
		return
	DataMgr.Bind(_data)
	var _shop: Dictionary = _data.NpcShop("bpMerchantShop")
	if _shop.is_empty() or (_shop.get("goods", []) as Array).size() != 5:
		printerr("商店数据不对: ", _shop)
		_ok = false
	else:
		for _raw in (_shop.get("goods", []) as Array):
			var _entry: Dictionary = _raw
			if _data.item(str(_entry.get("item", ""))).is_empty():
				printerr("商店商品物品不存在: ", _entry.get("item", ""))
				_ok = false
			if int(_entry.get("price", 0)) <= 0:
				printerr("商店价格必须 > 0: ", _entry)
				_ok = false
	var _teach: Dictionary = _data.NpcTeach("herbMasterTeach")
	if _teach.is_empty() or (_teach.get("offers", []) as Array).size() != 5:
		printerr("传授数据不对: ", _teach)
		_ok = false
	else:
		for _raw in (_teach.get("offers", []) as Array):
			var _entry: Dictionary = _raw
			if _rules.FindRecipe(_data, str(_entry.get("recipe", ""))).is_empty():
				printerr("传授配方不存在: ", _entry.get("recipe", ""))
				_ok = false
			if int(_entry.get("price", 0)) <= 0:
				printerr("传授价格必须 > 0: ", _entry)
				_ok = false

	print("NPC_DATA_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)