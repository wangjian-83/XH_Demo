extends SceneTree

## 制作面板界面探针：用真实数据服务（读编辑器 JSON，测试内容只注入内存）打开面板，
## 验证：面板/5 页签/配方行/右侧角色面板打开请求/读条后材料扣减与产物进包。
## 不写盘、不碰真实存档。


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
	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _data = _dataServiceScript.new()
	if not _data.setup(FakeModule.new()):
		printerr("DataService.setup 失败")
		quit(1)
		return
	DataMgr.Bind(_data)

	var _tables: Dictionary = _data.get("_tables")
	var _items: Array = _tables.get("items", [])
	_items.append({"id": 9001, "tag": "herb", "name": "草药", "category": "material", "icon": ""})
	_items.append({"id": 9002, "tag": "potion1", "name": "小还丹", "category": "consumable", "icon": ""})
	_items.append({"id": 9003, "tag": "bpPotion", "name": "小还丹图纸", "category": "blueprint", "icon": ""})
	_tables["items"] = _items
	_tables["alchemyRecipes"] = [{
		"id": 1, "tag": "rPotion", "name": "小还丹", "door": "alchemy",
		"output": {"potion1": 1}, "materials": {"herb": 2},
		"blueprint": "bpPotion", "durationSeconds": 0.05, "workbench": "none",
	}]
	_data.set("_tables", _tables)
	_data.call("BuildIndexes")

	if not _data.LearnRecipe("bpPotion") or not _data.IsRecipeLearned("bpPotion"):
		printerr("已学会记录写入/读回失败")
		_ok = false
	var _saveMeta: Dictionary = _data.get("saves")._data.get("meta", {})
	if not (_saveMeta.get("craftLearned") is Array):
		printerr("存档默认结构缺 meta.craft_learned")
		_ok = false
	var _grant: Dictionary = _data.AddItem("herb", 5)
	if not bool(_grant.get("ok", false)):
		printerr("发草药失败: ", _grant)
		_ok = false

	var _scene: PackedScene = load("res://Assets/Resources/UI/Craft/CraftView.tscn")
	var _view = _scene.instantiate()
	root.add_child(_view)
	var _fake := FakeUI.new()
	_view.open({}, _fake)

	if _view.get_node_or_null("board") == null:
		printerr("面板 Board 没建出来")
		_ok = false
	if (_view.get("tabButtons") as Dictionary).size() != 5:
		printerr("门类页签不是 5 个: ", (_view.get("tabButtons") as Dictionary).size())
		_ok = false
	var _recipeBox: VBoxContainer = _view.get("recipeBox")
	if _recipeBox.get_child_count() != 1:
		printerr("配方行数量不对: ", _recipeBox.get_child_count())
		_ok = false
	var _craftButton: Button = _view.get("craftButton")
	if _craftButton == null or _craftButton.disabled:
		printerr("学会图纸且材料够时制作按钮不应禁用")
		_ok = false
	if not _fake.opened.has("character"):
		printerr("打开制作面板时没有请求打开右侧角色面板")
		_ok = false

	_view.call("StartCraft")
	if not bool(_view.get("crafting")):
		printerr("制作没有进入读条")
		_ok = false
	await create_timer(0.4).timeout
	if int(_data.CountItem("herb")) != 3:
		printerr("材料扣减不对，剩 %d（应 3）" % int(_data.CountItem("herb")))
		_ok = false
	if int(_data.CountItem("potion1")) != 1:
		printerr("产物没有进包: ", _data.CountItem("potion1"))
		_ok = false
	if (_recipeBox.get_child_count() as int) < 1:
		printerr("制作后配方列表空了")
		_ok = false

	print("CRAFT_UI_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)