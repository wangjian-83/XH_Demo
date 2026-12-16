extends Control

# 队伍编辑面板: 左侧卡池, 当前队伍 A, 分离队伍 B, 按分类过滤的物品列表 .
# 角色拖拽只改两份队伍数组，存盘交给 MetaService，刷新靠角色变化消息。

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
	# 其余页签为天赋/神器/材料/消耗品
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
	# 收集四个容器里的按钮格并记基础数量
	poolCells = ButtonsIn(poolVbox)
	teamACells = ButtonsIn(teamA)
	teamBCells = ButtonsIn(teamB)
	itemCells = ButtonsIn(itemGrid)
	poolBaseCount = poolCells.size()
	itemBaseCount = itemCells.size()
	BindAllDragCells()
	# 给分类页签按钮接上切换回调
	for _child in categoryRow.get_children():
		# 取页签按钮并绑定页签名
		var _tab := _child as Button
		if _tab != null:
			_tab.pressed.connect(OnCategoryPressed.bind(str(_tab.name)))
	# 接角色数据变化消息, 收到就刷新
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
	# 依次刷新卡池, 两队槽位, 分类页签与物品列表
	RefreshPool()
	RefreshTeamRow(teamACells, teamIds)
	RefreshTeamRow(teamBCells, splitIds)
	RefreshCategoryButtons()
	RefreshItems()


# 刷新卡池格子 .
func RefreshPool() -> void:
	EnsurePoolCells(heroIds.size())
	# 逐个刷新卡池格
	for _i in range(poolCells.size()):
		# 当前格按钮
		var _cell := poolCells[_i] as Button
		if _cell == null:
			continue
		# 取该格角色 id, 越界为空
		var _heroId := str(heroIds[_i]) if _i < heroIds.size() else ""
		if _heroId.is_empty():
			ClearCell(_cell)
			_cell.modulate = Color.WHITE
			_cell.visible = _i < poolBaseCount
			continue
		# 查角色基础表, 判断该角色在哪一队
		var _base: Dictionary = data.Hero(_heroId) if data != null else {}
		# 所属队伍文字, 空表示未编队
		var _place := ""
		if teamIds.has(_heroId):
			_place = "当前队伍"
		elif splitIds.has(_heroId):
			_place = "分离队伍"
		SetHeroCell(_cell, HeroPortraitTexture(_base), _base)
		_cell.text = ""
		_cell.visible = true
		# 拼出悬浮提示里的所属队伍后缀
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
		# 复制首格补新卡池格并绑定拖拽
		var _cell := poolCells[0].duplicate() as Button
		ClearCell(_cell)
		_cell.visible = true
		_cell.name = "PoolCellExtra%d" % poolCells.size()
		poolVbox.add_child(_cell)
		poolCells.append(_cell)
		BindDragCell(_cell, "pool", poolCells.size() - 1)


# 刷新一列队伍格子 .
func RefreshTeamRow(cells: Array, ids: Array) -> void:
	# 逐个刷新队伍槽格
	for _i in range(cells.size()):
		# 当前格按钮
		var _cell := cells[_i] as Button
		if _cell == null:
			continue
		# 取该槽角色 id, 越界为空
		var _heroId := str(ids[_i]) if _i < ids.size() else ""
		if _heroId.is_empty():
			ClearCell(_cell)
			continue
		# 查角色基础表并填头像与提示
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
	# 按当前分类同步页签按下态
	for _child in categoryRow.get_children():
		# 取页签按钮并设按下态
		var _tab := _child as Button
		if _tab != null:
			_tab.set_pressed_no_signal(str(CATEGORY_TABS.get(str(_tab.name), "")) == category)


# 按分类重建物品列表 .
func RefreshItems() -> void:
	if data == null:
		return
	# 收集当前分类下的物品条目
	var _entries: Array = []
	# 遍历全部背包堆叠, 过滤无效或分类不符的
	for _raw in data.AllStacks():
		if not (_raw is Dictionary):
			continue
		# 取堆叠与物品定义
		var _stack := _raw as Dictionary
		# 查物品定义
		var _def: Dictionary = data.Item(str(_stack.get("defId", "")))
		if _def.is_empty():
			continue
		# 取分类并跳过与当前分类不符的
		var _category := str(_def.get("category", ""))
		if not category.is_empty() and _category != category:
			continue
		_entries.append({"stack": _stack, "def": _def, "category": _category})
	_entries.sort_custom(Callable(self, "SortItemEntries"))
	EnsureItemCells(_entries.size())
	# 逐个刷新物品格
	for _i in range(itemCells.size()):
		# 当前格按钮
		var _cell := itemCells[_i] as Button
		if _cell == null:
			continue
		if _i >= _entries.size():
			ClearCell(_cell)
			_cell.visible = _i < itemBaseCount
			continue
		# 取条目里的堆叠, 定义与分类
		var _entry: Dictionary = _entries[_i]
		# 堆叠数据
		var _stack: Dictionary = _entry["stack"]
		# 物品定义
		var _def: Dictionary = _entry["def"]
		# 物品分类
		var _category := str(_entry["category"])
		# 堆叠数量
		var _qty := int(_stack.get("qty", 1))
		_cell.visible = true
		_cell.icon = ItemTexture(_def, _category)
		_cell.text = ""
		_cell.tooltip_text = "%s · %s · %s ×%d" % [
			ITEM_GRADE.TierText(_def), str(_def.get("categoryName", _category)),
			str(_def.get("name", "")), _qty]
		# 填图标, 悬浮提示, 分类与数量角标并套阶位边框
		SetItemCategory(_cell, _def)
		SetItemQty(_cell, _qty)
		ITEM_GRADE.ApplyBorder(_cell, ITEM_GRADE.TierColor(_def))


# 物品排序, 同类聚拢类内按格号 .
func SortItemEntries(a: Variant, b: Variant) -> bool:
	# 转成字典再比较分类序
	var _entryA: Dictionary = a
	# 第二个条目
	var _entryB: Dictionary = b
	# 取两条目的分类排序号
	var _orderA := CATEGORY_ORDER.find(str(_entryA["category"]))
	# 第二条目的分类排序号
	var _orderB := CATEGORY_ORDER.find(str(_entryB["category"]))
	if _orderA != _orderB:
		return _orderA < _orderB
	# 同类按格号排序
	var _stackA: Dictionary = _entryA["stack"]
	# 第二个堆叠
	var _stackB: Dictionary = _entryB["stack"]
	return int(_stackA.get("slot", 999999)) < int(_stackB.get("slot", 999999))


# 按数量补足物品格 .
func EnsureItemCells(count: int) -> void:
	if itemCells.is_empty():
		return
	while itemCells.size() < count:
		# 复制首格补新物品格
		var _cell := itemCells[0].duplicate() as Button
		ClearCell(_cell)
		_cell.visible = true
		_cell.name = "ItemCellExtra%d" % itemCells.size()
		itemGrid.add_child(_cell)
		itemCells.append(_cell)


# 给全部格子绑定拖拽 .
func BindAllDragCells() -> void:
	# 卡池格绑 pool 拖拽
	for _i in range(poolCells.size()):
		BindDragCell(poolCells[_i] as Button, "pool", _i)
	# 队伍 A 格绑 team 拖拽
	for _i in range(teamACells.size()):
		BindDragCell(teamACells[_i] as Button, "team", _i)
	# 分离队伍格绑 split 拖拽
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
	# 取该槽角色 id, 没有就不给拖拽数据
	var _heroId := HeroAt(kind, index)
	if _heroId.is_empty():
		return null
	# 取格子与头像贴图, 有图就做半格偏移预览
	var _cell := CellAt(kind, index)
	# 取格子头像贴图
	var _cellTexture := HeroCellTexture(_cell)
	if _cell != null and _cellTexture != null:
		# 预览根贴鼠标左上角, 图像挂负半格偏移让中心对准鼠标 .
		var _ghost := Control.new()
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 预览图沿用头像材质并缩成小图
		var _image := TextureRect.new()
		_image.texture = _cellTexture
		# 取头像节点, 有材质就同步给预览
		var _portrait := _cell.get_node_or_null("Portrait") as TextureRect
		if _portrait != null:
			_image.material = _portrait.material
		# 预览图尺寸与居中显示, 不挡鼠标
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
	# 取被拖角色 id, 空则拒收
	var _heroId := str((dragData as Dictionary).get("heroId", ""))
	if _heroId.is_empty():
		return false
	if kind == "pool":
		return true
	# 队伍类槽位已含该角色或未满才收
	var _ids := IdsFor(kind)
	if _ids.has(_heroId):
		return true
	return _ids.size() < CapacityFor(kind)


# 把角色放进目标队伍 .
func DropAt(_atPosition: Vector2, dragData: Variant, kind: String, index: int) -> void:
	if not (dragData is Dictionary):
		return
	# 取被拖角色 id, 空则忽略
	var _heroId := str((dragData as Dictionary).get("heroId", ""))
	if _heroId.is_empty():
		return
	# 基于当前队伍生成两份副本
	var _team := teamIds.duplicate()
	# 分离队伍副本
	var _split := splitIds.duplicate()
	# 先从两队移除, 再按落点插入目标队
	_team.erase(_heroId)
	_split.erase(_heroId)
	match kind:
		"team":
			_team.insert(clampi(index, 0, _team.size()), _heroId)
		"split":
			_split.insert(clampi(index, 0, _split.size()), _heroId)
		_:
			pass
	# 写回两份队伍, 刷新走角色变化消息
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
	# 按槽位类型取 id 列表并判越界
	var _ids := IdsFor(kind)
	if index < 0 or index >= _ids.size():
		return ""
	return str(_ids[index])


# 取槽位上的按钮 .
func CellAt(kind: String, index: int) -> Button:
	# 按槽位类型选格子数组并判越界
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
	# 筛选出容器里全部按钮
	var _result: Array = []
	# 遍历子节点收集按钮
	for _child in container.get_children():
		if _child is Button:
			_result.append(_child)
	return _result


# 转成字符串数组 .
func StringArray(values: Array) -> Array:
	# 逐个转字符串
	var _result: Array = []
	# 转成字符串后收集
	for _value in values:
		_result.append(str(_value))
	return _result


# 取角色头像贴图 .
func HeroPortraitTexture(heroDef: Dictionary) -> Texture2D:
	# 优先用头像服务取立绘, 取不到回退图标
	var _portrait: Texture2D = HERO_PORTRAIT.Texture(Kernel.Assets, heroDef)
	if _portrait != null:
		return _portrait
	return Kernel.Assets.LoadIcon(str(heroDef.get("icon", "knight-banner")))


# 物品格用图, 角色卡走立绘, 其余用物品图标 .
func ItemTexture(def: Dictionary, _category: String) -> Texture2D:
	return HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, def)


# 填角色格头像与边框 .
func SetHeroCell(cell: Button, texture: Texture2D, heroDef: Dictionary) -> void:
	# 有头像节点就填图, 否则用按钮图标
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
	# 优先取头像节点贴图, 没有就取按钮图标
	var _portrait := cell.get_node_or_null("Portrait") as TextureRect
	if _portrait != null:
		return _portrait.texture
	return cell.icon


# 填物品格分类角标 .
func SetItemCategory(cell: Button, def: Dictionary) -> void:
	# 取分类名与分类角标
	var _category := str(def.get("category", ""))
	# 取分类角标, 不存在就跳过
	var _label := cell.get_node_or_null("Category") as Label
	if _label == null:
		return
	_label.text = str(DataModelDefine.CATEGORY_NAMES.get(_category, _category))
	_label.visible = not _label.text.is_empty()
	if _label.visible:
		_label.add_theme_color_override("font_color", ITEM_GRADE.TierTextColor(def))


# 填物品格数量角标 .
func SetItemQty(cell: Button, qty: int) -> void:
	# 取数量角标并填数量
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
	# 清头像图并隐藏
	var _portrait := cell.get_node_or_null("Portrait") as TextureRect
	if _portrait != null:
		_portrait.texture = null
		_portrait.visible = false
	# 隐藏分类角标
	var _categoryLabel := cell.get_node_or_null("Category") as Label
	if _categoryLabel != null:
		_categoryLabel.visible = false
	# 隐藏数量角标
	var _qtyLabel := cell.get_node_or_null("Qty") as Label
	if _qtyLabel != null:
		_qtyLabel.visible = false
