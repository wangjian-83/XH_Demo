extends GameModule

# UI 模块: 装配 UIService, 登记各面板场景, 把打开请求转发给界面层 .

# 界面服务实例 .
var Ui: UIService


# 装配界面服务 .
func Setup() -> bool:
	Ui = UIService.new()
	Ui.name = "UIService"
	add_child(Ui)
	Ui.Setup(self)
	RegisterService(ConstDefine.SERVICE_UI, Ui)
	UIMgr.Bind(Ui)
	return true


# 登记全部面板并订阅打开请求 .
func Activate() -> bool:
	Ui.RegisterView(&"confirm", "res://Assets/Resources/UI/Views/ConfirmView.tscn")
	Ui.RegisterView(&"settings", "res://Assets/Resources/UI/Views/SettingsView.tscn")
	Ui.RegisterView(&"keybind", "res://Assets/Resources/UI/Views/KeybindView.tscn")
	Ui.RegisterView(&"character", "res://Assets/Resources/UI/Views/CharacterView.tscn")
	Ui.RegisterView(&"splitItem", "res://Assets/Resources/UI/Views/SplitItemView.tscn")
	Ui.RegisterView(&"dialogue", "res://Assets/Resources/UI/Views/DialogueView.tscn")
	# 商店, 制作, 钓鱼与功能面板场景 .
	Ui.RegisterView(&"shop", "res://Assets/Resources/UI/Shop/ShopView.tscn")
	Ui.RegisterView(&"craft", "res://Assets/Resources/UI/Craft/CraftView.tscn")
	Ui.RegisterView(&"fishing", "res://Assets/Resources/UI/Fishing/FishingPanel.tscn")
	Ui.RegisterView(&"npcShop", "res://Assets/Resources/UI/Npc/NpcShopView.tscn")
	Ui.RegisterView(&"learnList", "res://Assets/Resources/UI/Npc/LearnListView.tscn")
	Ui.RegisterView(&"battleItems", "res://Assets/Resources/UI/Battle/BattleItemPanel.tscn")
	Ui.RegisterView(&"talent", "res://Assets/Resources/UI/Meta/TalentView.tscn")
	Ui.RegisterView(&"heartMethod", "res://Assets/Resources/UI/Meta/HeartMethodView.tscn")
	# 建筑内景占位视图（全屏独立虚拟空间，按建筑在屋名单刷 NPC）
	Ui.RegisterView(&"buildingInterior", "res://Assets/Resources/UI/Building/BuildingInteriorView.tscn")
	# 订阅打开角色与设置请求 .
	Events().Subscribe(Topics.CHARACTER_OPEN_REQUESTED, OnCharacterRequested, 0, false, self)
	Events().Subscribe(Topics.SETTINGS_OPEN_REQUESTED, OnSettingsRequested, 0, false, self)
	# 事件触发打开功能面板 .
	Events().Subscribe(Topics.PANEL_OPEN_REQUESTED, OnPanelOpenRequested, 0, false, self)
	# 制作或附魔结算提示, 面板关着也弹 .
	Events().Subscribe(Topics.CRAFT_FINISHED, OnCraftFinished, 0, false, self)
	# 全局提示事件, 转到底部浮动提示层显示 .
	Events().Subscribe(Topics.UI_TOAST, OnUiToast, 0, false, self)
	return true


# 制作结算时弹浮动提示 .
func OnCraftFinished(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 去掉首尾空白的提示文本 .
	var _message := str((payload as Dictionary).get("message", "")).strip_edges()
	if _message.is_empty():
		return
	Ui.Toast(_message)


# 把 UI_TOAST 事件显示为底部浮动提示, kind 决定文字颜色 .
func OnUiToast(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 提示数据 .
	var _data: Dictionary = payload
	# 去掉首尾空白的提示文本 .
	var _text := str(_data.get("text", "")).strip_edges()
	if _text.is_empty():
		return
	# 提示类型, 决定停留时长与文字颜色 .
	var _kind := str(_data.get("kind", "info"))
	var _duration := 3.0 if _kind == "error" or _kind == "warn" else 2.0
	Ui.Toast(_text, _duration, _kind)


# 角色按钮请求, 开着就关, 没开就开 .
func OnCharacterRequested(_payload: Variant) -> void:
	if Ui.IsViewOpen(&"character"):
		Ui.CloseView(&"character")
		return
	Ui.OpenPopup(&"character")


# 设置按钮请求, 开着就关, 没开就开 .
func OnSettingsRequested(_payload: Variant) -> void:
	if Ui.IsViewOpen(&"settings"):
		Ui.CloseView(&"settings")
		return
	Ui.OpenPopup(&"settings", {}, true)


# 面板编号转视图, 已开着不叠第二层 .
func OnPanelOpenRequested(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 事件数据 .
	var _data: Dictionary = payload
	# 目标面板编号 .
	var _panel := str(_data.get("panel", "")).strip_edges()
	# 原始参数 .
	var _rawArgs: Variant = _data.get("args", {})
	# 规整为字典的参数 .
	var _viewArgs: Dictionary = _rawArgs if _rawArgs is Dictionary else {}
	match _panel:
		# 按面板编号分派打开或提示未知 .
		"npcShop":
			OpenPanelOnce(&"npcShop", _viewArgs)
		"learnList":
			OpenPanelOnce(&"learnList", _viewArgs)
		"craft":
			OpenCraftFeature(_viewArgs)
		# 天赋与心法共用直接打开 .
		"talent", "heartMethod":
			OpenPanelOnce(_panel, _viewArgs)
		_:
			Ui.Toast("未知功能面板：" + _panel)


# 打开制作面板, 工作台能力仍走 craft_capabilities 校验 .
func OpenCraftFeature(viewArgs: Dictionary) -> void:
	if Ui.IsViewOpen(&"craft"):
		Ui.CloseView(&"craft")
	# 制作入口标识 .
	var _door := str(viewArgs.get("door", "")).strip_edges()
	# 复制后传给面板的参数 .
	var _args := viewArgs.duplicate(true)
	if not _door.is_empty():
		_args["door"] = _door
	Ui.OpenPopup(&"craft", _args, false)


# 打开指定面板, 已开着就跳过 .
func OpenPanelOnce(viewId: StringName, viewArgs: Dictionary) -> void:
	if Ui.IsViewOpen(viewId):
		return
	Ui.OpenPopup(viewId, viewArgs, false)


# 摘掉界面服务 .
func Teardown() -> void:
	UIMgr.Unbind(Ui)
	Ui = null
	super.Teardown()
