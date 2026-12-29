extends Node

# 真实 Godot 客户端压力机器人：登录独立 mock 账号，走真实商城/NPC/学技能逻辑并上传存档 .

const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")

var args: Dictionary = {}
var botIndex := -1
var runId := ""
var result: Dictionary = {}


func _ready() -> void:
	for _raw in OS.get_cmdline_user_args():
		var _text := str(_raw)
		if _text.begins_with("--bot="):
			botIndex = int(_text.trim_prefix("--bot="))
		elif _text.begins_with("--run="):
			runId = _text.trim_prefix("--run=")
	await Run()


func Fail(phase: String, detail: String) -> void:
	result["ok"] = false
	result["phase"] = phase
	result["error"] = detail
	print("BOT_RESULT ", JSON.stringify(result))
	get_tree().quit(1)


func Run() -> void:
	result = {"bot": botIndex, "run": runId, "ok": false, "phase": "boot"}
	var _boot: bool = await Kernel.Boot()
	if not _boot:
		Fail("boot", "kernelBootFailed")
		return
	result["phase"] = "login"
	var _login: Dictionary = await Kernel.Net.Login("mock:%s-%d" % [runId, botIndex], "", "0.1.0", "douyin")
	if not bool(_login.get("ok", false)):
		Fail("login", str(_login.get("error", "failed")))
		return
	Kernel.Account.uid = int(_login.get("uid", 0))
	Kernel.Account.token = str(_login.get("token", ""))
	Kernel.Account.loginMode = "platform"
	result["uid"] = Kernel.Account.uid
	result["phase"] = "load"
	var _load: Dictionary = await Kernel.Saves.LoadRemote()
	if not bool(_load.get("ok", false)):
		Fail("load", str(_load.get("error", "failed")))
		return
	if not DataMgr.IsLive():
		Fail("data", "dataServiceNotLive")
		return
	var _feather0: int = DataMgr.Instance.GetCurrency("feather")
	result["feather0"] = _feather0
	if _feather0 != 100:
		Fail("seedCheck", "feather=%d" % _feather0)
		return

	# 1) 商城买同一个物品：玄铁甲粗胚，3 羽毛 .
	result["phase"] = "shopBuy"
	var _shopId := "bot_shop_%s_%d" % [runId, botIndex]
	var _shopRes: Dictionary = await DataMgr.Instance.PurchaseAsync({
		"goodsId": "ShopGoods1",
		"itemId": "玄铁甲粗胚",
		"qty": 1,
		"price": 3,
		"currency": "feather",
		"requireBagFit": false,
	}, _shopId)
	result["shopOk"] = bool(_shopRes.get("ok", false))
	result["shopError"] = str(_shopRes.get("error", ""))
	if not bool(_shopRes.get("ok", false)):
		Fail("shopBuy", str(_shopRes.get("error", "failed")))
		return
	result["featherAfterShop"] = DataMgr.Instance.GetCurrency("feather")
	if int(result["featherAfterShop"]) != 97:
		Fail("shopBalance", "feather=%d" % int(result["featherAfterShop"]))
		return
	if DataMgr.Instance.CountItem("玄铁甲粗胚") != 1:
		Fail("shopGrant", "itemCount=%d" % DataMgr.Instance.CountItem("玄铁甲粗胚"))
		return

	# 2) NPC 商店购买：行脚商人的货担里的四君子汤·图纸，1 金币，走 requireBagFit 事务 .
	result["phase"] = "npcShop"
	var _shop: Dictionary = DataMgr.Instance.NpcShop("行脚商人的货担")
	var _npcOffer: Dictionary = {}
	for _rawGoods in _shop.get("goods", []):
		if _rawGoods is Dictionary and str((_rawGoods as Dictionary).get("item", "")) == "四君子汤·图纸":
			_npcOffer = _rawGoods as Dictionary
			break
	if _npcOffer.is_empty():
		Fail("npcShopData", "offerMissing")
		return
	var _goldBefore: int = DataMgr.Instance.GetCurrency("gold")
	var _npcId := "bot_npc_%s_%d" % [runId, botIndex]
	var _npcRes: Dictionary = await DataMgr.Instance.PurchaseAsync({
		"goodsId": str(_npcOffer.get("item", "")),
		"itemId": str(_npcOffer.get("item", "")),
		"qty": maxi(1, int(_npcOffer.get("qty", 1))),
		"price": maxi(0, int(_npcOffer.get("price", 0))),
		"currency": "gold",
		"requireBagFit": true,
	}, _npcId)
	result["npcShopOk"] = bool(_npcRes.get("ok", false))
	result["npcShopError"] = str(_npcRes.get("error", ""))
	if not bool(_npcRes.get("ok", false)):
		Fail("npcShop", str(_npcRes.get("error", "failed")))
		return
	result["goldAfterNpc"] = DataMgr.Instance.GetCurrency("gold")
	if int(result["goldAfterNpc"]) != _goldBefore - 1:
		Fail("npcGold", "gold=%d" % int(result["goldAfterNpc"]))
		return
	if DataMgr.Instance.CountItem("四君子汤·图纸") != 1:
		Fail("npcGrant", "itemCount=%d" % DataMgr.Instance.CountItem("四君子汤·图纸"))
		return

	# 3) NPC 传授学配方：四君子汤，1 金币 .
	result["phase"] = "npcTeach"
	var _teach: Dictionary = DataMgr.Instance.NpcTeach("百草堂 · 传授")
	var _teachEntry: Dictionary = {}
	for _rawOffer in _teach.get("offers", []):
		if _rawOffer is Dictionary and str((_rawOffer as Dictionary).get("recipe", "")) == "四君子汤":
			_teachEntry = _rawOffer as Dictionary
			break
	if _teachEntry.is_empty():
		Fail("npcTeachData", "offerMissing")
		return
	var _recipe: Dictionary = CRAFT_RULES.FindRecipe(DataMgr.Instance, "四君子汤")
	var _blueprint := str(_recipe.get("blueprint", "")).strip_edges()
	if _blueprint.is_empty():
		Fail("npcTeachRecipe", "missingBlueprint")
		return
	var _teachPrice := maxi(0, int(_teachEntry.get("price", 0)))
	var _teachCurrency := str(_teach.get("currency", "gold"))
	var _spendRes: Dictionary = await DataMgr.Instance.SpendCurrencyAsync(_teachCurrency, _teachPrice, "bot_teach_%s_%d" % [runId, botIndex])
	if not bool(_spendRes.get("ok", false)):
		Fail("npcTeachSpend", str(_spendRes.get("error", "failed")))
		return
	if not DataMgr.Instance.LearnRecipe(_blueprint):
		await DataMgr.Instance.AddCurrencyAsync(_teachCurrency, _teachPrice, "bot_teach_refund_%s_%d" % [runId, botIndex])
		Fail("npcTeachLearn", "learnRecipeFailed")
		return
	if not DataMgr.Instance.IsRecipeLearned(_blueprint):
		Fail("npcTeachVerify", "notLearned")
		return
	result["recipeLearned"] = _blueprint

	# 4) 学技能：MetaMgr.LearnSkill("2") .
	result["phase"] = "learnSkill"
	if not MetaMgr.IsLive():
		Fail("meta", "metaNotLive")
		return
	var _skillRes: Dictionary = MetaMgr.Instance.LearnSkill("2")
	result["skillOk"] = bool(_skillRes.get("ok", false))
	result["skillError"] = str(_skillRes.get("error", ""))
	if not bool(_skillRes.get("ok", false)):
		Fail("learnSkill", str(_skillRes.get("error", "failed")))
		return
	result["skillName"] = str(_skillRes.get("name", ""))

	# 5) 上传存档（真实 walker 走 FlushAsync） .
	result["phase"] = "flush"
	var _flush: Dictionary = await Kernel.Saves.FlushAsync()
	result["flushOk"] = bool(_flush.get("ok", false))
	result["flushUploaded"] = bool(_flush.get("uploaded", false))
	result["saveRev"] = Kernel.Saves.SaveRev
	if not bool(_flush.get("ok", false)):
		Fail("flush", str(_flush.get("error", "failed")))
		return
	result["featherFinal"] = DataMgr.Instance.GetCurrency("feather")
	result["goldFinal"] = DataMgr.Instance.GetCurrency("gold")
	result["ok"] = true
	result["phase"] = "done"
	print("BOT_RESULT ", JSON.stringify(result))
	get_tree().quit(0)
