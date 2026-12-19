extends UIView

# 商城, 卡片手摆, 接关闭, 广告发奖与商品购买 .
# 商品配置在 data/shopGoods.json, 名称价格以配置为准 .

# 羽毛缺省货币 .
const FEATHER_FALLBACK := "feather"
# 广告默认奖励数量 .
const DEFAULT_REWARD_AMOUNT := 1
# 商品配置路径 .
const SHOP_CONFIG_PATH := "data/shopGoods.json"
# 商品卡片名前缀 .
const GOODS_PREFIX := "ShopGoods"

# 关闭按钮 .
@onready var closeButton: Button = %CloseButton
# 广告卡 .
@onready var adCard: Button = $Center/Panel/Margin/VBox/Scroll/Grid/ShopAdCard
# 商品网格 .
@onready var grid: GridContainer = $Center/Panel/Margin/VBox/Scroll/Grid

# 广告是否处理中 .
var adBusy := false
# 商品配置 .
var goods: Dictionary = {}
# 广告状态行 .
var adStatus: Label = null


# 接关闭与广告卡, 接商品卡 .
func OnOpen() -> void:
	if not closeButton.pressed.is_connected(Close):
		closeButton.pressed.connect(Close)
	if not adCard.pressed.is_connected(OnAdPressed):
		adCard.pressed.connect(OnAdPressed)
	# 装广告发奖回调并读商品配置 .
	InstallRewardHandler()
	goods = GoodsConfig()
	WireGoods()
	RefreshFeatherLabel()
	EnsureAdStatus()
	SetAdStatus("广告卡：未点击")


# 设置广告发奖回调。同一个请求由广告服务保证只发一次奖。
func InstallRewardHandler() -> void:
	if is_instance_valid(Kernel) and Kernel.Ads != null and Kernel.Ads.has_method("SetRewardHandler"):
		Kernel.Ads.SetRewardHandler(OnAdReward)


# 点广告卡播放激励视频 .
func OnAdPressed() -> void:
	if adBusy:
		return
	if not is_instance_valid(Kernel) or Kernel.Ads == null:
		SetAdStatus("广告服务未就绪")
		return
	adBusy = true
	SetAdStatus("广告请求中…")
	# 等激励视频返回结果 .
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	adBusy = false
	print("[SHOP] ad result=%s" % str(_result))
	if not bool(_result.get("ok", false)):
		SetAdStatus("广告失败：" + str(_result.get("error", "unknown")))
		ShowToast("广告加载失败", "warn")
		return
	# 根据是否看完显示结果 .
	if bool(_result.get("rewarded", false)):
		SetAdStatus("广告完成，已发奖")
	else:
		SetAdStatus("广告未看完，未发奖")


# 广告发奖回调 .
func OnAdReward(_requestId: String) -> void:
	# 读广告奖励配置 .
	var _reward := RewardConfig()
	# 取奖励数量 .
	var _amount := int(_reward.get("amount", 0))
	if _amount <= 0 or not DataMgr.IsLive():
		return
	var previous := beginShopChange()
	if Args.has("beginChange") and previous.is_empty():
		return
	DataMgr.Instance.AddCurrency(str(_reward.get("currency", FEATHER_FALLBACK)), _amount)
	if not commitShopChange(previous):
		ShowToast("角色数据保存失败", "warn")
		return
	RefreshFeatherLabel()


# 商品卡接线, 写名字价格并接购买 .
func WireGoods() -> void:
	# 遍历网格下的节点 .
	for _raw in grid.get_children():
		# 只处理商品卡按钮 .
		var _card := _raw as Button
		if _card == null or not str(_card.name).begins_with(GOODS_PREFIX):
			continue
		# 读该商品卡的配置 .
		var _cfg: Dictionary = goods.get(str(_card.name), {})
		# 取卡片对应物品 id .
		var _itemId := str(_cfg.get("item", ""))
		# 取名称标签 .
		var _nameLabel := _card.get_node_or_null("%Name") as Label
		# 取价格标签 .
		var _priceLabel := _card.get_node_or_null("%Price") as Label
		if _itemId.is_empty():
			if _priceLabel != null:
				_priceLabel.text = "未配置"
		else:
			if DataMgr.IsLive():
				# 查物品定义取显示名 .
				var _def: Dictionary = DataMgr.Instance.Item(_itemId)
				if _nameLabel != null and not _def.is_empty():
					_nameLabel.text = str(_def.get("name", _itemId))
			if _priceLabel != null:
				_priceLabel.text = str(maxi(int(_cfg.get("price", 0)), 0))
		if not _card.pressed.is_connected(OnGoodsPressed):
			_card.pressed.connect(OnGoodsPressed.bind(_card))


# 点商品卡购买 .
func OnGoodsPressed(card: Button) -> void:
	if not DataMgr.IsLive():
		return
	# 读商品卡配置 .
	var _cfg: Dictionary = goods.get(str(card.name), {})
	# 取要购买的物品 id .
	var _itemId := str(_cfg.get("item", ""))
	if _itemId.is_empty() or DataMgr.Instance.Item(_itemId).is_empty():
		ShowToast("该商品未配置", "warn")
		return
	# 价格下限归零 .
	var _price := maxi(int(_cfg.get("price", 0)), 0)
	# 数量至少为 1 .
	var _qty := maxi(int(_cfg.get("qty", 1)), 1)
	# 扣费货币取广告奖励币种 .
	var _currency := str(RewardConfig().get("currency", FEATHER_FALLBACK))
	var previous := beginShopChange()
	if Args.has("beginChange") and previous.is_empty():
		ShowToast("角色数据不可用", "warn")
		return
	if not DataMgr.Instance.SpendCurrency(_currency, _price):
		ShowToast("羽毛不足", "warn")
		return
	var granted: Dictionary = DataMgr.Instance.AddItem(_itemId, _qty)
	if not bool(granted.get("ok", false)):
		DataMgr.Instance.AddCurrency(_currency, _price)
		ShowToast("物品发放失败", "warn")
		return
	if not commitShopChange(previous):
		ShowToast("角色数据保存失败", "warn")
		return
	RefreshFeatherLabel()
	ShowToast("已购买：" + str(DataMgr.Instance.Item(_itemId).get("name", _itemId)), "info")


func beginShopChange() -> Dictionary:
	var callback: Variant = Args.get("beginChange")
	if callback is Callable and (callback as Callable).is_valid():
		return (callback as Callable).call()
	return {}


func commitShopChange(previous: Dictionary) -> bool:
	if not Args.has("commitChange"):
		return true
	var callback: Variant = Args.get("commitChange")
	return callback is Callable and (callback as Callable).is_valid() and bool((callback as Callable).call(previous))


# 读商品配置 .
func GoodsConfig() -> Dictionary:
	if not is_instance_valid(Kernel) or Kernel.Assets == null:
		return {}
	# 读商城商品配置文件 .
	var _raw: Variant = Kernel.Assets.LoadJson(SHOP_CONFIG_PATH, {})
	return _raw if _raw is Dictionary else {}


# 建广告状态行 .
func EnsureAdStatus() -> void:
	if adStatus != null and is_instance_valid(adStatus):
		return
	# 建广告状态标签 .
	adStatus = Label.new()
	adStatus.name = "AdStatus"
	adStatus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	adStatus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	adStatus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 设置状态标签字体样式 .
	adStatus.add_theme_font_size_override("font_size", 16)
	adStatus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adStatus.add_theme_color_override("font_color", Color(0.95, 0.78, 0.4))
	adStatus.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	adStatus.add_theme_constant_override("outline_size", 4)
	# 锚定到屏幕底部居中 .
	adStatus.anchor_left = 0.5
	adStatus.anchor_right = 0.5
	adStatus.anchor_top = 1.0
	adStatus.anchor_bottom = 1.0
	adStatus.offset_left = -340
	adStatus.offset_right = 340
	adStatus.offset_top = -96
	adStatus.offset_bottom = -12
	add_child(adStatus)


# 改广告状态行 .
func SetAdStatus(text: String) -> void:
	if adStatus != null and is_instance_valid(adStatus):
		adStatus.text = text


# 发一条界面提示 .
func ShowToast(text: String, kind: String) -> void:
	if is_instance_valid(Kernel) and Kernel.Events != null:
		Kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})


# 刷新羽毛余额 .
func RefreshFeatherLabel() -> void:
	if not DataMgr.IsLive():
		return
	# 广告卡上的余额标签 .
	var _priceLabel := adCard.get_node_or_null("%Price") as Label
	if _priceLabel != null:
		_priceLabel.text = str(DataMgr.Instance.GetCurrency(FEATHER_FALLBACK))


# 读广告奖励配置, 缺键用默认 .
func RewardConfig() -> Dictionary:
	# 默认奖励货币为羽毛 .
	var _currency := FEATHER_FALLBACK
	# 默认奖励数量 .
	var _amount := DEFAULT_REWARD_AMOUNT
	# 读功能开关配置 .
	var _flags: Variant = {}
	if is_instance_valid(Kernel) and Kernel.Assets != null:
		_flags = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	if _flags is Dictionary:
		_currency = str((_flags as Dictionary).get("adRewardCurrency", _currency))
		_amount = int((_flags as Dictionary).get("adRewardAmount", _amount))
	return {"currency": _currency, "amount": _amount}
