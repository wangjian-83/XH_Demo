# 角色面板 , 展示角色属性，装备人偶，背包格子与物品详情 , 支持穿戴，卸下，学习图纸与心法，使用物品，分离放置和拖拽整理 .
extends UIView





# 背包分类筛选表 , 空键表示全部 .
const CATEGORY_FILTERS := [
	["", "全部"],
	["character", "角色"],
	["equipment", "装备"],
	# 其余分类筛选项 .
	["heart", "秘籍"],
	["artifact", "法器"],
	["material", "材料"],
	["consumable", "消耗"],
	["rune", "符文"],
	["blueprint", "图纸"],
]


# 属性面板固定行 , 含键，显示名与后缀 .
const STAT_ROWS := [
	["hp", "当前生命", ""],
	["mp", "当前法力", ""],
	["maxHp", "生命上限", ""],
	["maxMp", "法力上限", ""],
	["atk", "攻击", ""],
	# 防御与速度属性行 .
	["def", "防御", ""],
	["speed", "速度", ""],
	["crit", "暴击", "%"],
	["dodge", "闪避", "%"],
	["critDamage", "暴伤", "倍"],
]


# 面板与窗口边缘的留白 .
const EDGE_GAP := 8.0

# 面板默认宽高 .
const PANEL_SIZE := Vector2(520.0, 700.0)

# 属性列表左边距 .
const ATTR_X := 16.0

# 属性列表顶边距 .
const ATTR_Y := 48.0

# 属性行高 .
const ATTR_LINE := 22.0

# 属性文本宽度 .
const ATTR_WIDTH := 150.0

# 背包格边长 .
const BAG_CELL := 38.0

# 背包格间距 .
const BAG_GAP := 3.0

# 背包格起始横坐标 .
const BAG_X := 16.0

# 背包格起始纵坐标 .
const BAG_Y := 386.0

# 分类按钮横坐标 .
const CAT_X := 390.0

# 分类按钮起始纵坐标 .
const CAT_Y := 386.0

# 分类按钮尺寸 .
const CAT_BUTTON_SIZE := Vector2(40.0, 24.0)

# 分类按钮纵向步长 .
const CAT_BUTTON_STEP := 26.0

# 角色按钮尺寸 .
const HERO_ROW_SIZE := Vector2(76.0, 88.0)

# 角色按钮纵向步长 .
const HERO_ROW_STEP := 94.0

# 按百分比显示的属性键 .
const PERCENT_STAT_KEYS := ["crit", "dodge", "thorns", "skillDamage"]

# 主属性表之外的属性显示名 .
const EXTRA_STAT_LABELS := {
	"thorns": "反伤", "skillDamage": "技能伤害",
}

# 人偶槽位短名 .
const DOLL_SHORT_NAMES := {"weapon": "主手", "weaponOff": "副手"}

# 通用面板拖拽 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")

# 头像与物品贴图工具 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")

# 品质配色与文案工具 .
const ITEM_GRADE := preload("res://Assets/Scripts/UI/ItemGrade.gd")

# 新获得物品格边框色 .
const NEW_ITEM_FRAME_COLOR := Color(0.30, 0.85, 1.0, 1.0)


# 面板底板节点 .
@onready var panelBoard: Panel = %Board

# 四条边缘拖拽条 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]

# 角色名称与等级标签 .
@onready var heroNameLabel: Label = %HeroName

# 关闭按钮 .
@onready var closeButton: Button = %CloseButton

# 属性列表容器 .
@onready var attrList: Control = %AttrList

# 属性行模板标签 .
@onready var attrRowTemplate: Label = %AttrRow

# 人偶装备槽容器 .
@onready var dollGrid: Control = %DollGrid

# 金币图标 .
@onready var goldIcon: TextureRect = %GoldIcon

# 金币数量标签 .
@onready var goldLabel: Label = %GoldLabel
@onready var featherLabel: Label = %featherLabel

# 背包页签容器 .
@onready var bagTabs: Control = %BagTabs

# 整理背包按钮 .
@onready var bagSortButton: Button = %BagSort

# 背包格容器 .
@onready var bagGrid: Control = %BagGrid

# 背包格模板按钮 .
@onready var bagCellTemplate: Button = %BagCell

# 提示区滚动容器 .
@onready var hintScroll: ScrollContainer = %HintScroll

# 提示文本标签 .
@onready var hintLabel: Label = %Hint

# 角色按钮列表容器 .
@onready var heroList: Control = %HeroList

# 角色按钮模板 .
@onready var heroRowTemplate: Button = %HeroRow

# 分类按钮容器 .
@onready var categoryList: Control = %CategoryList

# 分类按钮模板 .
@onready var categoryButtonTemplate: Button = %CategoryButton


# 数据服务 .
var data = null

# 养成服务 .
var meta = null

# 当前查看的角色 id .
var heroId := ""

# 当前背包页号 .
var bag := 0

# 当前分类筛选键 .
var category := ""

# 装备槽名到人偶按钮 .
var dollButtons := {}

# 背包格按钮列表 .
var bagCells: Array = []

# 当前页各格显示的堆叠 .
var bagViewStacks: Array = []

# 当前页各格显示的装备实例 .
var bagViewInstances: Array = []

# 当前选中堆叠槽号 .
var bagSelectedSlot := -1

# 当前选中装备实例 uid .
var bagSelectedInstance := ""

# 拖拽后屏蔽点击的时间戳 .
var bagDragSuppressUntil := 0

# 上次点图纸的格号 .
var lastBlueprintClickSlot := -1

# 上次点图纸的毫秒时间 .
var lastBlueprintClickMs := 0

# 上次点心法书的格号 .
var lastHeartBookClickSlot := -1

# 上次点心法书的毫秒时间 .
var lastHeartBookClickMs := 0

# 上次点穿戴的格号 .
var lastEquipClickIndex := -1

# 上次点穿戴的毫秒时间 .
var lastEquipClickMs := 0

# 上次点增益物品的格号 .
var lastBuffClickSlot := -1

# 上次点增益物品的毫秒时间 .
var lastBuffClickMs := 0

# 分离后暂存的源槽号 , 负一表示没有 .
var heldSlot := -1

# 分离后暂存的堆叠 .
var heldStack: Dictionary = {}

# 分离后跟随鼠标的预览节点 .
var heldPreview: Control = null

# 角色按钮与角色 id 的对应表 .
var heroButtons: Array = []

# 分类按钮与分类键的对应表 .
var categoryButtons: Array = []

# 拖拽组件 .
var panelDrag = null

# 附魔选装回调 , 正在选目标时有值 .
var enchantPickCb := Callable()

# 新物品高亮样式 .
var newItemFrame: StyleBoxFlat = null

# 选中高亮样式 .
var selectFrame: StyleBoxFlat = null



# 进入附魔选目标状态 , 提示点击已穿戴装备 .
func BeginEnchantTargetPick(callback: Callable) -> void:
	enchantPickCb = callback
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hintLabel.text = "点击一件已穿戴装备进行附魔"
	RefreshDoll(meta.HeroSummary(heroId))



# 退出附魔选目标状态 .
func EndEnchantTargetPick() -> void:
	enchantPickCb = Callable()
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	RefreshDoll(meta.HeroSummary(heroId))



# 面板打开时初始化模板，按钮，拖拽与事件订阅 , 并聚焦新物品 .
func OnOpen() -> void:
	data = DataMgr.Instance
	meta = MetaMgr.Instance
	if data == null or meta == null:
		hintLabel.text = "数据或养成模块没装载"
		return
	# 隐藏各类模板节点 .
	attrRowTemplate.visible = false
	bagCellTemplate.visible = false
	heroRowTemplate.visible = false
	categoryButtonTemplate.visible = false
	goldIcon.texture = Kernel.Assets.LoadIcon("coins")
	CollectDollButtons()
	# 遍历装备槽绑定交互 .
	for _slot in dollButtons.keys():
		# 当前槽位的按钮 .
		var _doll := dollButtons[_slot] as Button
		if _doll != null:
			_doll.pressed.connect(OnDollSlotPressed.bind(str(_slot)))
			_doll.set_drag_forwarding(
				Callable(self, "DollDragData").bind(str(_slot)),
				Callable(self, "BagCanDrop"),
				Callable(self, "BagDrop"))
	# 生成背包格, 角色按钮与分类按钮 .
	BuildBagCells()
	BuildHeroButtons()
	BuildCategoryButtons()
	closeButton.pressed.connect(func() -> void: Close())
	# 遍历背包页签按钮 .
	for _child in bagTabs.get_children():
		# 当前页签按钮 .
		var _tab := _child as Button
		if _tab == null or not str(_tab.name).begins_with("Tab"):
			continue
		# 从节点名解析出页号 .
		var _index := int(str(_tab.name).trim_prefix("Tab")) - 1
		if _index >= 0 and _index < DataModelDefine.BAG_COUNT:
			_tab.pressed.connect(SelectBag.bind(_index))
	bagSortButton.pressed.connect(OnSortBag)
	# 接入面板拖拽与窗口尺寸变化 .
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(panelBoard, panelBoard, self, dragStrips)
	resized.connect(PlacePanel)
	Kernel.Events.Subscribe(Topics.INVENTORY_CHANGED, OnInventoryChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.CURRENCY_CHANGED, onCurrencyChanged, 0, false, self)
	SelectHero(str(Args.get("heroId", "")))
	FocusPendingNewItem()
	PlacePanel()



# 返回键先取消暂存操作 , 没有再关闭面板 .
func OnBack() -> bool:
	if heldSlot >= 0:
		CancelHeld()
		return true
	Close()
	return true



# 有暂存预览时让它跟随鼠标 .
func _process(_delta: float) -> void:
	if heldPreview != null:
		heldPreview.position = get_global_mouse_position()



# 按窗口可用空间调整面板尺寸与位置 , 拖拽中只做边界钳制 .
func PlacePanel() -> void:
	# 默认面板尺寸 .
	var _panelSize := PANEL_SIZE
	if size.x > 0.0 and size.y > 0.0:
		_panelSize = Vector2(minf(PANEL_SIZE.x, size.x - EDGE_GAP * 2.0),
			minf(PANEL_SIZE.y, size.y - EDGE_GAP * 2.0))
	panelBoard.size = _panelSize
	# 拖拽中只做边界钳制 .
	if panelDrag != null and panelDrag.Dragged:
		panelDrag.ClampIntoView()
		return
	panelBoard.position = Vector2(
		maxf(0.0, size.x - _panelSize.x - EDGE_GAP),
		maxf(0.0, (size.y - _panelSize.y) * 0.5))



# 收集人偶区里以 Slot 开头的装备槽按钮 .
func CollectDollButtons() -> void:
	# 遍历人偶区子节点 .
	for _child in dollGrid.get_children():
		# 当前子节点按钮 .
		var _button := _child as Button
		if _button == null:
			continue
		# 从按钮名解析出槽位键 .
		var _slot := str(_button.name).trim_prefix("Slot_")
		if _slot != str(_button.name):
			dollButtons[_slot] = _button



# 点装备槽 , 正在附魔时交给回调 , 否则选中并显示详情 .
func OnDollSlotPressed(slot: String) -> void:
	# 当前角色已穿戴表 .
	var _entry: Dictionary = meta.Equipped(heroId)
	# 该槽位的装备实例 uid .
	var _uid := str(_entry.get(slot, ""))
	if _uid.is_empty():
		hintLabel.text = "这个槽位没有装备"
		return
	if enchantPickCb.is_valid():
		enchantPickCb.call(_uid)
		return
	bagSelectedSlot = -1
	bagSelectedInstance = _uid
	# 取装备实例详情 .
	var _instance: Dictionary = meta.EquipmentInstance(_uid)
	ShowInstanceDetail(_instance)
	FocusHintEnd("已选中 %s，拖到背包可卸下" % str(_instance.get("name",
		MetaModelDefine.SLOT_NAMES.get(slot, slot))))



# 生成从装备槽拖出的拖拽数据 .
func DollDragData(_atPosition: Vector2, slot: String) -> Variant:
	# 当前角色已穿戴表 .
	var _entry: Dictionary = meta.Equipped(heroId)
	# 该槽位的装备实例 uid .
	var _uid := str(_entry.get(slot, ""))
	if _uid.is_empty():
		return null
	# 取装备实例详情 .
	var _instance: Dictionary = meta.EquipmentInstance(_uid)
	if _instance.is_empty():
		return null
	# 槽位对应的按钮 .
	var _button := dollButtons.get(slot, null) as Button
	if _button != null and _button.icon != null and get_viewport() != null \
			and get_viewport().gui_is_dragging():
		set_drag_preview(BagDragPreview(_button))
	# 组装从装备槽拖出的数据包 .
	return {
		"uid": _uid,
		"defId": str(_instance.get("defId", "")),
		"fromSlot": -1,
		"fromDoll": true,
		"dollSlot": slot,
		"heroId": heroId,
	}



# 复制模板生成整页背包格 , 绑定点击与拖拽转发 .
func BuildBagCells() -> void:
	
	# 模板选中框节点 .
	var _templateMarker := bagCellTemplate.get_node_or_null("Select") as Control
	if _templateMarker != null:
		# 模板选中框样式 .
		var _base := _templateMarker.get_theme_stylebox("panel")
		if _base is StyleBoxFlat:
			selectFrame = _base as StyleBoxFlat
			newItemFrame = (_base as StyleBoxFlat).duplicate() as StyleBoxFlat
			newItemFrame.border_color = NEW_ITEM_FRAME_COLOR
	# 按背包格数生成格子 .
	for _i in range(DataModelDefine.BAG_SIZE):
		# 复制出的背包格按钮 .
		var _cell := bagCellTemplate.duplicate() as Button
		_cell.visible = true
		bagGrid.add_child(_cell)
		# 当前列号 .
		var _col := _i % DataModelDefine.BAG_COLS
		# 当前行号 .
		var _row := int(_i / float(DataModelDefine.BAG_COLS))
		_cell.position = Vector2(
			BAG_X + _col * (BAG_CELL + BAG_GAP),
			BAG_Y + _row * (BAG_CELL + BAG_GAP))
		_cell.size = Vector2(BAG_CELL, BAG_CELL)
		# 记录格子并绑定点击与拖拽 .
		bagCells.append(_cell)
		_cell.pressed.connect(OnBagCellPressed.bind(_i))
		_cell.set_drag_forwarding(
			Callable(self, "BagDragData").bind(_i),
			Callable(self, "BagCanDrop").bind(_i),
			Callable(self, "BagDrop").bind(_i))



# 按已拥有角色生成角色切换按钮 .
func BuildHeroButtons() -> void:
	# 角色按钮序号 .
	var _index := 0
	# 遍历已拥有的角色 .
	for _heroId in meta.OwnedHeroIds():
		# 复制出的角色按钮 .
		var _row := heroRowTemplate.duplicate() as Button
		# 角色摘要数据 .
		var _summary: Dictionary = meta.HeroSummary(str(_heroId))
		# 角色基础定义 .
		var _base: Dictionary = data.Hero(str(_heroId))
		_row.visible = true
		_row.position = Vector2(0.0, _index * HERO_ROW_STEP)
		_row.size = HERO_ROW_SIZE
		# 角色头像贴图 .
		var _portrait: Texture2D = HERO_PORTRAIT.Texture(Kernel.Assets, _summary)
		# 按钮上的头像节点 .
		var _portraitNode := _row.get_node_or_null("Box/Portrait") as TextureRect
		if _portraitNode != null:
			_portraitNode.texture = _portrait if _portrait != null else Kernel.Assets.LoadIcon(str(_summary.get("icon", "knight-banner")))
		# 按钮上的名字标签 .
		var _nameNode := _row.get_node_or_null("Box/Name") as Label
		if _nameNode != null:
			_nameNode.text = str(_summary.get("name", _heroId))
		_row.icon = null
		_row.text = ""
		# 设置角色提示, 品质边框与点击事件 .
		_row.tooltip_text = "Lv.%d · 境界 %s" % [int(_summary.get("level", 1)), ITEM_GRADE.RarityText(_base)]
		ITEM_GRADE.ApplyBorder(_row, ITEM_GRADE.RarityColor(_base))
		_row.pressed.connect(SelectHero.bind(str(_heroId)))
		heroList.add_child(_row)
		heroButtons.append([str(_heroId), _row])
		_index += 1
	heroList.custom_minimum_size = Vector2(HERO_ROW_SIZE.x, maxf(HERO_ROW_STEP * _index, 1.0))
	heroList.size = heroList.custom_minimum_size



# 选中角色 , 不存在时退回第一个已拥有角色 .
func SelectHero(targetId: String) -> void:
	# 要选中的角色 id .
	var _target := targetId
	if not meta.OwnsHero(_target):
		# 已拥有角色 id 列表 .
		var _owned: Array = meta.OwnedHeroIds()
		_target = str(_owned[0]) if not _owned.is_empty() else ""
	heroId = _target
	Refresh()



# 切换背包页并清掉选中 .
func SelectBag(bagIndex: int) -> void:
	bag = clampi(bagIndex, 0, DataModelDefine.BAG_COUNT - 1)
	bagSelectedSlot = -1
	Refresh()



# 整理当前背包并提示结果 .
func OnSortBag() -> void:
	# 整理背包的结果 .
	var _result: Dictionary = data.SortBag(bag)
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "整理失败"))
		return
	bagSelectedSlot = -1
	hintLabel.text = "背包已整理"
	RefreshBag()



# 按分类筛选表生成分类按钮 .
func BuildCategoryButtons() -> void:
	# 清掉旧的分类按钮 .
	for _child in categoryList.get_children():
		if _child != categoryButtonTemplate:
			categoryList.remove_child(_child)
			_child.queue_free()
	categoryButtons.clear()
	# 分类按钮序号 .
	var _index := 0
	# 遍历分类筛选表 .
	for _entry in CATEGORY_FILTERS:
		# 复制出的分类按钮 .
		var _button := categoryButtonTemplate.duplicate() as Button
		_button.visible = true
		_button.text = str(_entry[1])
		_button.position = Vector2(CAT_X, CAT_Y + _index * CAT_BUTTON_STEP)
		_button.size = CAT_BUTTON_SIZE
		_button.pressed.connect(SelectCategory.bind(str(_entry[0])))
		categoryList.add_child(_button)
		categoryButtons.append([str(_entry[0]), _button])
		_index += 1



# 切分类 , 非全部时回到第一页并刷新 .
func SelectCategory(categoryName: String) -> void:
	category = categoryName
	if not category.is_empty():
		bag = 0
	RefreshCategoryButtons()
	RefreshBag()



# 刷新页签，分类，角色按钮，名称，属性，人偶，背包与金币 .
func Refresh() -> void:
	RefreshTabs()
	RefreshCategoryButtons()
	RefreshHeroButtons()
	# 当前角色摘要 .
	var _summary: Dictionary = meta.HeroSummary(heroId)
	# 当前角色基础定义 .
	var _heroDef: Dictionary = data.Hero(heroId) if not heroId.is_empty() else {}
	# 角色境界文本 .
	var _realm := ITEM_GRADE.RarityText(_heroDef)
	heroNameLabel.text = "%s  Lv.%d%s" % [
		str(_summary.get("name", "—")), int(_summary.get("level", 1)),
		"" if _realm.is_empty() else " · " + _realm]
	RefreshAttrs(_summary)
	RefreshDoll(_summary)
	RefreshBag()
	goldLabel.text = str(data.GetCurrency("gold"))
	featherLabel.text = str(data.GetCurrency("feather"))


func onCurrencyChanged(_payload: Variant) -> void:
	if data != null:
		goldLabel.text = str(data.GetCurrency("gold"))
		featherLabel.text = str(data.GetCurrency("feather"))



# 刷背包页签按下状态 .
func RefreshTabs() -> void:
	# 遍历背包页签 .
	for _child in bagTabs.get_children():
		# 当前页签按钮 .
		var _tab := _child as Button
		if _tab == null or not str(_tab.name).begins_with("Tab"):
			continue
		# 从节点名解析出页号 .
		var _index := int(str(_tab.name).trim_prefix("Tab")) - 1
		_tab.set_pressed_no_signal(_index == bag)



# 刷角色按钮按下状态 .
func RefreshHeroButtons() -> void:
	# 遍历角色按钮对 .
	for _pair in heroButtons:
		# 角色按钮节点 .
		var _button := _pair[1] as Button
		_button.set_pressed_no_signal(str(_pair[0]) == heroId)



# 刷分类按钮按下状态 .
func RefreshCategoryButtons() -> void:
	# 遍历分类按钮对 .
	for _pair in categoryButtons:
		# 分类按钮节点 .
		var _button := _pair[1] as Button
		_button.set_pressed_no_signal(str(_pair[0]) == category)



# 按属性行重填角色属性列表 .
func RefreshAttrs(summary: Dictionary) -> void:
	# 清掉旧的属性行 .
	for _child in attrList.get_children():
		if _child == attrRowTemplate:
			continue
		_child.queue_free()
	# 属性行序号 .
	var _index := 0
	# 遍历属性行定义 .
	for _row in STAT_ROWS:
		# 复制出的属性标签 .
		var _label := attrRowTemplate.duplicate() as Label
		_label.visible = true
		_label.text = "%s：%s" % [str(_row[1]), StatText(summary.get(_row[0], 0), str(_row[2]))]
		_label.position = Vector2(ATTR_X, ATTR_Y + _index * ATTR_LINE)
		_label.size = Vector2(ATTR_WIDTH, ATTR_LINE)
		attrList.add_child(_label)
		_index += 1



# 刷新人偶槽图标，名字与品质边框 .
func RefreshDoll(summary: Dictionary) -> void:
	# 已穿戴装备表 .
	var _equipped: Dictionary = summary.get("equipped", {}) as Dictionary
	# 遍历装备槽位 .
	for _slot in MetaModelDefine.EQUIP_SLOTS:
		# 槽位对应的按钮 .
		var _button := dollButtons.get(_slot, null) as Button
		if _button == null:
			continue
		# 槽位全名 .
		var _fullName := str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot))
		# 槽位短名 .
		var _slotName := str(DOLL_SHORT_NAMES.get(_slot, _fullName))
		# 槽位上的装备实例 .
		var _instance: Dictionary = meta.EquipmentInstance(str(_equipped.get(_slot, "")))
		if _instance.is_empty():
			_button.icon = null
			_button.text = _slotName
			_button.tooltip_text = _fullName
			ITEM_GRADE.ResetBorder(_button)
		# 槽位有装备时显示图标与名字 .
		else:
			_button.icon = Kernel.Assets.LoadIcon(str(_instance.get("icon", "")))
			_button.text = ""
			_button.tooltip_text = str(_instance.get("name", ""))
			# 装备定义 .
			var _def: Dictionary = data.Item(str(_instance.get("defId", "")))
			# 品质取色依据 .
			var _gradeDef: Dictionary = _def if not _def.is_empty() else {"quality": int(_instance.get("quality", 1))}
			ITEM_GRADE.ApplyBorder(_button, ITEM_GRADE.TierColor(_gradeDef))



# 重填当前背包页格子 , 跳过暂存中的槽位并刷新选中态 .
func RefreshBag() -> void:
	# 当前页的背包条目 .
	var _entries := BagEntriesForPage(bag)
	bagViewStacks.resize(bagCells.size())
	bagViewStacks.fill({})
	bagViewInstances.resize(bagCells.size())
	bagViewInstances.fill({})
	# 遍历当前页格子 .
	for _i in range(bagCells.size()):
		# 当前格子按钮 .
		var _cell := bagCells[_i] as Button
		# 当前格子的条目 .
		var _entry: Dictionary = _entries[_i] if _i < _entries.size() else {}
		# 散装装备实例 .
		var _rawInstance: Variant = _entry.get("__instance", null)
		# 规范化为字典 .
		var _instance: Dictionary = _rawInstance if _rawInstance is Dictionary else {}
		if not _instance.is_empty():
			bagViewInstances[_i] = _instance
			ClearBagCell(_cell)
			RenderInstanceCell(_cell, _instance)
			continue
		# 当前格子的堆叠 .
		var _stack: Dictionary = _entry
		if not _stack.is_empty() and int(_stack.get("slot", -1)) == heldSlot:
			_stack = {}
		bagViewStacks[_i] = _stack
		if _stack.is_empty():
			ClearBagCell(_cell)
			continue
		# 堆叠物品定义 .
		var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
		if _def.is_empty() and _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
			RenderInstanceCell(_cell, _stack.get("equip"))
			continue
		# 堆叠数量 .
		var _qty := int(_stack.get("qty", 1))
		_cell.icon = HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, _def)
		_cell.text = ""
		_cell.tooltip_text = "%s · %s · %s ×%d" % [
			ITEM_GRADE.TierText(_def), str(_def.get("categoryName", "")),
			str(_def.get("name", "")), _qty]
		# 堆叠附带的装备数据 .
		var _payload: Variant = _stack.get("equip", null)
		if _payload is Dictionary and not (_payload as Dictionary).is_empty():
			# 词条名列表 .
			var _affixNames: Array = []
			# 遍历装备词条 .
			for _affixId in ((_payload as Dictionary).get("affixes", []) as Array):
				_affixNames.append(str(data.Affix(str(_affixId)).get("name", _affixId)))
			if not _affixNames.is_empty():
				_cell.tooltip_text += "\n词条：%s" % " / ".join(_affixNames)
		SetBagCategory(_cell, _def, _qty)
	RefreshBagSelection()



# 取某背包页对应的条目 , 按整页格数补齐空位 .
func BagEntriesForPage(bagIndex: int) -> Array:
	# 全部条目列表 .
	var _all: Array
	if category.is_empty():
		_all = AllEntries()
	else:
		_all = CategoryEntries()
	# 当前页起始下标 .
	var _offset := bagIndex * DataModelDefine.BAG_SIZE
	# 当前页条目 .
	var _page: Array = []
	# 按格数补齐当前页 .
	for _i in range(DataModelDefine.BAG_SIZE):
		_page.append(_all[_offset + _i] if _offset + _i < _all.size() else {})
	return _page



# 取全部背包条目 .
func AllEntries() -> Array:
	return SortedEntries("")



# 取当前分类的背包条目 .
func CategoryEntries() -> Array:
	return SortedEntries(category)



# 收集并排序堆叠 , 再把散装装备实例接在后面 .
func SortedEntries(categoryFilter: String) -> Array:
	# 排序后的条目列表 .
	var _stacks: Array = []
	# 遍历背包堆叠 .
	for _raw in data.Board():
		if not (_raw is Dictionary):
			continue
		if not categoryFilter.is_empty():
			# 堆叠物品定义 .
			var _rowDef: Dictionary = data.Item(str((_raw as Dictionary).get("defId", "")))
			# 物品分类键 .
			var _rowCategory := str(_rowDef.get("category", ""))
			if _rowCategory.is_empty():
				# 堆叠附带的装备数据 .
				var _payload: Variant = (_raw as Dictionary).get("equip", null)
				if _payload is Dictionary and not (_payload as Dictionary).is_empty():
					_rowCategory = "equipment"
			if _rowCategory != categoryFilter:
				continue
		_stacks.append(_raw)
	_stacks.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int((a as Dictionary).get("slot", 0)) < int((b as Dictionary).get("slot", 0)))
	# 追加散装装备条目 .
	for _raw in LooseEquipment():
		_stacks.append({"__instance": _raw})
	return _stacks



# 取未穿戴的装备实例 , 分类为装备时把已穿戴的也附上 .
func LooseEquipment() -> Array:
	# 装备实例结果列表 .
	var _result: Array = []
	if not (category.is_empty() or category == "equipment"):
		return _result
	# 已穿戴实例列表 .
	var _worn: Array = []
	# 遍历已拥有的装备实例 .
	for _raw in meta.OwnedEquipment():
		# 当前装备实例 .
		var _instance: Dictionary = _raw
		if str(meta.EquipmentOwner(str(_instance.get("uid", "")))).is_empty():
			_result.append(_instance)
		else:
			_worn.append(_instance)
	if category == "equipment":
		_result.append_array(_worn)
	return _result



# 把装备实例画到背包格上 .
func RenderInstanceCell(cell: Button, instance: Dictionary) -> void:
	# 装备定义 .
	var _def: Dictionary = data.Item(str(instance.get("defId", "")))
	# 品质取色依据 .
	var _gradeDef: Dictionary = _def if not _def.is_empty() else {"quality": int(instance.get("quality", 1))}
	# 装备穿戴者 .
	var _owner := str(meta.EquipmentOwner(str(instance.get("uid", ""))))
	# 穿戴状态文本 .
	var _labelText := "已穿戴" if not _owner.is_empty() else "未装备"
	cell.icon = Kernel.Assets.LoadIcon(str(instance.get("icon", "")))
	cell.text = ""
	cell.tooltip_text = "%s · %s · %s" % [_labelText, ITEM_GRADE.TierText(_gradeDef), str(instance.get("name", ""))]
	# 分类角标节点 .
	var _categoryLabel := cell.get_node_or_null("Category") as Label
	if _categoryLabel != null:
		_categoryLabel.text = _labelText
		_categoryLabel.visible = true
		_categoryLabel.add_theme_color_override("font_color", ITEM_GRADE.TierTextColor(_gradeDef))
	# 数量角标节点 .
	var _qtyLabel := cell.get_node_or_null("Qty") as Label
	if _qtyLabel != null:
		_qtyLabel.visible = false
	ITEM_GRADE.ResetBorder(cell)
	ITEM_GRADE.ApplyBorder(cell, ITEM_GRADE.TierColor(_gradeDef))



# 刷新格子选中框与新物品高亮框 .
func RefreshBagSelection() -> void:
	# 遍历当前页格子 .
	for _i in range(bagCells.size()):
		# 选中框节点 .
		var _marker := (bagCells[_i] as Button).get_node_or_null("Select") as Control
		if _marker == null:
			continue
		# 当前格子的堆叠 .
		var _stack := BagStack(_i)
		# 当前格子的装备实例 .
		var _instance := BagInstance(_i)
		# 是否为新获得物品 .
		var _isNew := (not _stack.is_empty() and IsNewItemUid(str(_stack.get("uid", "")))) \
			or (not _instance.is_empty() and IsNewItemUid(str(_instance.get("uid", ""))))
		_marker.visible = (not _stack.is_empty() \
			and int(_stack.get("slot", -1)) == bagSelectedSlot) \
			or (not _instance.is_empty() \
			and str(_instance.get("uid", "")) == bagSelectedInstance) \
			or _isNew
		# 按新物品或选中状态切换高亮框样式 .
		if _isNew and newItemFrame != null:
			_marker.add_theme_stylebox_override("panel", newItemFrame)
		elif selectFrame != null:
			_marker.add_theme_stylebox_override("panel", selectFrame)
		else:
			_marker.remove_theme_stylebox_override("panel")



# 跳到最新获得物品所在页并选中 , 显示其详情 .
func FocusPendingNewItem() -> void:
	if data == null:
		return
	# 新物品 uid 列表 .
	var _uids: Array = data.NewItemUids()
	# 从后往前找新物品 .
	for _i in range(_uids.size() - 1, -1, -1):
		# 当前新物品的 uid .
		var _uid := str(_uids[_i])
		if not data.IsNewItem(_uid):
			continue
		# 背包堆叠查找结果 .
		var _stack := FindBoardStack(_uid)
		# 装备实例查找结果 .
		var _instance: Dictionary = {}
		if _stack.is_empty() and meta != null:
			_instance = meta.EquipmentInstance(_uid)
		if _stack.is_empty() and _instance.is_empty():
			data.ClearNewItem(_uid)
			continue
		# 物品所在的页号 .
		var _page := EntryPageOf(_uid)
		if _page >= 0:
			bag = _page
		bagSelectedSlot = int(_stack.get("slot", -1)) if not _stack.is_empty() else -1
		bagSelectedInstance = _uid if _stack.is_empty() else ""
		Refresh()
		if _stack.is_empty():
			ShowInstanceDetail(_instance)
		else:
			# 堆叠物品定义 .
			var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
			if _def.is_empty() and _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
				ShowInstanceDetail(_stack.get("equip"))
			else:
				ShowItemDetail(_def, int(_stack.get("qty", 1)))
		RefreshBagSelection()
		return



# 按 uid 找背包堆叠 .
func FindBoardStack(uid: String) -> Dictionary:
	# 遍历背包堆叠 .
	for _raw in data.Board():
		if _raw is Dictionary and str((_raw as Dictionary).get("uid", "")) == uid:
			return _raw
	return {}



# 算某 uid 所在背包页号 , 找不到返回负一 .
func EntryPageOf(uid: String) -> int:
	# 当前分类的条目列表 .
	var _entries := SortedEntries(category)
	# 遍历条目查找页号 .
	for _i in range(_entries.size()):
		# 当前条目 .
		var _entry: Dictionary = _entries[_i]
		# 条目 uid .
		var _entryUid := ""
		if _entry.get("__instance") is Dictionary:
			_entryUid = str((_entry.get("__instance") as Dictionary).get("uid", ""))
		else:
			_entryUid = str(_entry.get("uid", ""))
		if _entryUid == uid:
			return int(_i / float(DataModelDefine.BAG_SIZE))
	return -1



# 判断 uid 是否仍带新物品标记 .
func IsNewItemUid(uid: String) -> bool:
	return not uid.is_empty() and data != null and data.IsNewItem(uid)



# 写堆叠格的分类角标，数量角标与品质边框 .
func SetBagCategory(cell: Button, def: Dictionary, qty: int) -> void:
	# 物品分类键 .
	var _category := str(def.get("category", ""))
	# 分类角标节点 .
	var _categoryLabel := cell.get_node_or_null("Category") as Label
	if _categoryLabel != null:
		_categoryLabel.text = str(DataModelDefine.CATEGORY_NAMES.get(_category, _category))
		_categoryLabel.visible = not _categoryLabel.text.is_empty()
		_categoryLabel.add_theme_color_override("font_color", ITEM_GRADE.TierTextColor(def))
	# 数量角标节点 .
	var _qtyLabel := cell.get_node_or_null("Qty") as Label
	if _qtyLabel != null:
		_qtyLabel.text = str(qty)
		_qtyLabel.visible = true
	ITEM_GRADE.ResetBorder(cell)
	ITEM_GRADE.ApplyBorder(cell, ITEM_GRADE.TierColor(def))



# 清空格子图标，文本，角标与边框 .
func ClearBagCell(cell: Button) -> void:
	cell.icon = null
	cell.text = ""
	cell.tooltip_text = ""
	ITEM_GRADE.ResetBorder(cell)
	
	# 普通态样式 .
	var _flat := cell.get_theme_stylebox("normal")
	if _flat != null:
		# 清掉其它状态的样式 .
		for _state in ITEM_GRADE.STATES:
			if _state != "normal":
				cell.add_theme_stylebox_override(_state, _flat)
	# 分类角标节点 .
	var _categoryLabel := cell.get_node_or_null("Category") as Label
	if _categoryLabel != null:
		_categoryLabel.visible = false
	# 数量角标节点 .
	var _qtyLabel := cell.get_node_or_null("Qty") as Label
	if _qtyLabel != null:
		_qtyLabel.visible = false
	# 选中框节点 .
	var _marker := cell.get_node_or_null("Select") as Control
	if _marker != null:
		_marker.visible = false



# 在提示区显示普通物品详情 .
func ShowItemDetail(def: Dictionary, qty: int) -> void:
	if def.is_empty():
		ClearItemDetail()
		return
	# 物品名称 .
	var _itemName := str(def.get("name", def.get("tag", "")))
	# 物品描述 .
	var _desc := ITEM_GRADE.DescText(def)
	# 物品详情行 .
	var _lines: Array = [
		"%s ×%d" % [_itemName, maxi(1, qty)],
		"品质：" + ITEM_GRADE.TierText(def),
		"类型：" + ItemTypeText(def),
	]
	# 价格文本 .
	var _priceText := PriceText(def)
	if not _priceText.is_empty():
		_lines.append("价格：" + _priceText)
	_lines.append_array(AttrBlock(ItemAttrLines(def)))
	_lines.append("描述：" + ("—" if _desc.is_empty() else _desc))
	hintLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hintLabel.text = "\n".join(_lines)
	hintScroll.scroll_vertical = 0



# 在提示区显示装备实例详情 , 含词条，技能与附魔 .
func ShowInstanceDetail(instance: Dictionary) -> void:
	# 装备定义 .
	var _def: Dictionary = data.Item(str(instance.get("defId", "")))
	# 装备穿戴者 .
	var _owner := str(meta.EquipmentOwner(str(instance.get("uid", ""))))
	# 穿戴状态文本 .
	var _stateText := "已穿戴" if not _owner.is_empty() else "未装备"
	if str(instance.get("category", "equipment")) != "equipment":
		_stateText = ""
	# 品质取色依据 .
	var _gradeDef: Dictionary = instance if int(instance.get("quality", 0)) > 0 else _def
	# 装备描述 .
	var _desc := ITEM_GRADE.DescText(_def)
	# 装备标题 .
	var _title := str(instance.get("name", _def.get("name", "")))
	if not _stateText.is_empty():
		_title = "%s（%s）" % [_title, _stateText]
	# 装备详情行 .
	var _lines: Array = [
		_title,
		"品质：" + ITEM_GRADE.TierText(_gradeDef),
		"类型：" + InstanceTypeText(instance, _def),
	]
	# 价格文本 .
	var _priceText := PriceText(_def)
	if not _priceText.is_empty():
		_lines.append("价格：" + _priceText)
	_lines.append_array(AttrBlock(InstanceAttrLines(instance)))
	_lines.append("描述：" + ("—" if _desc.is_empty() else _desc))
	hintLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hintLabel.text = "\n".join(_lines)
	hintScroll.scroll_vertical = 0



# 把属性行整理成提示文本行 .
func AttrBlock(attrLines: Array) -> Array:
	if attrLines.is_empty():
		return ["属性：—"]
	# 属性文本行 .
	var _lines: Array = ["属性：" + str(attrLines[0])]
	# 追加剩余属性行 .
	for _i in range(1, attrLines.size()):
		_lines.append(str(attrLines[_i]))
	return _lines



# 拼出物品类型显示文本 .
func ItemTypeText(def: Dictionary) -> String:
	# 物品分类键 .
	var _category := str(def.get("category", ""))
	# 分类显示名 .
	var _categoryName := str(DataModelDefine.CATEGORY_NAMES.get(_category, ""))
	if _categoryName.is_empty():
		_categoryName = str(def.get("categoryName", _category))
	# 细分类型文本 .
	var _subType := ""
	match _category:
		"equipment":
			# 物品的授予数据 .
			var _grant: Variant = def.get("grant", {})
			# 装备槽位键 .
			var _slot := ""
			if _grant is Dictionary:
				_slot = str((_grant as Dictionary).get("slot", "")).strip_edges()
			if not _slot.is_empty():
				_subType = str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot))
			else:
				_subType = str(DataModelDefine.EQUIP_TYPE_NAMES.get(str(def.get("equipType", "")), ""))
		# 其余分类按各自类型表取细分名 .
		"material":
			_subType = str(DataModelDefine.MATERIAL_TYPE_NAMES.get(str(def.get("materialType", "")), ""))
		"rune":
			_subType = str(DataModelDefine.RUNE_TYPE_NAMES.get(str(def.get("runeType", "")), ""))
		"consumable":
			_subType = str(DataModelDefine.BATTLE_ITEM_TYPE_NAMES.get(BattleItemRules.TypeOf(def), ""))
	if _subType.is_empty():
		return _categoryName
	return "%s · %s" % [_categoryName, _subType]



# 拼出装备实例类型显示文本 .
func InstanceTypeText(instance: Dictionary, def: Dictionary) -> String:
	# 实例槽位键 .
	var _slot := str(instance.get("slot", ""))
	if not _slot.is_empty():
		# 槽位显示名 .
		var _slotName := str(instance.get("slotName", MetaModelDefine.SLOT_NAMES.get(_slot, _slot)))
		return "装备 · %s" % _slotName
	if def.is_empty():
		# 实例分类键 .
		var _category := str(instance.get("category", ""))
		if _category.is_empty():
			return "装备"
		return str(DataModelDefine.CATEGORY_NAMES.get(_category, _category))
	return ItemTypeText(def)



# 拼出价格文本 , 无价格时返回空 .
func PriceText(def: Dictionary) -> String:
	# 物品价格 .
	var _price := int(def.get("price", 0))
	return "" if _price <= 0 else "%d 金币" % _price



# 取物品属性行 , 战斗道具改列战斗效果 .
func ItemAttrLines(def: Dictionary) -> Array:
	# 物品属性修正行 .
	var _lines := ModsLines(def.get("stats", {}) as Dictionary)
	if not _lines.is_empty():
		return _lines
	if BattleItemRules.IsBattleItem(def):
		return BattleEffectLines(def)
	return []



# 取装备实例属性行 , 含词条，技能与附魔 .
func InstanceAttrLines(instance: Dictionary) -> Array:
	# 实例属性修正行 .
	var _lines: Array = ModsLines(instance.get("stats", {}) as Dictionary)
	# 遍历装备词条 .
	for _affixId in instance.get("affixes", []):
		# 词条定义 .
		var _affix: Dictionary = data.Affix(str(_affixId))
		# 词条修正文本 .
		var _affixMods := ModsText(_affix.get("mods", {}) as Dictionary)
		_lines.append(("词条「%s」" % str(_affix.get("name", _affixId))) \
			+ ("" if _affixMods.is_empty() else "：" + _affixMods))
	# 遍历装备技能 .
	for _skillId in instance.get("skillIds", []):
		# 技能键文本 .
		var _skillKey := ConstDefine.IdText(_skillId)
		_lines.append("技能「%s」" % str(data.Skill(_skillKey).get("name", _skillKey)))
	# 附魔词条 id .
	var _enchantId := str(instance.get("enchantId", ""))
	if not _enchantId.is_empty():
		# 附魔定义 .
		var _enchantDef: Dictionary = data.Affix(_enchantId)
		# 附魔修正文本 .
		var _enchantMods := ModsText(_enchantDef.get("mods", {}) as Dictionary)
		_lines.append(("附魔「%s」" % str(_enchantDef.get("name", _enchantId))) \
			+ ("" if _enchantMods.is_empty() else "：" + _enchantMods))
		# 附魔触发说明 .
		var _triggerText := TriggerText(_enchantDef)
		if not _triggerText.is_empty():
			_lines.append("附魔触发：" + _triggerText)
	return _lines



# 把战斗道具效果转成提示行 .
func BattleEffectLines(def: Dictionary) -> Array:
	# 战斗效果行 .
	var _lines: Array = []
	# 恢复生命数值 .
	var _heal := BattleItemRules.HealOf(def)
	if _heal > 0:
		_lines.append("恢复生命 %d" % _heal)
	# 恢复法力数值 .
	var _mp := BattleItemRules.MpOf(def)
	if _mp > 0:
		_lines.append("恢复法力 %d" % _mp)
	# 固定伤害数值 .
	var _flat := BattleItemRules.DamageFlatOf(def)
	# 伤害倍率 .
	var _ratio := BattleItemRules.DamageRatioOf(def)
	if _flat > 0:
		_lines.append("伤害 %d" % _flat)
	if not is_equal_approx(_ratio, 1.0):
		_lines.append("伤害 ×%s" % NumberText(_ratio))
	# 附带状态键 .
	var _status := BattleItemRules.StatusOf(def)
	if not _status.is_empty():
		_lines.append("附加「%s」%d 回合" % [_status, BattleItemRules.StatusRoundsOf(def)])
	return _lines



# 在提示区末尾追加一行并滚到顶部 .
func FocusHintEnd(text: String) -> void:
	if text.is_empty():
		return
	hintLabel.text += "\n" + text
	hintScroll.scroll_vertical = 0



# 把属性修正表拼成一行文本 .
func ModsText(mods: Dictionary) -> String:
	return "，".join(ModsLines(mods))



# 把属性修正表拆成逐行文本 .
func ModsLines(mods: Dictionary) -> Array:
	# 修正文本行 .
	var _lines: Array = []
	# 遍历属性修正键 .
	for _key in mods.keys():
		# 属性键文本 .
		var _keyString := str(_key)
		# 属性修正数值 .
		var _value := float(mods[_key])
		if is_zero_approx(_value):
			continue
		if _keyString.ends_with("Pct"):
			_lines.append("%s +%d%%" % [
				StatLabel(_keyString.trim_suffix("Pct")), int(round(_value * 100.0))])
		# 百分比属性与暴伤按不同后缀格式化 .
		elif _keyString in PERCENT_STAT_KEYS:
			_lines.append("%s +%d%%" % [StatLabel(_keyString), int(round(_value * 100.0))])
		elif _keyString == "critDamage":
			_lines.append("%s +%s倍" % [StatLabel(_keyString), NumberText(_value)])
		else:
			_lines.append("%s +%s" % [StatLabel(_keyString), NumberText(_value)])
	return _lines



# 拼出附魔触发技能说明 .
func TriggerText(enchant: Dictionary) -> String:
	# 附魔技能列表 .
	var _skillIds: Variant = enchant.get("skills", [])
	if not (_skillIds is Array) or (_skillIds as Array).is_empty():
		return ""
	# 触发时机键 .
	var _when := str(enchant.get("trigger", "")).strip_edges()
	# 触发时机文案 .
	var _whenText: String = {"attack": "攻击触发", "hit": "受击触发"}.get(_when, _when)
	# 技能说明片段 .
	var _parts: Array = []
	# 遍历附魔技能 .
	for _rawSkill in (_skillIds as Array):
		if not (_rawSkill is Dictionary):
			continue
		# 当前技能配置 .
		var _skillRow: Dictionary = _rawSkill
		# 技能 id .
		var _skillId := str(_skillRow.get("skillId", ""))
		if _skillId.is_empty():
			continue
		# 触发概率百分比 .
		var _chancePct := int(round(clampf(float(_skillRow.get("chance", 0.3)), 0.0, 1.0) * 100.0))
		_parts.append("「%s」%d%%" % [str(data.Skill(_skillId).get("name", _skillId)), _chancePct])
	return _whenText + "：附加技能%s" % " / ".join(_parts)



# 取属性键的显示名 .
func StatLabel(key: String) -> String:
	# 在属性表中查显示名 .
	for _row in STAT_ROWS:
		if str(_row[0]) == key:
			return str(_row[1])
	return str(EXTRA_STAT_LABELS.get(key, key))



# 去掉浮点尾零的数值文本 .
func NumberText(value: float) -> String:
	# 保留两位小数 .
	var _text := "%.2f" % value
	_text = _text.trim_suffix("0").trim_suffix("0").trim_suffix(".")
	return _text



# 清空提示区 .
func ClearItemDetail() -> void:
	hintLabel.text = ""
	hintScroll.scroll_vertical = 0



# 背包格点击处理 , 分发暂存放置，选中，双击穿戴，学习图纸心法，使用物品与分离 .
func OnBagCellPressed(index: int) -> void:
	if Time.get_ticks_msec() < bagDragSuppressUntil:
		return
	if heldSlot >= 0:
		PlaceHeld(index)
		return
	# 当前格子的装备实例 .
	var _instance := BagInstance(index)
	if not _instance.is_empty():
		data.ClearNewItem(str(_instance.get("uid", "")))
		bagSelectedSlot = -1
		bagSelectedInstance = str(_instance.get("uid", ""))
		RefreshBagSelection()
		ShowInstanceDetail(_instance)
		if not str(meta.EquipmentOwner(str(_instance.get("uid", "")))).is_empty():
			return
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastEquipClickIndex == index and _now - lastEquipClickMs <= 400:
			lastEquipClickIndex = -1
			EquipInstance(_instance)
			return
		lastEquipClickIndex = index
		lastEquipClickMs = _now
		return
	# 当前格子的堆叠 .
	var _stack: Dictionary = BagStack(index)
	if not _stack.is_empty():
		data.ClearNewItem(str(_stack.get("uid", "")))
	bagSelectedSlot = int(_stack.get("slot", -1)) if not _stack.is_empty() else -1
	bagSelectedInstance = ""
	RefreshBagSelection()
	if _stack.is_empty():
		ClearItemDetail()
		return
	# 堆叠物品定义 .
	var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
	if _def.is_empty() and _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
		# 堆叠附带的装备数据 .
		var _gen: Dictionary = _stack.get("equip")
		ShowInstanceDetail(_gen)
		# 当前毫秒时间 .
		var _genNow := Time.get_ticks_msec()
		if lastEquipClickIndex == index and _genNow - lastEquipClickMs <= 400:
			lastEquipClickIndex = -1
			EquipStack(_stack, {})
			return
		lastEquipClickIndex = index
		lastEquipClickMs = _genNow
		FocusHintEnd("再点一次穿上：%s" % str(_gen.get("name", "")))
		return
	# 普通堆叠物品显示详情并进入双击学习或使用判断 .
	ShowItemDetail(_def, int(_stack.get("qty", 1)))
	if str(_def.get("category", "")) == "blueprint" and not Input.is_key_pressed(KEY_SHIFT):
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastBlueprintClickSlot == index and _now - lastBlueprintClickMs <= 400:
			lastBlueprintClickSlot = -1
			LearnBlueprint(_stack, _def)
			return
		lastBlueprintClickSlot = index
		lastBlueprintClickMs = _now
	if IsHeartManual(_def) and not Input.is_key_pressed(KEY_SHIFT):
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastHeartBookClickSlot == index and _now - lastHeartBookClickMs <= 400:
			lastHeartBookClickSlot = -1
			UseHeartManual(_stack, _def)
			return
		lastHeartBookClickSlot = index
		lastHeartBookClickMs = _now
		FocusHintEnd("再点一次学习：%s" % str(_def.get("name", "")))
		return
	# 装备类物品校验完整形态后再穿戴 .
	if str(_def.get("category", "")) == "equipment" and not Input.is_key_pressed(KEY_SHIFT):
		if not bool(_def.get("final", false)):
			FocusHintEnd("先合成到完整形态再穿")
			return
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastEquipClickIndex == index and _now - lastEquipClickMs <= 400:
			lastEquipClickIndex = -1
			EquipStack(_stack, _def)
			return
		# 记录点击时间并提示再点一次穿上 .
		lastEquipClickIndex = index
		lastEquipClickMs = _now
		FocusHintEnd("再点一次穿上：%s" % str(_def.get("name", "")))
		return
	if IsDailyConsumable(_def) and not Input.is_key_pressed(KEY_SHIFT):
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastBuffClickSlot == index and _now - lastBuffClickMs <= 400:
			lastBuffClickSlot = -1
			UseDailyConsumable(_stack, _def)
			return
		# 记录点击时间并提示再点一次对当前角色使用 .
		lastBuffClickSlot = index
		lastBuffClickMs = _now
		FocusHintEnd("再点一次对当前角色使用：%s" % str(_def.get("name", "")))
		return
	if IsUsableBuff(_def) and not Input.is_key_pressed(KEY_SHIFT):
		# 当前毫秒时间 .
		var _now := Time.get_ticks_msec()
		if lastBuffClickSlot == index and _now - lastBuffClickMs <= 400:
			lastBuffClickSlot = -1
			UseBuffItem(_stack, _def)
			return
		# 记录点击时间并提示再点一次使用 .
		lastBuffClickSlot = index
		lastBuffClickMs = _now
		FocusHintEnd("再点一次使用：%s" % str(_def.get("name", "")))
		return
	if not PlatformBridge.UsesTouchControls() and not Input.is_key_pressed(KEY_SHIFT):
		return
	# 堆叠总数 .
	var _total := int(_stack.get("qty", 1))
	if _total <= 1:
		FocusHintEnd("数量只有 1，无法分离")
		return
	# 打开分离数量弹窗并回调暂存放置 .
	UIMgr.Instance.OpenPopup(&"splitItem", {
		"uid": str(_stack.get("uid", "")),
		"maxQty": _total - 1,
		"bag": bag,
		"onDone": Callable(self, "OnSplitHold"),
	}, false)



# 是否是可对角色使用的回复消耗品 .
func IsDailyConsumable(def: Dictionary) -> bool:
	if str(def.get("category", "")) != "consumable":
		return false
	# 战斗使用配置 .
	var _use: Dictionary = def.get("battleUse", {})
	return int(_use.get("heal", 0)) > 0 or int(_use.get("mp", 0)) > 0



# 对当前角色使用回复消耗品 .
func UseDailyConsumable(stack: Dictionary, def: Dictionary) -> void:
	# 使用回复消耗品的结果 .
	var _result: Dictionary = meta.UseConsumableOnHero(heroId,
		str(stack.get("defId", "")), 1)
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "使用失败"))
		return
	hintLabel.text = str(_result.get("message", "已使用"))
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "dailyConsumable"})
	Refresh()



# 是否是可直接使用的增益或揭示物品 .
func IsUsableBuff(def: Dictionary) -> bool:
	# 物品的授予数据 .
	var _grant: Variant = def.get("grant", {})
	if not (_grant is Dictionary):
		return false
	# 授予类型键 .
	var _grantType := str((_grant as Dictionary).get("type", ""))
	return _grantType == "buff" or _grantType == "reveal"



# 使用增益或揭示物品 .
func UseBuffItem(stack: Dictionary, def: Dictionary) -> void:
	# 使用物品的结果 .
	var _result: Dictionary = await meta.UseFinalItem(str(stack.get("uid", "")))
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "使用失败"))
		Refresh()
		return
	# 使用结果详情 .
	var _used: Dictionary = _result.get("result", {})
	hintLabel.text = "已使用 %s" % str(_used.get("name", def.get("name", "")))
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "buffUse"})
	Refresh()



# 把装备实例穿到当前角色 .
func EquipInstance(instance: Dictionary) -> void:
	bagSelectedInstance = ""
	# 穿戴结果 .
	var _result: Dictionary = meta.EquipEquipment(heroId, str(instance.get("uid", "")))
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "穿戴失败"))
		Refresh()
		return
	hintLabel.text = "已穿上 %s" % str(instance.get("name", ""))



# 把背包里的装备堆叠生成实例并穿上 .
func EquipStack(stack: Dictionary, def: Dictionary) -> void:
	bagSelectedSlot = -1
	bagSelectedInstance = ""
	# 堆叠 uid .
	var _uid := str(stack.get("uid", ""))
	# 穿戴结果 .
	var _result: Dictionary = await meta.EquipFromStack(heroId, _uid)
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "穿戴失败"))
		Refresh()
		return
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "equip", "uid": _uid})
	hintLabel.text = "已穿上 %s" % str(_result.get("name", def.get("name", "")))



# 分离弹窗完成回调 .
func OnSplitDone(_result: Dictionary = {}) -> void:
	hintLabel.text = ""
	RefreshBag()



# 背包变化回调 , 刷新面板并聚焦新物品 .
func OnInventoryChanged(payload: Variant) -> void:
	Refresh()
	if payload is Dictionary and (payload as Dictionary).has("newUids"):
		FocusPendingNewItem()



# 档案变化回调 , 刷新面板 .
func OnProfileChanged(_payload: Variant = null) -> void:
	Refresh()



# 学会图纸并扣掉一张图纸物品 .
func LearnBlueprint(stack: Dictionary, def: Dictionary) -> void:
	if not DataMgr.IsLive():
		return
	# 图纸标签 .
	var _tag := str(def.get("tag", "")).strip_edges()
	if _tag.is_empty():
		_tag = str(stack.get("defId", ""))
	if data.IsRecipeLearned(_tag):
		hintLabel.text = "这张图纸已经学会了"
		return
	# 学会图纸后扣掉一张图纸物品 .
	if not data.LearnRecipe(_tag):
		hintLabel.text = "学习失败"
		return
	data.RemoveUid(str(stack.get("uid", "")), 1)
	# 学习成功提示 .
	var _text := "已学会图纸：%s" % str(def.get("name", _tag))
	hintLabel.text = _text
	if UIMgr.IsLive():
		UIMgr.Instance.Toast(_text)
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "blueprintLearn", "tag": _tag})
	Refresh()



# 是否是心法书物品 .
func IsHeartManual(def: Dictionary) -> bool:
	# 物品的授予数据 .
	var _grant: Variant = def.get("grant", {})
	if not (_grant is Dictionary):
		return false
	# 授予数据字典 .
	var _grantDict: Dictionary = _grant
	return str(_grantDict.get("type", "")) == "heartMethod" \
		and not str(_grantDict.get("heartId", "")).strip_edges().is_empty()


# 让当前角色学习心法并扣掉心法书 .
func UseHeartManual(stack: Dictionary, def: Dictionary) -> void:
	if meta == null:
		hintLabel.text = "养成模块没装载"
		return
	# 物品的授予数据 .
	var _grant: Dictionary = def.get("grant", {})
	# 心法 id .
	var _heartId := str(_grant.get("heartId", "")).strip_edges()
	# 学习心法的结果 .
	var _result: Dictionary = meta.LearnHeartMethod(heroId, _heartId)
	if not bool(_result.get("ok", false)):
		# 失败提示文案 .
		var _msg := str(_result.get("message", "学习失败"))
		hintLabel.text = _msg
		if UIMgr.IsLive():
			UIMgr.Instance.Toast(_msg)
		return
	data.RemoveUid(str(stack.get("uid", "")), 1)
	# 学习成功提示 .
	var _text := "已掌握心法：%s" % str(_result.get("name", _heartId))
	hintLabel.text = _text
	if UIMgr.IsLive():
		UIMgr.Instance.Toast(_text)
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "heartManual", "heartId": _heartId})
	Refresh()


# 分离成功后进入暂存放置状态 , 生成跟随预览 .
func OnSplitHold(result: Dictionary) -> void:
	hintLabel.text = ""
	if not bool(result.get("ok", false)):
		RefreshBag()
		return
	heldSlot = int(result.get("slot", -1))
	heldStack = result.get("stack", {}) as Dictionary
	# 清空分类筛选并刷新界面, 生成跟随鼠标的预览 .
	category = ""
	bagSelectedSlot = -1
	RefreshCategoryButtons()
	RefreshBag()
	SpawnHeldPreview()
	set_process(true)
	hintLabel.text = "点击格子放置，Esc 取消"



# 把暂存堆叠放到目标格 .
func PlaceHeld(index: int) -> void:
	# 目标槽位号 .
	var _targetSlot := bag * DataModelDefine.BAG_SIZE + index
	if _targetSlot != heldSlot:
		data.RearrangeBoardSlots(heldSlot, _targetSlot)
	ClearHeld()
	RefreshBag()



# 取消暂存放置 .
func CancelHeld() -> void:
	ClearHeld()
	RefreshBag()



# 清暂存状态与预览节点 .
func ClearHeld() -> void:
	heldSlot = -1
	heldStack = {}
	if heldPreview != null:
		heldPreview.queue_free()
		heldPreview = null
	set_process(false)
	hintLabel.text = ""



# 生成跟随鼠标的暂存物品预览 .
func SpawnHeldPreview() -> void:
	if heldPreview != null:
		heldPreview.queue_free()
	# 复制出的预览源 .
	var _src := bagCellTemplate.duplicate() as Button
	_src.visible = false
	bagGrid.add_child(_src)
	_src.size = Vector2(38, 38)
	# 暂存物品定义 .
	var _def: Dictionary = data.Item(str(heldStack.get("defId", "")))
	_src.icon = HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, _def)
	SetBagCategory(_src, _def, int(heldStack.get("qty", 1)))
	heldPreview = BagDragPreview(_src)
	bagGrid.remove_child(_src)
	_src.queue_free()
	add_child(heldPreview)
	heldPreview.position = get_global_mouse_position()



# 取当前页某格的堆叠 .
func BagStack(index: int) -> Dictionary:
	if index < 0 or index >= bagViewStacks.size():
		return {}
	# 缓存的堆叠数据 .
	var _stack: Variant = bagViewStacks[index]
	return _stack as Dictionary if _stack is Dictionary else {}



# 取当前页某格的装备实例 .
func BagInstance(index: int) -> Dictionary:
	if index < 0 or index >= bagViewInstances.size():
		return {}
	# 缓存的装备实例 .
	var _instance: Variant = bagViewInstances[index]
	return _instance as Dictionary if _instance is Dictionary else {}



# 生成从背包格拖出的拖拽数据 .
func BagDragData(_atPosition: Vector2, index: int) -> Variant:
	if heldSlot >= 0:
		return null
	# 当前格子按钮 .
	var _cell := bagCells[index] as Button
	# 当前格子的装备实例 .
	var _instance := BagInstance(index)
	if not _instance.is_empty():
		bagDragSuppressUntil = Time.get_ticks_msec() + 600
		if _cell != null and _cell.icon != null:
			set_drag_preview(BagDragPreview(_cell))
		return {
			# 组装装备实例的拖拽数据 .
			"kind": "instance",
			"uid": str(_instance.get("uid", "")),
			"defId": str(_instance.get("defId", "")),
			"fromSlot": -1,
		}
	# 当前格子的堆叠 .
	var _stack := BagStack(index)
	if _stack.is_empty():
		return null
	bagSelectedSlot = int(_stack.get("slot", -1))
	RefreshBagSelection()
	bagDragSuppressUntil = Time.get_ticks_msec() + 600
	if _cell != null and _cell.icon != null:
		set_drag_preview(BagDragPreview(_cell))
	# 组装堆叠物品的拖拽数据 .
	return {
		"kind": "stack",
		"uid": str(_stack.get("uid", "")),
		"defId": str(_stack.get("defId", "")),
		"fromSlot": int(_stack.get("slot", -1)),
	}



# 复制格子做一个不拦截鼠标的拖拽预览 .
func BagDragPreview(cell: Button) -> Control:
	# 预览容器 .
	var _ghost := Control.new()
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 复制出的格子按钮 .
	var _copy := cell.duplicate() as Button
	_copy.visible = true
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.focus_mode = Control.FOCUS_NONE
	_copy.set_pressed_no_signal(false)
	_copy.size = cell.size
	_copy.position = -cell.size * 0.5
	# 让子节点也不拦鼠标 .
	for _child in _copy.get_children():
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.add_child(_copy)
	return _ghost



# 判断拖拽数据能否落到该背包格 .
func BagCanDrop(_atPosition: Vector2, dragData: Variant, index: int) -> bool:
	if not (dragData is Dictionary):
		return false
	if str((dragData as Dictionary).get("kind", "")) == "cubeUnit":
		return true
	if bool((dragData as Dictionary).get("fromDoll", false)):
		return true
	# 目标格堆叠 .
	var _target := BagStack(index)
	if _target.is_empty():
		if not category.is_empty():
			return false
		return bag * DataModelDefine.BAG_SIZE + index != int((dragData as Dictionary).get("fromSlot", -1))
	return str(_target.get("uid", "")) != str((dragData as Dictionary).get("uid", ""))



# 处理落到背包格的拖拽 , 分发合成盒退回，人偶卸下与背包整理 .
func BagDrop(_atPosition: Vector2, dragData: Variant, index: int) -> void:
	if not (dragData is Dictionary):
		return
	if str((dragData as Dictionary).get("kind", "")) == "cubeUnit":
		
		# 来源合成界面 .
		var _target = (dragData as Dictionary).get("craftView", null)
		# 来源魔方格下标 .
		var _cubeIndex := int((dragData as Dictionary).get("cubeIndex", -1))
		if _target != null and is_instance_valid(_target) and _target.has_method("ReturnCubeUnitByIndex"):
			_target.call("ReturnCubeUnitByIndex", _cubeIndex)
		return
	if bool((dragData as Dictionary).get("fromDoll", false)):
		DropDollToBag(dragData, index)
		return
	# 目标格堆叠 .
	var _target := BagStack(index)
	# 来源槽位号 .
	var _fromSlot := int((dragData as Dictionary).get("fromSlot", -1))
	# 落点槽位号 .
	var _toSlot := -1
	if _target.is_empty():
		_toSlot = bag * DataModelDefine.BAG_SIZE + index
	else:
		_toSlot = int(_target.get("slot", -1))
	# 槽位有效且不同时交换位置 .
	if _fromSlot < 0 or _toSlot < 0 or _fromSlot == _toSlot:
		return
	data.RearrangeBoardSlots(_fromSlot, _toSlot)
	bagSelectedSlot = _toSlot
	bagDragSuppressUntil = Time.get_ticks_msec() + 600
	# 清掉格子按压与焦点 .
	for _cell in bagCells:
		(_cell as Button).release_focus()
		(_cell as Button).set_pressed_no_signal(false)
	RefreshBag()
	
	# 找回被移出的格子 .
	for _i in range(bagCells.size()):
		# 当前格子的堆叠 .
		var _stack := BagStack(_i)
		if not _stack.is_empty() and int(_stack.get("slot", -1)) == _fromSlot:
			# 普通态样式 .
			var _flat := (bagCells[_i] as Button).get_theme_stylebox("normal")
			if _flat != null:
				(bagCells[_i] as Button).add_theme_stylebox_override("pressed", _flat)
			break



# 把人偶上的装备卸回背包 .
func DropDollToBag(dragData: Dictionary, index: int) -> void:
	# 装备实例 uid .
	var _uid := str(dragData.get("uid", ""))
	# 来源装备槽键 .
	var _slot := str(dragData.get("dollSlot", ""))
	if _uid.is_empty() or _slot.is_empty():
		return
	meta.Unequip(heroId, _slot)
	bagSelectedSlot = -1
	bagSelectedInstance = _uid
	bagDragSuppressUntil = Time.get_ticks_msec() + 600
	# 卸下后刷新并切回装备分类 .
	Refresh()
	hintLabel.text = "已卸下到背包"
	if not category.is_empty() and category != "equipment":
		SelectCategory("equipment")



# 按后缀格式化属性数值 .
func StatText(value: Variant, suffix: String) -> String:
	# 属性数值 .
	var _number := float(value)
	if suffix == "%":
		return "%d%%" % int(round(_number * 100.0))
	if suffix == "倍":
		return "%.2f" % _number
	return str(int(round(_number)))
