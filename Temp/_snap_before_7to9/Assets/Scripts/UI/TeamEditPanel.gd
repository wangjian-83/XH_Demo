extends Control

# 队伍编辑面板: 左侧卡池, 当前队伍 A, 分离队伍 B, 按分类过滤的物品列表 .
# 角色拖拽只改两份队伍数组, 落盘走 MetaService, 刷新由角色变化消息回来 .

# 面板关闭信号 .
signal Closed

# 拖拽件 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")
# 角色头像 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 阶位取色 .
const ITEM_GRADE := preload("res://Assets/Scripts/UI/ItemGrade.gd")

# 页签节点名到物品分类, 空串为全部 .
const CATEGORY_TABS := {
	"CategoryAll": "",
	"CategoryCharacter": "character",
	"CategoryEquipment": "equipment",
	"CategorySkill": "skill",
	"CategoryHeart": "heart",
	"CategoryTalent": "talent",
	"CategoryArtifact": "artifact",
	"CategoryMaterial": "material",
	"CategoryConsumable": "consumable",
}

# 物品列表排序分类序 .
const CATEGORY_ORDER := [
	"character", "equipment", "skill", "heart",
	"talent", "artifact", "material", "consumable", "rune",
]

# 拖拽预览尺寸 .
const DRAG_PREVIEW_SIZE := Vector2(36, 36)

# 面板框 .
@onready var frame: Control = $Frame
# 拖拽边条 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]
# 关闭按钮 .
@onready var closeButton: Button = %CloseButton
# 卡池容器 .
@onready var poolVbox: VBoxContainer = %PoolVBox
# 当前队伍槽 .
@onready var teamA: HBoxContainer = %TeamA
# 分离队伍槽 .
@onready var teamB: HBoxContainer = %TeamB
# 分类页签行 .
@onready var categoryRow: HBoxContainer = %CategoryRow
# 物品滚动区 .
@onready var itemScroll: ScrollContainer = $Frame/ItemFrame/ItemScroll
# 物品格 .
@onready var itemGrid: GridContainer = %ItemGrid

# 拖拽件 .
var panelDrag = null
# 数据服务 .
var data = null
# 养成服务 .
var meta = null
# 卡池格 .
var poolCells: Array = []
# 队伍 A 格 .
var teamACells: Array = []
# 队伍 B 格 .
var teamBCells: Array = []
# 物品格 .
var itemCells: Array = []
# 卡池基础格数 .
var poolBaseCount := 0
# 物品基础格数 .
var itemBaseCount := 0
# 当前分类 .
var category := ""
# 已拥有角色 id .
var heroIds: Array = []
# 当前队伍 id .
var teamIds: Array = []
# 分离队伍 id .
var splitIds: Array = []


# 接按钮, 收集格子, 挂拖拽件并首轮刷新 .
func _ready() -> void:
	data = DataMgr.Instance
	meta = MetaMgr.Instance
	closeButton.pressed.connect(OnClose)
	poolCells = ButtonsIn(poolVbox)
	teamACells = ButtonsIn(teamA)
	teamBCells = ButtonsIn(teamB)
	itemCells = ButtonsIn(itemGrid)
	poolBaseCount = poolCells.size()
	itemBaseCount = itemCells.size()
	BindAllDragCells()
	for _child in categoryRow.get_children():
		var _tab := _child as Button
		if _tab != null:
			_tab.pressed.connect(OnCategoryPressed.bind(str(_tab.name)))
	var _kernel := get_node_or_null("/root/Kernel")
	if _kernel != null and _kernel.Events != null:
		_kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	visibility_changed.connect(OnVisibilityChanged)
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(frame, frame, self, dragStrips)
	Refresh()


# 关闭按钮 .
func OnClose() -> void:
	Closed.emit()


# 显示时刷新 .
func OnVisibilityChanged() -> void:
	if visible:
		Refresh()


# 角色变化时刷新 .
func OnProfileChanged(_payload: Variant) -> void:
	if is_visible_in_tree():
		Refresh()


# 重读队伍数据并全量刷新 .
func Refresh() -> void:
	if meta == null:
		meta = MetaMgr.Instance
	if data == null:
		data = DataMgr.Instance
	heroIds = StringArray(meta.OwnedHeroIds())
	teamIds = StringArray(meta.Team())
	splitIds = StringArray(meta.SplitTeam())
	RefreshPool()
	RefreshTeamRow(teamACells, teamIds)
	RefreshTeamRow(teamBCells, splitIds)
	RefreshCategoryButtons()
	RefreshItems()


# 刷新卡池格子 .
func RefreshPool() -> void:
	EnsurePoolCells(heroIds.size())
	for _i in range(poolCells.size()):
		var _cell := poolCells[_i] as Button
		if _cell == null:
			continue
		var _heroId := str(heroIds[_i]) if _i < heroIds.size() else ""
		if _heroId.is_empty():
			ClearCell(_cell)
			_cell.modulate = Color.WHITE
			_cell.visible = _i < poolBaseCount
			continue
		var _base: Dictionary = data.Hero(_heroId) if data != null else {}
		var _place := ""
		if teamIds.has(_heroId):
			_place = "当前队伍"
		elif splitIds.has(_heroId):
			_place = "分离队伍"
		SetHeroCell(_cell, HeroPortraitTexture(_base), _base)
		_cell.text = ""
		_cell.visible = true
		var _placeText := "" if _place.is_empty() else " · " + _place
		_cell.tooltip_text = "%s Lv.%d · 境界 %s%s" % [
			str(_base.get("name", _heroId)), meta.HeroLevel(_heroId),
			ITEM_GRADE.RarityText(_base), _placeText]
		_cell.modulate = Color.WHITE if _place.is_empty() else Color(1.0, 1.0, 1.0, 0.45)


# 按数量补足卡池格 .
func EnsurePoolCells(count: int) -> void:
	if poolCells.is_empty():
		return
	while poolCells.size() < count:
		var _cell := poolCells[0].duplicate() as Button
		ClearCell(_cell)
		_cell.visible = true
		_cell.name = "PoolCellExtra%d" % poolCells.size()
		poolVbox.add_child(_cell)
		poolCells.append(_cell)
		BindDragCell(_cell, "pool", poolCells.size() - 1)


# 刷新一列队伍格子 .
func RefreshTeamRow(cells: Array, ids: Array) -> void:
	for _i in range(cells.size()):
		var _cell := cells[_i] as Button
		if _cell == null:
			continue
		var _heroId := str(ids[_i]) if _i < ids.size() else ""
		if _heroId.is_empty():
			ClearCell(_cell)
			continue
		var _base: Dictionary = data.Hero(_heroId) if data != null else {}
		SetHeroCell(_cell, HeroPortraitTexture(_base), _base)
		_cell.text = ""
		_cell.tooltip_text = "%s Lv.%d · 境界 %s" % [
			str(_base.get("name", _heroId)), meta.HeroLevel(_heroId), ITEM_GRADE.RarityText(_base)]


# 切分类页签 .
func OnCategoryPressed(tabName: String) -> void:
	category = str(CATEGORY_TABS.get(tabName, ""))
	RefreshCategoryButtons()
	RefreshItems()
	itemScroll.scroll_vertical = 0


# 刷新分类页签按下态 .
func RefreshCategoryButtons() -> void:
	for _child in categoryRow.get_children():
		var _tab := _child as Button
		if _tab != null:
			_tab.set_pressed_no_signal(str(CATEGORY_TABS.get(str(_tab.name), "")) == category)


# 按分类重建物品列表 .
func RefreshItems() -> void:
	if data == null:
		return
	var _entries: Array = []
	for _raw in data.AllStacks():
		if not (_raw is Dictionary):
			continue
		var _stack := _raw as Dictionary
		var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
		if _def.is_empty():
			continue
		var _category := str(_def.get("category", ""))
		if not category.is_empty() and _category != category:
			continue
		_entries.append({"stack": _stack, "def": _def, "category": _category})
	_entries.sort_custom(Callable(self, "SortItemEntries"))
	EnsureItemCells(_entries.size())
	for _i in range(itemCells.size()):
		var _cell := itemCells[_i] as Button
		if _cell == null:
			continue
		if _i >= _entries.size():
			ClearCell(_cell)
			_cell.visible = _i < itemBaseCount
			continue
		var _entry: Dictionary = _entries[_i]
		var _stack: Dictionary = _entry["stack"]
		var _def: Dictionary = _entry["def"]
		var _category := str(_entry["category"])
		var _qty := int(_stack.get("qty", 1))
		_cell.visible = true
		_cell.icon = ItemTexture(_def, _category)
		_cell.text = ""
		_cell.tooltip_text = "%s · %s · %s ×%d" % [
			ITEM_GRADE.TierText(_def), str(_def.get("categoryName", _category)),
			str(_def.get("name", "")), _qty]
		SetItemCategory(_cell, _def)
		SetItemQty(_cell, _qty)
		ITEM_GRADE.ApplyBorder(_cell, ITEM_GRADE.TierColor(_def))


# 物品排序, 同类聚拢类内按格号 .
func SortItemEntries(a: Variant, b: Variant) -> bool:
	var _entryA: Dictionary = a
	var _entryB: Dictionary = b
	var _orderA := CATEGORY_ORDER.find(str(_entryA["category"]))
	var _orderB := CATEGORY_ORDER.find(str(_entryB["category"]))
	if _orderA != _orderB:
		return _orderA < _orderB
	var _stackA: Dictionary = _entryA["stack"]
	var _stackB: Dictionary = _entryB["stack"]
	return int(_stackA.get("slot", 999999)) < int(_stackB.get("slot", 999999))


# 按数量补足物品格 .
func EnsureItemCells(count: int) -> void:
	if itemCells.is_empty():
		return
	while itemCells.size() < count:
		var _cell := itemCells[0].duplicate() as Button
		ClearCell(_cell)
		_cell.visible = true
		_cell.name = "ItemCellExtra%d" % itemCells.size()
		itemGrid.add_child(_cell)
		itemCells.append(_cell)


# 给全部格子绑定拖拽 .
func BindAllDragCells() -> void:
	for _i in range(poolCells.size()):
		BindDragCell(poolCells[_i] as Button, "pool", _i)
	for _i in range(teamACells.size()):
		BindDragCell(teamACells[_i] as Button, "team", _i)
	for _i in range(teamBCells.size()):
		BindDragCell(teamBCells[_i] as Button, "split", _i)


# 给单个格子绑定拖拽回调 .
func BindDragCell(cell: Button, kind: String, index: int) -> void:
	cell.set_drag_forwarding(
		Callable(self, "DragDataAt").bind(kind, index),
		Callable(self, "CanDropAt").bind(kind, index),
		Callable(self, "DropAt").bind(kind, index))


# 生成拖拽数据与预览 .
func DragDataAt(_atPosition: Vector2, kind: String, index: int) -> Variant:
	var _heroId := HeroAt(kind, index)
	if _heroId.is_empty():
		return null
	var _cell := CellAt(kind, index)
	var _cellTexture := HeroCellTexture(_cell)
	if _cell != null and _cellTexture != null:
		# 预览根贴鼠标左上角, 图像挂负半格偏移让中心对准鼠标 .
		var _ghost := Control.new()
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var _image := TextureRect.new()
		_image.texture = _cellTexture
		var _portrait := _cell.get_node_or_null("Portrait") as TextureRect
		if _portrait != null:
			_image.material = _portrait.material
		_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.size = DRAG_PREVIEW_SIZE
		_image.position = -DRAG_PREVIEW_SIZE * 0.5
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_image.modulate = Color(1.0, 1.0, 1.0, 0.9)
		_ghost.add_child(_image)
		set_drag_preview(_ghost)
	return {"heroId": _heroId}


# 判断拖拽能否落在目标槽 .
func CanDropAt(_atPosition: Vector2, dragData: Variant, kind: String, _index: int) -> bool:
	if not (dragData is Dictionary):
		return false
	var _heroId := str((dragData as Dictionary).get("heroId", ""))
	if _heroId.is_empty():
		return false
	if kind == "pool":
		return true
	var _ids := IdsFor(kind)
	if _ids.has(_heroId):
		return true
	return _ids.size() < CapacityFor(kind)


# 把角色放进目标队伍 .
func DropAt(_atPosition: Vector2, dragData: Variant, kind: String, index: int) -> void:
	if not (dragData is Dictionary):
		return
	var _heroId := str((dragData as Dictionary).get("heroId", ""))
	if _heroId.is_empty():
		return
	var _team := teamIds.duplicate()
	var _split := splitIds.duplicate()
	_team.erase(_heroId)
	_split.erase(_heroId)
	match kind:
		"team":
			_team.insert(clampi(index, 0, _team.size()), _heroId)
		"split":
			_split.insert(clampi(index, 0, _split.size()), _heroId)
		_:
			pass
	meta.SetTeams(_team, _split)


# 取某类槽位对应的 id 列表 .
func IdsFor(kind: String) -> Array:
	match kind:
		"team":
			return teamIds
		"split":
			return splitIds
		_:
			return heroIds


# 取某类槽位容量 .
func CapacityFor(kind: String) -> int:
	match kind:
		"team":
			return teamACells.size()
		"split":
			return teamBCells.size()
		_:
			return 999


# 取槽位上的角色 id .
func HeroAt(kind: String, index: int) -> String:
	var _ids := IdsFor(kind)
	if index < 0 or index >= _ids.size():
		return ""
	return str(_ids[index])


# 取槽位上的按钮 .
func CellAt(kind: String, index: int) -> Button:
	var _cells: Array = poolCells
	match kind:
		"team":
			_cells = teamACells
		"split":
			_cells = teamBCells
	if index < 0 or index >= _cells.size():
		return null
	return _cells[index] as Button


# 收集容器里的按钮 .
func ButtonsIn(container: Node) -> Array:
	var _result: Array = []
	for _child in container.get_children():
		if _child is Button:
			_result.append(_child)
	return _result


# 转成字符串数组 .
func StringArray(values: Array) -> Array:
	var _result: Array = []
	for _value in values:
		_result.append(str(_value))
	return _result


# 取角色头像贴图 .
func HeroPortraitTexture(heroDef: Dictionary) -> Texture2D:
	var _portrait: Texture2D = HERO_PORTRAIT.Texture(Kernel.Assets, heroDef)
	if _portrait != null:
		return _portrait
	return Kernel.Assets.LoadIcon(str(heroDef.get("icon", "knight-banner")))


# 物品格用图, 角色卡走立绘, 其余用物品图标 .
func ItemTexture(def: Dictionary, _category: String) -> Texture2D:
	return HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, def)


# 填角色格头像与边框 .
func SetHeroCell(cell: Button, texture: Texture2D, heroDef: Dictionary) -> void:
	var _portrait := cell.get_node_or_null("Portrait") as TextureRect
	if _portrait != null:
		_portrait.texture = texture
		_portrait.visible = texture != null
		cell.icon = null
	else:
		cell.icon = texture
	ITEM_GRADE.ApplyBorder(cell, ITEM_GRADE.RarityColor(heroDef))


# 取角色格头像贴图 .
func HeroCellTexture(cell: Button) -> Texture2D:
	if cell == null:
		return null
	var _portrait := cell.get_node_or_null("Portrait") as TextureRect
	if _portrait != null:
		return _portrait.texture
	return cell.icon


# 填物品格分类角标 .
func SetItemCategory(cell: Button, def: Dictionary) -> void:
	var _category := str(def.get("category", ""))
	var _label := cell.get_node_or_null("Category") as Label
	if _label == null:
		return
	_label.text = str(DataModelDefine.CATEGORY_NAMES.get(_category, _category))
	_label.visible = not _label.text.is_empty()
	if _label.visible:
		_label.add_theme_color_override("font_color", ITEM_GRADE.TierTextColor(def))


# 填物品格数量角标 .
func SetItemQty(cell: Button, qty: int) -> void:
	var _label := cell.get_node_or_null("Qty") as Label
	if _label == null:
		return
	_label.text = str(qty)
	_label.visible = true


# 清空格子内容 .
func ClearCell(cell: Button) -> void:
	cell.icon = null
	cell.text = ""
	cell.tooltip_text = ""
	ITEM_GRADE.ResetBorder(cell)
	var _portrait := cell.get_node_or_null("Portrait") as TextureRect
	if _portrait != null:
		_portrait.texture = null
		_portrait.visible = false
	var _categoryLabel := cell.get_node_or_null("Category") as Label
	if _categoryLabel != null:
		_categoryLabel.visible = false
	var _qtyLabel := cell.get_node_or_null("Qty") as Label
	if _qtyLabel != null:
		_qtyLabel.visible = false
