extends UIView

# 学习列表, 按传授 tag 列可学配方, 付货币直接学会, 已学会置灰 .

# 制作规则 .
const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
# 角色头像 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 面板宽 .
const PANEL_WIDTH := 560.0
# 面板高 .
const PANEL_HEIGHT := 560.0
# 屏幕边距 .
const EDGE_GAP := 8.0

# 数据服务 .
var data = null
# 当前传授表 .
var teach: Dictionary = {}
# 面板底板 .
var board: Panel
# 标题 .
var title: Label
# 余额 .
var balance: Label
# 行列容器 .
var rows: VBoxContainer
# 提示行 .
var hint: Label


# 读参数建面板并首轮刷新 .
func OnOpen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	data = DataMgr.Instance
	BuildPanel()
	resized.connect(PlaceBoard)
	PlaceBoard()
	if not DataMgr.IsLive():
		hint.text = "数据模块没装载"
		return
	teach = data.NpcTeach(str(Args.get("teach", "")))
	if teach.is_empty():
		hint.text = "传授列表不存在：" + str(Args.get("teach", ""))
		return
	title.text = str(teach.get("name", "传授"))
	Refresh()


# 建面板结构 .
func BuildPanel() -> void:
	board = Panel.new()
	board.name = "Board"
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.078, 0.102, 0.149, 0.97)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.6)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0, 0, 0, 0.55)
	_style.shadow_size = 8
	board.add_theme_stylebox_override("panel", _style)
	add_child(board)

	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 12)
	board.add_child(_margin)

	var _column := VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_margin.add_child(_column)

	var _header := HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	_column.add_child(_header)
	title = Label.new()
	title.text = "传授"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_header.add_child(title)
	var _grow := Control.new()
	_grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_grow)
	balance = Label.new()
	balance.add_theme_font_size_override("font_size", 13)
	balance.add_theme_color_override("font_color", ConstDefine.COLOR_TEXT)
	_header.add_child(balance)
	var _closeButton := Button.new()
	_closeButton.text = "×"
	_closeButton.pressed.connect(func() -> void: Close())
	_header.add_child(_closeButton)

	_column.add_child(HSeparator.new())

	var _scroll := ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column.add_child(_scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	_scroll.add_child(rows)

	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", ConstDefine.COLOR_RED)
	_column.add_child(hint)


# 面板居中并按屏幕夹取 .
func PlaceBoard() -> void:
	if board == null:
		return
	var _w := minf(PANEL_WIDTH, maxf(320.0, size.x - EDGE_GAP * 2.0))
	var _h := minf(PANEL_HEIGHT, maxf(320.0, size.y - EDGE_GAP * 2.0))
	board.size = Vector2(_w, _h)
	board.position = Vector2(maxf(EDGE_GAP, (size.x - _w) * 0.5), maxf(EDGE_GAP, (size.y - _h) * 0.5))


# 重建可学列表 .
func Refresh() -> void:
	for _child in rows.get_children():
		rows.remove_child(_child)
		_child.queue_free()
	var _currency := str(teach.get("currency", "gold"))
	balance.text = "%s：%d" % [CurrencyName(_currency), int(data.GetCurrency(_currency))]
	var _offers: Array = teach.get("offers", [])
	if _offers.is_empty():
		AddMuted("这位师傅暂时不教东西。")
		return
	for _raw in _offers:
		if _raw is Dictionary:
			AddOfferRow(_raw)


# 加一行可学配方 .
func AddOfferRow(entry: Dictionary) -> void:
	var _recipe: Dictionary = CRAFT_RULES.FindRecipe(data, str(entry.get("recipe", "")))
	if _recipe.is_empty():
		return
	var _blueprint := str(_recipe.get("blueprint", "")).strip_edges()
	# 没有图纸的配方学不了, 传授列表不列 .
	if _blueprint.is_empty():
		return
	var _learned := bool(data.IsRecipeLearned(_blueprint))
	var _price := maxi(0, int(entry.get("price", 0)))
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	var _icon := TextureRect.new()
	_icon.custom_minimum_size = Vector2(28, 28)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture = RecipeIcon(_recipe)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_icon)
	var _nameLabel := Label.new()
	_nameLabel.text = str(_recipe.get("name", str(entry.get("recipe", ""))))
	_nameLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameLabel.add_theme_color_override("font_color",
		ConstDefine.COLOR_MUTED if _learned else ConstDefine.COLOR_TEXT)
	_row.add_child(_nameLabel)
	var _priceLabel := Label.new()
	_priceLabel.text = "已学会" if _learned else "%d %s" % [_price, CurrencyName(str(teach.get("currency", "gold")))]
	_priceLabel.add_theme_color_override("font_color",
		ConstDefine.COLOR_GREEN if _learned else ConstDefine.COLOR_GOLD)
	_row.add_child(_priceLabel)
	var _learn := Button.new()
	_learn.text = "已学会" if _learned else "学习"
	_learn.focus_mode = Control.FOCUS_NONE
	_learn.disabled = _learned
	_learn.pressed.connect(Learn.bind(entry, _recipe))
	_row.add_child(_learn)
	rows.add_child(_row)


# 付货币学会一张配方 .
func Learn(entry: Dictionary, recipe: Dictionary) -> void:
	var _blueprint := str(recipe.get("blueprint", "")).strip_edges()
	if _blueprint.is_empty():
		hint.text = "这条配方没有配图纸"
		return
	if data.IsRecipeLearned(_blueprint):
		hint.text = "已经学会了"
		Refresh()
		return
	var _price := maxi(0, int(entry.get("price", 0)))
	var _currency := str(teach.get("currency", "gold"))
	if not data.SpendCurrency(_currency, _price):
		hint.text = CurrencyName(_currency) + "不足"
		return
	if not data.LearnRecipe(_blueprint):
		hint.text = "学习失败"
		return
	hint.text = ""
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "npcTeach", "tag": _blueprint})
	Refresh()


# 取配方产物图标 .
func RecipeIcon(recipe: Dictionary) -> Texture2D:
	var _outputs := CRAFT_RULES.OutputEntries(recipe)
	if _outputs.is_empty():
		return null
	return HERO_PORTRAIT.ItemTexture(Kernel.Assets, data,
		data.Item(str(_outputs[0].get("id", ""))))


# 加一行弱化提示 .
func AddMuted(text: String) -> void:
	var _label := Label.new()
	_label.text = text
	_label.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	rows.add_child(_label)


# 货币显示名 .
func CurrencyName(currency: String) -> String:
	return str(DataModelDefine.CURRENCY_NAMES.get(currency, currency))
