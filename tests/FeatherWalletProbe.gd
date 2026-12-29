extends Node

## 账号级羽毛钱包远端权威探针（B 方案）：
## 1. featureFlags 启用 featherAuthority=remote，保持 economyAuthority=local；
## 2. SaveStore.UploadBody() 纯序列化剥离任意嵌套位置的 feather；
## 3. SaveStore.LoadRemote() 自动同步 /wallet 并支持 fail-closed；
## 4. 商城购买忽视客户端篡改价格/物品，满包预检拦截不扣服务端币；
## 5. 复活升档、天赋重置与广告日限/冷却错误透传。

var passCount := 0
var fail := 0


class StubWalletNet extends RefCounted:
	var authed := true
	var balance := 10
	var reviveCost := 1
	var adCount := 0
	var adLimit := 2
	var forceWalletFail := ""
	var forceAdError := ""
	var spendCalls: Array = []
	var adCalls: Array = []
	var getSaveResp: Dictionary = {"ok": true, "saveRev": 1, "data": {}}

	func IsAuthed() -> bool:
		return authed

	func AuthUid() -> int:
		return 1000000000001

	func GetSave() -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return getSaveResp.duplicate(true)

	func PutSave(rev: int, _data: Dictionary, _requestId: String = "") -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return {"ok": true, "saveRev": rev + 1}

	func GetWallet() -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not forceWalletFail.is_empty():
			return {"ok": false, "error": forceWalletFail, "code": 503}
		return {
			"ok": true,
			"currency": "feather",
			"balance": balance,
			"reviveCost": reviveCost,
			"lastReviveTs": 0,
			"adCount": adCount,
			"adDailyLimit": adLimit,
		}

	func ClaimFeatherAdReward(requestId: String) -> Dictionary:
		adCalls.append(requestId)
		await (Engine.get_main_loop() as SceneTree).process_frame
		if not forceAdError.is_empty():
			return {"ok": false, "error": forceAdError, "balance": balance, "retryAfterMs": 12000}
		if adCount >= adLimit:
			return {"ok": false, "error": "adDailyLimit", "balance": balance, "adDailyLimit": adLimit}
		adCount += 1
		balance += 1
		return {"ok": true, "currency": "feather", "granted": 1, "balance": balance, "adCount": adCount, "adDailyLimit": adLimit}

	func SpendFeather(action: String, requestId: String, goodsId: String = "") -> Dictionary:
		spendCalls.append({"action": action, "requestId": requestId, "goodsId": goodsId})
		await (Engine.get_main_loop() as SceneTree).process_frame
		if action == "shopBuy":
			if goodsId != "ShopGoods1":
				return {"ok": false, "error": "invalidGoods", "balance": balance}
			if balance < 3:
				return {"ok": false, "error": "insufficientFunds", "balance": balance, "required": 3}
			balance -= 3
			return {"ok": true, "action": "shopBuy", "goodsId": "ShopGoods1", "item": "玄铁甲粗胚", "qty": 1, "price": 3, "spent": 3, "balance": balance, "reviveCost": reviveCost}
		if action == "revive":
			if balance < reviveCost:
				return {"ok": false, "error": "insufficientFunds", "balance": balance, "required": reviveCost, "reviveCost": reviveCost}
			var _spent := reviveCost
			balance -= _spent
			reviveCost = mini(3, reviveCost + 1)
			return {"ok": true, "action": "revive", "spent": _spent, "balance": balance, "reviveCost": reviveCost, "lastReviveTs": 1700000000000}
		if action == "talentReset":
			if balance < 1:
				return {"ok": false, "error": "insufficientFunds", "balance": balance, "required": 1}
			balance -= 1
			return {"ok": true, "action": "talentReset", "spent": 1, "balance": balance, "reviveCost": reviveCost}
		return {"ok": false, "error": "invalidAction", "balance": balance}


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + label)
	if cond:
		passCount += 1
	else:
		fail += 1


func ContainsKeyDeep(value: Variant, targetKey: String) -> bool:
	if value is Dictionary:
		var _dict := value as Dictionary
		if _dict.has(targetKey):
			return true
		for _k in _dict.keys():
			if ContainsKeyDeep(_dict[_k], targetKey):
				return true
	elif value is Array:
		for _item in (value as Array):
			if ContainsKeyDeep(_item, targetKey):
				return true
	return false


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return

	var _flags: Dictionary = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	Check(str(_flags.get("featherAuthority", "")) == "remote", "featureFlag featherAuthority=remote")
	Check(str(_flags.get("economyAuthority", "")) == "local", "featureFlag economyAuthority=local")
	Check(Kernel.Saves.IsFeatherRemote(), "SaveStore.IsFeatherRemote true")
	Check(DataMgr.Instance.IsFeatherRemote(), "DataService.IsFeatherRemote true")

	var _stub := StubWalletNet.new()
	Kernel.Services.Unregister(ConstDefine.SERVICE_NET)
	Kernel.Services.Register(ConstDefine.SERVICE_NET, _stub)
	Kernel.Saves.Backend = RemoteBackend.new()
	Kernel.Saves.offline = false

	# 1. LoadRemote 同步服务端权威余额（忽视存档内 999999）
	_stub.balance = 10
	_stub.reviveCost = 2
	_stub.getSaveResp = {
		"ok": true,
		"saveRev": 3,
		"data": {
			"profile": {"name": "w", "currencies": {"gold": 50, "feather": 999999}},
			"meta": {
				"sharedCurrencies": {"gold": 50, "feather": 999999},
				"legacyCharacterData": {"profile": {"currencies": {"feather": 888888}}},
				"characters": [{"id": "c1", "characterState": {"profile": {"currencies": {"feather": 777777}}}}],
			},
			"board": [],
			"inventory": [],
			"cube": [],
			"flags": {},
			"statistics": {},
			"settings": {},
			"version": 5,
		},
	}
	var _loadRes: Dictionary = await Kernel.Saves.LoadRemote()
	Check(bool(_loadRes.get("ok", false)), "LoadRemote ok")
	Check(DataMgr.Instance.GetCurrency("feather") == 10, "LoadRemote syncs server feather=10 (got %d)" % DataMgr.Instance.GetCurrency("feather"))
	Check(int(Kernel.Saves.GetValue("meta/revive/cost", 0)) == 2, "LoadRemote syncs server reviveCost=2")

	# 2. UploadBody 纯序列化剥离全部嵌套位置的 feather，不改内存 Data
	var _beforeJson := JSON.stringify(Kernel.Saves.Data)
	var _body: Dictionary = Kernel.Saves.UploadBody()
	Check(JSON.stringify(Kernel.Saves.Data) == _beforeJson, "UploadBody is pure")
	Check(not ContainsKeyDeep(_body, "feather"), "UploadBody strips feather at any depth")
	Check(int(_body["profile"]["currencies"].get("gold", 0)) >= 50, "UploadBody keeps gold")

	# 3. 商城购买（忽视客户端篡改 price=0/itemId=fake，以服务端回包为准）
	var _beforeQty: int = int(DataMgr.Instance.CountItem("玄铁甲粗胚"))
	var _buyRes: Dictionary = await DataMgr.Instance.PurchaseFeatherGoodsAsync({
		"goodsId": "ShopGoods1", "itemId": "fakeItem", "qty": 99, "price": 0, "currency": "feather",
	}, "fw_buy_1")
	Check(bool(_buyRes.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == 7, "PurchaseFeatherGoodsAsync deducts server price=3 (res=%s got=%d)" % [str(_buyRes), DataMgr.Instance.GetCurrency("feather")])
	Check(DataMgr.Instance.CountItem("玄铁甲粗胚") == _beforeQty + 1, "PurchaseFeatherGoodsAsync grants server item (before=%d after=%d)" % [_beforeQty, DataMgr.Instance.CountItem("玄铁甲粗胚")])

	# 4. 满包预检：不向服务端扣费
	var _callsBeforeFull := _stub.spendCalls.size()
	var _fullBoard: Array = []
	for _slot in range(DataModelDefine.BAG_TOTAL):
		_fullBoard.append({"uid": "fwB_%d" % _slot, "defId": "fwFill", "qty": DataModelDefine.MAX_STACK, "slot": _slot})
	var _fullOv: Array = []
	for _oi in range(DataModelDefine.OVERFLOW_MAX_STACKS):
		_fullOv.append({"uid": "fwO_%d" % _oi, "defId": "fwOvFill", "qty": DataModelDefine.MAX_STACK, "slot": -1})
	Kernel.Saves.Data["board"] = _fullBoard
	Kernel.Saves.Data["inventory"] = _fullOv
	var _fullBuy: Dictionary = await DataMgr.Instance.PurchaseFeatherGoodsAsync({
		"goodsId": "ShopGoods1", "itemId": "玄铁甲粗胚", "qty": 1, "price": 3, "currency": "feather",
	}, "fw_buy_full")
	Check(not bool(_fullBuy.get("ok", true)) and str(_fullBuy.get("error", "")) == "overflowFull", "overflowFull blocks before charge")
	Check(_stub.spendCalls.size() == _callsBeforeFull, "overflowFull does not call server")
	Kernel.Saves.Data["board"] = []
	Kernel.Saves.Data["inventory"] = []

	# 5. 复活与天赋重置
	Kernel.Saves.Dirty = false
	var _rvRes: Dictionary = await DataMgr.Instance.SpendFeatherAsync("revive", "fw_rv_1")
	Check(bool(_rvRes.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == 5, "revive spends server cost=2 (got=%d)" % DataMgr.Instance.GetCurrency("feather"))
	Check(int(Kernel.Saves.GetValue("meta/revive/cost", 0)) == 3, "revive updates cost=3")
	Check(not Kernel.Saves.Dirty, "server feather update does not dirty save")

	var _trRes: Dictionary = await DataMgr.Instance.SpendFeatherAsync("talentReset", "fw_tr_1")
	Check(bool(_trRes.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == 4, "talentReset spends 1 (got=%d)" % DataMgr.Instance.GetCurrency("feather"))

	# 6. 广告领奖与冷却/日限
	var _ad1: Dictionary = await DataMgr.Instance.ClaimFeatherAdRewardAsync("fw_ad_1")
	var _ad2: Dictionary = await DataMgr.Instance.ClaimFeatherAdRewardAsync("fw_ad_2")
	var _ad3: Dictionary = await DataMgr.Instance.ClaimFeatherAdRewardAsync("fw_ad_3")
	Check(bool(_ad1.get("ok", false)) and bool(_ad2.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == 6, "ad grants 2 feathers (got=%d)" % DataMgr.Instance.GetCurrency("feather"))
	Check(not bool(_ad3.get("ok", true)) and str(_ad3.get("error", "")) == "adDailyLimit", "adDailyLimit propagated")

	# 7. LoadRemote 在 /wallet 不可用时 fail-closed
	_stub.forceWalletFail = "serverDown"
	var _failLoad: Dictionary = await Kernel.Saves.LoadRemote()
	Check(not bool(_failLoad.get("ok", true)) and str(_failLoad.get("error", "")) == "serverDown", "LoadRemote fail-closed when wallet down")

	# 8. 未登录时远端模式拒绝本地修改发奖
	_stub.authed = false
	var _unauthedAd: Dictionary = await DataMgr.Instance.ClaimFeatherAdRewardAsync("fw_unauth")
	Check(not bool(_unauthedAd.get("ok", true)) and str(_unauthedAd.get("error", "")) == "notAuthed", "unauthed ad rejected")
	var _unauthedSpend: Dictionary = await DataMgr.Instance.SpendFeatherAsync("talentReset", "fw_unauth_spend")
	Check(not bool(_unauthedSpend.get("ok", true)) and str(_unauthedSpend.get("error", "")) == "notAuthed", "unauthed spend rejected")

	Finish()


func Finish() -> void:
	print("[FEATHER_WALLET] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
