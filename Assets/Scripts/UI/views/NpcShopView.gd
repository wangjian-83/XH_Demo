extends UIView

# NPC 商店, 商品价格与扣费货币按每条商品自己的 currency, 缺省金币 .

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
# 当前商店表 .
var shop: Dictionary = {}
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
# 购买请求在途防重入闸门 .
var buyInFlight := false


# 读参数建面板并首轮刷新 .
func OnOpen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	data = DataMgr.Instance
	BuildPanel()
	# 窗口尺寸变化时重排面板 .
	resized.connect(PlaceBoard)
	PlaceBoard()
	if not DataMgr.IsLive():
		hint.text = "数据模块没装载"
		return
	# 按商店 id 读商店表 .
	shop = data.NpcShop(str(Args.get("shop", "")))
	if shop.is_empty():
		hint.text = "商店不存在：" + str(Args.get("shop", ""))
		return
	title.text = str(shop.get("name", "商店"))
	Refresh()


# 建面板结构 .
func BuildPanel() -> void:
	board = Panel.new()
	board.name = "Board"
	# 面板底板样式 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.078, 0.102, 0.149, 0.97)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.6)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0, 0, 0, 0.55)
	_style.shadow_size = 8
	board.add_theme_stylebox_override("panel", _style)
	add_child(board)

	# 面板内边距容器 .
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 四边统一留边距 .
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 12)
	board.add_child(_margin)

	# 主纵向容器 .
	var _column := VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_margin.add_child(_column)

	# 顶部标题行 .
	var _header := HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	_column.add_child(_header)
	title = Label.new()
	title.text = "商店"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_header.add_child(title)
	# 可伸展占位控件 .
	var _grow := Control.new()
	_grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_grow)
	balance = Label.new()
	balance.add_theme_font_size_override("font_size", 13)
	balance.add_theme_color_override("font_color", ConstDefine.COLOR_TEXT)
	_header.add_child(balance)
	# 右上角关闭按钮 .
	var _closeButton := Button.new()
	_closeButton.text = "×"
	_closeButton.pressed.connect(func() -> void: Close())
	_header.add_child(_closeButton)

	_column.add_child(HSeparator.new())

	# 可纵向滚动的列表区 .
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
	# 按屏幕宽度夹取面板宽 .
	var _w := minf(PANEL_WIDTH, maxf(320.0, size.x - EDGE_GAP * 2.0))
	# 按屏幕高度夹取面板高 .
	var _h := minf(PANEL_HEIGHT, maxf(320.0, size.y - EDGE_GAP * 2.0))
	board.size = Vector2(_w, _h)
	board.position = Vector2(maxf(EDGE_GAP, (size.x - _w) * 0.5), maxf(EDGE_GAP, (size.y - _h) * 0.5))


# 重建商品列表 .
func Refresh() -> void:
	# 清空旧的行 .
	for _child in rows.get_children():
		rows.remove_child(_child)
		_child.queue_free()
	balance.text = BalanceText()
	# 取商品列表 .
	var _goods: Array = shop.get("goods", [])
	if _goods.is_empty():
		AddMuted("这家店暂时没进货。")
		return
	# 逐条加商品行 .
	for _raw in _goods:
		if _raw is Dictionary:
			AddGoodsRow(_raw)


# 余额行, 按商品用到的货币各显示一份 .
func BalanceText() -> String:
	# 收集商品用到的货币 .
	var _currencies: Array = []
	# 读商品数组 .
	var _goods: Variant = shop.get("goods", [])
	if _goods is Array:
		# 遍历商品条目 .
		for _raw in (_goods as Array):
			if not (_raw is Dictionary):
				continue
			# 记录商品指定货币 , 缺省金币 .
			var _currency := str((_raw as Dictionary).get("currency", "gold"))
			if not _currencies.has(_currency):
				_currencies.append(_currency)
	if _currencies.is_empty():
		_currencies.append("gold")
	# 拼每种货币的余额文本 .
	var _parts: Array = []
	# 逐个货币取余额 .
	for _currency in _currencies:
		_parts.append("%s：%d" % [CurrencyName(str(_currency)), int(data.GetCurrency(str(_currency)))])
	return "  ".join(_parts)


# 加一行商品 .
func AddGoodsRow(entry: Dictionary) -> void:
	# 取商品物品 id .
	var _itemId := str(entry.get("item", ""))
	# 查物品定义 .
	var _def: Dictionary = data.Item(_itemId)
	if _def.is_empty():
		return
	# 数量至少为 1 .
	var _qty := maxi(1, int(entry.get("qty", 1)))
	# 价格下限归零 .
	var _price := maxi(0, int(entry.get("price", 0)))
	# 缺省货币为金币 .
	var _currency := str(entry.get("currency", "gold"))
	# 单行商品容器 .
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	# 物品图标 .
	var _icon := TextureRect.new()
	_icon.custom_minimum_size = Vector2(28, 28)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture = HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, _def)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_icon)
	# 物品名与数量 .
	var _nameLabel := Label.new()
	_nameLabel.text = "%s ×%d" % [str(_def.get("name", _itemId)), _qty]
	_nameLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_nameLabel)
	# 单价标签 .
	var _priceLabel := Label.new()
	_priceLabel.text = "%d %s" % [_price, CurrencyName(_currency)]
	_priceLabel.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_row.add_child(_priceLabel)
	# 购买按钮 .
	var _buy := Button.new()
	_buy.text = "购买"
	_buy.focus_mode = Control.FOCUS_NONE
	_buy.pressed.connect(Buy.bind(entry, _def, _buy))
	_row.add_child(_buy)
	rows.add_child(_row)


# 购买一件商品（走意图事务 PurchaseAsync，等待期间禁用按钮并防重入） .
func Buy(entry: Dictionary, _def: Dictionary, buyButton: Button = null) -> void:
	if buyInFlight:
		return
	# 取商品物品 id .
	var _itemId := str(entry.get("item", ""))
	# 数量至少为 1 .
	var _qty := maxi(1, int(entry.get("qty", 1)))
	# 价格下限归零 .
	var _price := maxi(0, int(entry.get("price", 0)))
	# 缺省货币为金币 .
	var _currency := str(entry.get("currency", "gold"))
	if data.Item(_itemId).is_empty():
		hint.text = "商品不存在"
		return
	# 背包放不下时拦截 .
	if not data.CanAcceptItem(_itemId, _qty):
		hint.text = "背包放不下，未购买"
		return
	buyInFlight = true
	if buyButton != null and is_instance_valid(buyButton):
		buyButton.disabled = true
	var _txId: String = data.NextRequestId("npcShop")
	var _res: Dictionary = await data.PurchaseAsync({
		"goodsId": str(entry.get("goodsId", _itemId)),
		"itemId": _itemId,
		"qty": _qty,
		"price": _price,
		"currency": _currency,
		"requireBagFit": true,
	}, _txId)
	if buyButton != null and is_instance_valid(buyButton):
		buyButton.disabled = false
	if not is_instance_valid(self):
		return
	buyInFlight = false
	if not bool(_res.get("ok", false)):
		var _err := str(_res.get("error", ""))
		if is_instance_valid(hint):
			if _err == "insufficientFunds":
				hint.text = CurrencyName(_currency) + "不足"
			elif _err == "bagFull":
				hint.text = "背包放不下，未购买"
			else:
				hint.text = "发货失败，已退款"
		return
	if is_instance_valid(hint):
		hint.text = ""
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "npcShop", "item": _itemId, "qty": _qty})
	Refresh()


# 加一行弱化提示 .
func AddMuted(text: String) -> void:
	# 弱化提示标签 .
	var _label := Label.new()
	_label.text = text
	_label.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	rows.add_child(_label)


# 货币显示名 .
func CurrencyName(currency: String) -> String:
	return str(DataModelDefine.CURRENCY_NAMES.get(currency, currency))
