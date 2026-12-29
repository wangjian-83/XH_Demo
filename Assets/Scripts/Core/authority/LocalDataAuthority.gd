# 本地数据执行块 , 直接改本机存档 .
class_name LocalDataAuthority
extends "res://Assets/Scripts/Core/authority/DataAuthority.gd"


# 增加货币 .
func GrantCurrency(data: Variant, key: String, amount: int) -> void:
	data.call("ApplyCurrencyDelta", key, amount)


# 扣除货币 , 余额不足返回 false .
func SpendCurrency(data: Variant, key: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if int(data.call("GetCurrency", key)) < amount:
		return false
	data.call("ApplyCurrencyDelta", key, -amount)
	return true


# 发放可堆叠物品 .
func GrantItem(data: Variant, defId: String, qty: int, targetSlot: int) -> Dictionary:
	return data.call("ApplyGrantItem", defId, qty, targetSlot)


# 移除可堆叠物品 .
func RemoveItem(data: Variant, uid: String, qty: int) -> bool:
	return bool(data.call("ApplyRemoveItem", uid, qty))


# 发放独特物品 .
func GrantInstance(data: Variant, instance: Dictionary, targetSlot: int) -> Dictionary:
	return data.call("ApplyGrantInstance", instance, targetSlot)


# 异步增加货币（真协程：同帧末尾通过 DeferredYield 恢复） .
func GrantCurrencyAsync(data: Variant, key: String, amount: int, requestId: String = "") -> Dictionary:
	await YieldAsync()
	GrantCurrency(data, key, amount)
	var _balance: int = int(data.call("GetCurrency", key))
	return {"ok": true, "error": "", "requestId": requestId, "delta": {"currency": key, "amount": amount}, "state": {"balance": _balance}}


# 异步扣除货币（真协程） .
func SpendCurrencyAsync(data: Variant, key: String, amount: int, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _ok: bool = SpendCurrency(data, key, amount)
	var _balance: int = int(data.call("GetCurrency", key))
	if not _ok:
		return {"ok": false, "error": "insufficientFunds", "requestId": requestId, "delta": {}, "state": {"balance": _balance}}
	return {"ok": true, "error": "", "requestId": requestId, "delta": {"currency": key, "amount": -amount}, "state": {"balance": _balance}}


# 异步发放可堆叠物品（真协程） .
func GrantItemAsync(data: Variant, defId: String, qty: int, targetSlot: int = -1, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _raw: Dictionary = GrantItem(data, defId, qty, targetSlot)
	var _result: Dictionary = _raw.duplicate(true)
	var _ok: bool = bool(_raw.get("ok", false))
	var _uidStr: String = ""
	var _uids: Array[String] = []
	var _stackRaw: Variant = _raw.get("stack", null)
	if _stackRaw is Dictionary:
		var _stack: Dictionary = _stackRaw
		_uidStr = str(_stack.get("uid", ""))
		if not _uidStr.is_empty():
			_uids.append(_uidStr)
	var _stacksRaw: Variant = _raw.get("stacks", null)
	if _stacksRaw is Array:
		var _stacks: Array = _stacksRaw
		if _uidStr.is_empty() and not _stacks.is_empty():
			var _firstRaw: Variant = _stacks[0]
			if _firstRaw is Dictionary:
				var _firstStack: Dictionary = _firstRaw
				_uidStr = str(_firstStack.get("uid", ""))
		for _entry in _stacks:
			if _entry is Dictionary:
				var _entryStack: Dictionary = _entry
				var _entryUid: String = str(_entryStack.get("uid", ""))
				if not _entryUid.is_empty():
					_uids.append(_entryUid)
	_result["ok"] = _ok
	_result["error"] = str(_raw.get("error", ""))
	_result["requestId"] = requestId
	if _ok:
		_result["delta"] = {"defId": defId, "qty": qty}
	else:
		_result["delta"] = {}
	_result["state"] = {"uid": _uidStr, "uids": _uids, "overflow": bool(_raw.get("overflow", false))}
	return _result


# 异步移除可堆叠物品（真协程） .
func RemoveItemAsync(data: Variant, uid: String, qty: int = 1, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _uidStr: String = str(uid)
	var _ok: bool = RemoveItem(data, _uidStr, qty)
	if not _ok:
		return {"ok": false, "error": "removeFailed", "requestId": requestId, "delta": {}, "state": {"uid": _uidStr}}
	return {"ok": true, "error": "", "requestId": requestId, "delta": {"uid": _uidStr, "qty": -qty}, "state": {"uid": _uidStr}}


# 异步发放独特物品（真协程） .
func GrantInstanceAsync(data: Variant, instance: Dictionary, targetSlot: int = -1, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _raw: Dictionary = GrantInstance(data, instance, targetSlot)
	var _result: Dictionary = _raw.duplicate(true)
	var _ok: bool = bool(_raw.get("ok", false))
	var _stackRaw: Variant = _raw.get("stack", {})
	var _uidStr: String = ""
	if _stackRaw is Dictionary:
		var _stack: Dictionary = _stackRaw
		if _stack.has("uid"):
			_uidStr = str(_stack.get("uid", ""))
			var _resultStack: Dictionary = _result.get("stack", {})
			_resultStack["uid"] = _uidStr
			_result["stack"] = _resultStack
	var _defId: String = str(instance.get("defId", ""))
	_result["ok"] = _ok
	_result["error"] = str(_raw.get("error", ""))
	_result["requestId"] = requestId
	if _ok:
		_result["delta"] = {"defId": _defId, "qty": 1}
	else:
		_result["delta"] = {}
	_result["state"] = {"uid": _uidStr}
	return _result


# 意图事务：购买商品（权威内部完成校验 → 扣款 → 发货 → 失败回滚） .
func PurchaseAsync(data: Variant, offer: Dictionary, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _goodsId: String = str(offer.get("goodsId", ""))
	var _itemId: String = str(offer.get("itemId", offer.get("item", "")))
	var _qty: int = maxi(1, int(offer.get("qty", 1)))
	var _price: int = maxi(0, int(offer.get("price", 0)))
	var _currency: String = str(offer.get("currency", "gold"))
	var _requireBagFit: bool = bool(offer.get("requireBagFit", false))
	if _itemId.is_empty() or (data.call("Item", _itemId) as Dictionary).is_empty():
		return {"ok": false, "error": "invalidItem", "requestId": requestId, "delta": {}, "state": {}}
	if _requireBagFit and data.has_method("CanAcceptItem") and not bool(data.call("CanAcceptItem", _itemId, _qty)):
		return {"ok": false, "error": "bagFull", "requestId": requestId, "delta": {}, "state": {}}
	if not SpendCurrency(data, _currency, _price):
		var _curBalance: int = int(data.call("GetCurrency", _currency))
		return {"ok": false, "error": "insufficientFunds", "requestId": requestId, "delta": {}, "state": {"balance": _curBalance}}
	var _granted: Dictionary = GrantItem(data, _itemId, _qty, -1)
	var _ok: bool = bool(_granted.get("ok", false))
	var _overflow: bool = bool(_granted.get("overflow", false))
	if not _ok or (_requireBagFit and _overflow):
		if _ok and _overflow and data.has_method("TakeItem"):
			data.call("TakeItem", _itemId, _qty)
		GrantCurrency(data, _currency, _price)
		var _refundedBalance: int = int(data.call("GetCurrency", _currency))
		return {
			"ok": false,
			"error": "overflow" if (_ok and _overflow) else str(_granted.get("error", "grantFailed")),
			"requestId": requestId,
			"refunded": true,
			"delta": {},
			"state": {"balance": _refundedBalance},
		}
	var _balanceAfter: int = int(data.call("GetCurrency", _currency))
	return {
		"ok": true,
		"error": "",
		"requestId": requestId,
		"delta": {"goodsId": _goodsId, "currency": _currency, "amount": -_price, "itemId": _itemId, "qty": _qty},
		"state": {"balance": _balanceAfter, "overflow": _overflow},
		"granted": _granted.duplicate(true),
	}


# 意图事务：领取奖励（权威内部逐项发放，物品失败则回滚本次已发放内容） .
func ClaimRewardAsync(data: Variant, sourceType: String, sourceId: String, grants: Array, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _applied: Array = []
	var _rolledCurrencies: Array = []
	var _rolledItems: Array = []
	for _raw in grants:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _kind: String = str(_entry.get("type", "")).strip_edges().to_lower()
		if _kind == "currency":
			var _key: String = str(_entry.get("key", _entry.get("currency", "")))
			var _amount: int = int(_entry.get("amount", _entry.get("value", 0)))
			if _key.is_empty() or _amount == 0:
				continue
			GrantCurrency(data, _key, _amount)
			_rolledCurrencies.append({"key": _key, "amount": _amount})
			_applied.append({"type": "currency", "key": _key, "amount": _amount})
		elif _kind == "item":
			var _defId: String = str(_entry.get("id", _entry.get("itemId", "")))
			var _qty: int = int(_entry.get("qty", _entry.get("value", 0)))
			if _defId.is_empty() or _qty <= 0:
				continue
			var _res: Dictionary = GrantItem(data, _defId, _qty, -1)
			if not bool(_res.get("ok", false)):
				# 按实际发放增量精确回滚本次已发放的物品和货币 .
				for _ri in _rolledItems:
					var _addedList: Array = (_ri as Dictionary).get("added", [])
					if not _addedList.is_empty():
						for _ae in _addedList:
							if _ae is Dictionary:
								RemoveItem(data, str((_ae as Dictionary).get("uid", "")), int((_ae as Dictionary).get("qty", 0)))
					else:
						var _uids: Array = (_ri as Dictionary).get("uids", [])
						for _uid in _uids:
							RemoveItem(data, str(_uid), 1)
				for _rc in _rolledCurrencies:
					GrantCurrency(data, str((_rc as Dictionary)["key"]), -int((_rc as Dictionary)["amount"]))
				return {
					"ok": false,
					"error": str(_res.get("error", "grantFailed")),
					"requestId": requestId,
					"sourceType": sourceType,
					"sourceId": sourceId,
					"refunded": true,
					"delta": {},
					"state": {"applied": []},
				}
			var _currencyKey: String = str(_res.get("currency", ""))
			if not _currencyKey.is_empty():
				var _currencyQty: int = int(_res.get("qty", _qty))
				if _currencyQty != 0:
					_rolledCurrencies.append({"key": _currencyKey, "amount": _currencyQty})
				_applied.append({"type": "currency", "key": _currencyKey, "amount": _currencyQty})
				continue
			var _grantedUids: Array = []
			for _sr in (_res.get("stacks", []) as Array):
				if _sr is Dictionary and not str((_sr as Dictionary).get("uid", "")).is_empty():
					_grantedUids.append(str((_sr as Dictionary)["uid"]))
			var _addedCopies: Array = []
			for _aeRaw in (_res.get("added", []) as Array):
				if _aeRaw is Dictionary:
					_addedCopies.append((_aeRaw as Dictionary).duplicate())
			_rolledItems.append({"id": _defId, "qty": _qty, "uids": _grantedUids, "added": _addedCopies})
			_applied.append({"type": "item", "id": _defId, "qty": _qty})
	return {
		"ok": true,
		"error": "",
		"requestId": requestId,
		"sourceType": sourceType,
		"sourceId": sourceId,
		"delta": {"grants": _applied.duplicate(true)},
		"state": {"applied": _applied},
	}


# 意图事务：合成（校验材料与费用 → 扣材料/货币 → 发放产出，失败精确回滚） .
func CraftAsync(data: Variant, recipe: Dictionary, requestId: String = "") -> Dictionary:
	await YieldAsync()
	var _outputId: String = str(recipe.get("outputId", ""))
	var _outputQty: int = maxi(1, int(recipe.get("outputQty", 1)))
	var _costCurrency: String = str(recipe.get("costCurrency", ""))
	var _costAmount: int = maxi(0, int(recipe.get("costAmount", 0)))
	var _inputs: Array = recipe.get("inputs", []) as Array if recipe.get("inputs", null) is Array else []
	if _outputId.is_empty() or (data.call("Item", _outputId) as Dictionary).is_empty():
		return {"ok": false, "error": "invalidOutput", "requestId": requestId, "delta": {}, "state": {}}
	if not _costCurrency.is_empty() and _costAmount > 0 and int(data.call("GetCurrency", _costCurrency)) < _costAmount:
		return {"ok": false, "error": "insufficientFunds", "requestId": requestId, "delta": {}, "state": {}}
	for _raw in _inputs:
		if not (_raw is Dictionary):
			continue
		var _inId: String = str((_raw as Dictionary).get("id", ""))
		var _inQty: int = maxi(1, int((_raw as Dictionary).get("qty", 1)))
		if _inId.is_empty() or int(data.call("CountItem", _inId)) < _inQty:
			return {"ok": false, "error": "insufficientInputs", "requestId": requestId, "delta": {}, "state": {}}
	if not _costCurrency.is_empty() and _costAmount > 0:
		if not SpendCurrency(data, _costCurrency, _costAmount):
			return {"ok": false, "error": "insufficientFunds", "requestId": requestId, "delta": {}, "state": {}}
	var _taken: Array = []
	for _raw in _inputs:
		if not (_raw is Dictionary):
			continue
		var _inId: String = str((_raw as Dictionary).get("id", ""))
		var _inQty: int = maxi(1, int((_raw as Dictionary).get("qty", 1)))
		if _inId.is_empty():
			continue
		var _okTake: bool = true
		if data.has_method("TakeItem"):
			_okTake = bool(data.call("TakeItem", _inId, _inQty))
		if not _okTake:
			for _t in _taken:
				GrantItem(data, str((_t as Dictionary)["id"]), int((_t as Dictionary)["qty"]), -1)
			if not _costCurrency.is_empty() and _costAmount > 0:
				GrantCurrency(data, _costCurrency, _costAmount)
			return {"ok": false, "error": "insufficientInputs", "requestId": requestId, "refunded": true, "delta": {}, "state": {}}
		_taken.append({"id": _inId, "qty": _inQty})
	var _granted: Dictionary = GrantItem(data, _outputId, _outputQty, -1)
	if not bool(_granted.get("ok", false)):
		for _t in _taken:
			GrantItem(data, str((_t as Dictionary)["id"]), int((_t as Dictionary)["qty"]), -1)
		if not _costCurrency.is_empty() and _costAmount > 0:
			GrantCurrency(data, _costCurrency, _costAmount)
		return {
			"ok": false,
			"error": str(_granted.get("error", "grantFailed")),
			"requestId": requestId,
			"refunded": true,
			"delta": {},
			"state": {},
		}
	return {
		"ok": true,
		"error": "",
		"requestId": requestId,
		"delta": {"recipeId": str(recipe.get("recipeId", "")), "outputId": _outputId, "outputQty": _outputQty},
		"state": {},
		"granted": _granted.duplicate(true),
	}


# 意图事务：按冻结结算包发奖（先校验摘要与类型，再把 result.rewardPlan.grants 交给 ClaimRewardAsync） .
func SettleBattleAsync(data: Variant, packet: Dictionary, requestId: String = "") -> Dictionary:
	var _check: Dictionary = BattleAuthority.ValidateSettlementPacket(packet)
	if not bool(_check.get("ok", false)):
		await YieldAsync()
		return {
			"ok": false,
			"error": str(_check.get("error", "invalidSettlementPacket")),
			"requestId": requestId,
			"delta": {},
			"state": {},
		}
	var _resultDict: Dictionary = packet.get("result", {}) as Dictionary
	var _planRaw: Variant = _resultDict.get("rewardPlan", {})
	var _grants: Array = []
	if _planRaw is Dictionary:
		var _rawGrants: Variant = (_planRaw as Dictionary).get("grants", [])
		if _rawGrants is Array:
			_grants = _rawGrants
	var _battleId: String = str(_resultDict.get("battleId", ""))
	return await ClaimRewardAsync(data, "battle", _battleId, _grants, requestId)


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
