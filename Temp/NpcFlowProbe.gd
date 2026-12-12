extends SceneTree

## 端到端：真实 UI 模块订阅「打开功能面板」；
## 直接触发开商店、对话选项开学习列表、商店金币买图纸、学习列表金币直教。
## 用真实数据（编辑器 JSON）+ 真实 UI 模块，不写盘。


class FakeModule:
	extends Node

	static func Kernel():
		var _loop = Engine.get_main_loop()
		if _loop == null:
			return null
		return _loop.root.get_node_or_null("kernel")

	func Assets():
		var _kernel = Kernel()
		return _kernel.Assets if _kernel != null else null

	func Events():
		var _kernel = Kernel()
		return _kernel.Events if _kernel != null else null

	func Saves():
		var _kernel = Kernel()
		return _kernel.Saves if _kernel != null else null


var panels: Array = []


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _kernel = root.get_node_or_null("kernel")
	if _kernel == null:
		printerr("Kernel 不存在")
		quit(1)
		return

	var _dataServiceScript = load("res://Assets/Scripts/Data/DataService.gd")
	var _rules = load("res://Assets/Scripts/Craft/CraftRules.gd")
	var _data = _dataServiceScript.new()
	if not _data.setup(FakeModule.new()):
		printerr("DataService.setup 失败")
		quit(1)
		return
	DataMgr.Bind(_data)
	_data.OnPlayerLoaded()
	if int(_data.GetCurrency("gold")) < 500:
		printerr("测试金币没到账: ", _data.GetCurrency("gold"))
		_ok = false

	# 真实 UI 模块：setup 建 UIService，activate 注册视图并订阅「打开功能面板」。
	var _uIModuleScript = load("res://Assets/Scripts/UI/Module.gd")
	var _uiModule = _uIModuleScript.new()
	_uiModule.configure(_kernel, {"id": "ui", "deps": []})
	root.add_child(_uiModule)
	if not _uiModule.setup():
		printerr("UI 模块 setup 失败")
		quit(1)
		return
	if not _uiModule.activate():
		printerr("UI 模块 activate 失败")
		quit(1)
		return
	_kernel.Events.Subscribe(Topics.PANEL_OPEN_REQUESTED, func(_payload: Variant) -> void:
		if _payload is Dictionary:
			panels.append(_payload), 0, false, self)
	var _popupRoot: Node = UIMgr.Instance.get_node_or_null("UILayer_popup/Root")

	var _host = (load("res://Assets/Scripts/Adventure/NpcDialogueHost.gd") as GDScript).new()
	root.add_child(_host)
	_host.setup()

	# 1) 直接触发：无对话直接开商店（真实 UI 模块接事件开面板）
	panels.clear()
	_kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": "npcMedicineMerchant",
		"directTrigger": "openShop",
		"name": "药商·李掌柜",
		"object": {},
	})
	await process_frame
	if panels.size() != 1:
		printerr("直接触发没有发出面板事件: ", panels)
		_ok = false
	else:
		var _payload: Dictionary = panels[0]
		var _args: Dictionary = _payload.get("args", {})
		if str(_payload.get("panel", "")) != "npcShop" or str(_args.get("shop", "")) != "bpMerchantShop":
			printerr("直接触发的面板/参数不对: ", _payload)
			_ok = false
	var _shopView: Node = _popupRoot.get_node_or_null("npcShopView")
	if _shopView == null:
		printerr("直接触发后面板没开出来")
		_ok = false
	elif _shopView is UIView:
		(_shopView as UIView).close()
		await process_frame

	# 2) 对话选项：顾言第二个选项「请教学艺」→ 学习列表
	panels.clear()
	_kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": "npcScholar",
		"name": "游学书生·顾言",
		"object": {},
	})
	await process_frame
	var _dialogueView: Node = _popupRoot.get_node_or_null("dialogueView")
	if _dialogueView == null:
		printerr("对话视图没开出来")
		_ok = false
	else:
		_dialogueView.call("OnOption", 1)
		await process_frame
		if panels.size() != 1:
			printerr("对话选项没有发面板事件: ", panels)
			_ok = false
		else:
			var _payload: Dictionary = panels[0]
			var _args: Dictionary = _payload.get("args", {})
			if str(_payload.get("panel", "")) != "learnList" or str(_args.get("teach", "")) != "herbMasterTeach":
				printerr("对话选项的面板/参数不对: ", _payload)
				_ok = false
	var _learnView: Node = _popupRoot.get_node_or_null("learnListView")
	if _learnView == null:
		printerr("对话选项后面板没开出来")
		_ok = false
	elif _learnView is UIView:
		(_learnView as UIView).close()
		await process_frame

	# 3) 商店买图纸：金币扣价、图纸进包
	var _goldBefore := int(_data.GetCurrency("gold"))
	var _itemBefore := int(_data.CountItem("bpFangGuizhi"))
	_kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {
		"panel": "npcShop", "args": {"shop": "bpMerchantShop"}})
	await process_frame
	_shopView = _popupRoot.get_node_or_null("npcShopView")
	if _shopView == null:
		printerr("商店面板没开出来")
		_ok = false
	else:
		var _shop: Dictionary = _data.NpcShop("bpMerchantShop")
		var _entry := {}
		for _raw in (_shop.get("goods", []) as Array):
			if str((_raw as Dictionary).get("item", "")) == "bpFangGuizhi":
				_entry = _raw
		if _entry.is_empty():
			printerr("商店里没有桂汤图纸")
			_ok = false
		else:
			_shopView.call("Buy", _entry, _data.item("bpFangGuizhi"))
			if int(_data.GetCurrency("gold")) != _goldBefore - int(_entry.get("price", 0)):
				printerr("买图纸金币不对: %d -> %d" % [_goldBefore, int(_data.GetCurrency("gold"))])
				_ok = false
			if int(_data.CountItem("bpFangGuizhi")) != _itemBefore + 1:
				printerr("图纸没有进包")
				_ok = false
		if _shopView is UIView:
			(_shopView as UIView).close()
			await process_frame

	# 4) 学习列表直教：金币扣价、配方写入已学会
	var _goldLearnBefore := int(_data.GetCurrency("gold"))
	_kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {
		"panel": "learnList", "args": {"teach": "herbMasterTeach"}})
	await process_frame
	_learnView = _popupRoot.get_node_or_null("learnListView")
	if _learnView == null:
		printerr("学习列表没开出来")
		_ok = false
	else:
		var _teach: Dictionary = _data.NpcTeach("herbMasterTeach")
		var _offer := {}
		for _raw in (_teach.get("offers", []) as Array):
			if str((_raw as Dictionary).get("recipe", "")) == "alchemyFangGuizhi":
				_offer = _raw
		var _recipe: Dictionary = _rules.FindRecipe(_data, "alchemyFangGuizhi")
		if _offer.is_empty() or _recipe.is_empty():
			printerr("学习列表缺少桂汤条目")
			_ok = false
		else:
			if _data.IsRecipeLearned("bpFangGuizhi"):
				printerr("学习前不应该已学会")
				_ok = false
			_learnView.call("Learn", _offer, _recipe)
			if int(_data.GetCurrency("gold")) != _goldLearnBefore - int(_offer.get("price", 0)):
				printerr("学习金币不对: %d -> %d" % [_goldLearnBefore, int(_data.GetCurrency("gold"))])
				_ok = false
			if not _data.IsRecipeLearned("bpFangGuizhi"):
				printerr("学习后没有写入已学会")
				_ok = false

	print("NPC_FLOW_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)