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
	InstallRewardHandler()
	goods = GoodsConfig()
	WireGoods()
	RefreshFeatherLabel()
	EnsureAdStatus()
	SetAdStatus("广告卡：未点击")


# 安装广告发奖回调, 幂等由广告服务按请求保证 .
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
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	adBusy = false
	print("[SHOP] ad result=%s" % str(_result))
	if not bool(_result.get("ok", false)):
		SetAdStatus("广告失败：" + str(_result.get("error", "unknown")))
		ShowToast("广告加载失败", "warn")
		return
	if bool(_result.get("rewarded", false)):
		SetAdStatus("广告完成，已发奖")
	else:
		SetAdStatus("广告未看完，未发奖")


# 广告发奖回调 .
func OnAdReward(_requestId: String) -> void:
	var _reward := RewardConfig()
	var _amount := int(_reward.get("amount", 0))
	if _amount <= 0 or not DataMgr.IsLive():
		return
	DataMgr.Instance.AddCurrency(str(_reward.get("currency", FEATHER_FALLBACK)), _amount)
	RefreshFeatherLabel()


# 商品卡接线, 写名字价格并接购买 .
func WireGoods() -> void:
	for _raw in grid.get_children():
		var _card := _raw as Button
		if _card == null or not str(_card.name).begins_with(GOODS_PREFIX):
			continue
		var _cfg: Dictionary = goods.get(str(_card.name), {})
		var _itemId := str(_cfg.get("item", ""))
		var _nameLabel := _card.get_node_or_null("%Name") as Label
		var _priceLabel := _card.get_node_or_null("%Price") as Label
		if _itemId.is_empty():
			if _priceLabel != null:
				_priceLabel.text = "未配置"
		else:
			if DataMgr.IsLive():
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
	var _cfg: Dictionary = goods.get(str(card.name), {})
	var _itemId := str(_cfg.get("item", ""))
	if _itemId.is_empty() or DataMgr.Instance.Item(_itemId).is_empty():
		ShowToast("该商品未配置", "warn")
		return
	var _price := maxi(int(_cfg.get("price", 0)), 0)
	var _qty := maxi(int(_cfg.get("qty", 1)), 1)
	var _currency := str(RewardConfig().get("currency", FEATHER_FALLBACK))
	if not DataMgr.Instance.SpendCurrency(_currency, _price):
		ShowToast("羽毛不足", "warn")
		return
	DataMgr.Instance.AddItem(_itemId, _qty)
	RefreshFeatherLabel()
	ShowToast("已购买：" + str(DataMgr.Instance.Item(_itemId).get("name", _itemId)), "info")


# 读商品配置 .
func GoodsConfig() -> Dictionary:
	if not is_instance_valid(Kernel) or Kernel.Assets == null:
		return {}
	var _raw: Variant = Kernel.Assets.LoadJson(SHOP_CONFIG_PATH, {})
	return _raw if _raw is Dictionary else {}


# 建广告状态行 .
func EnsureAdStatus() -> void:
	if adStatus != null and is_instance_valid(adStatus):
		return
	adStatus = Label.new()
	adStatus.name = "AdStatus"
	adStatus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	adStatus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	adStatus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	adStatus.add_theme_font_size_override("font_size", 16)
	adStatus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adStatus.add_theme_color_override("font_color", Color(0.95, 0.78, 0.4))
	adStatus.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	adStatus.add_theme_constant_override("outline_size", 4)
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
	var _priceLabel := adCard.get_node_or_null("%Price") as Label
	if _priceLabel != null:
		_priceLabel.text = str(DataMgr.Instance.GetCurrency(FEATHER_FALLBACK))


# 读广告奖励配置, 缺键用默认 .
func RewardConfig() -> Dictionary:
	var _currency := FEATHER_FALLBACK
	var _amount := DEFAULT_REWARD_AMOUNT
	var _flags: Variant = {}
	if is_instance_valid(Kernel) and Kernel.Assets != null:
		_flags = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	if _flags is Dictionary:
		_currency = str((_flags as Dictionary).get("adRewardCurrency", _currency))
		_amount = int((_flags as Dictionary).get("adRewardAmount", _amount))
	return {"currency": _currency, "amount": _amount}
