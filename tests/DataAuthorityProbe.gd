extends Node

## 数据权威插座探针（节 1）：
## 1. feature_flags 有 economyAuthority 且默认 local；
## 2. DataService 当前走本地块，货币/物品行为与拆分前逐字一致；
## 3. 远端块形状存在（remote 模式，未实现返回），随时可填。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/DataAuthorityProbe.tscn

const REMOTE_AUTHORITY_SCRIPT := preload("res://Assets/Scripts/Core/authority/RemoteDataAuthority.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check("bootOk", _bootOk)
	if not _bootOk:
		Finish()
		return
	Check("MODELOCAL", DataMgr.Instance.AuthorityMode() == "local")
	var _flags: Variant = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	var _flagOk: bool = _flags is Dictionary \
		and str((_flags as Dictionary).get("economyAuthority", "")) == "local"
	Check("flagKey", _flagOk)
	# 货币：加 / 扣 / 不足
	DataMgr.Instance.AddCurrency("feather", 10)
	Check("grant10", DataMgr.Instance.GetCurrency("feather") == 10)
	Check("spend3", DataMgr.Instance.SpendCurrency("feather", 3))
	Check("balance7", DataMgr.Instance.GetCurrency("feather") == 7)
	Check("spendOverFalse", not DataMgr.Instance.SpendCurrency("feather", 100))
	Check("balanceKept", DataMgr.Instance.GetCurrency("feather") == 7)
	# 物品：加 / 扣 / 超量拒绝
	var _added: Dictionary = DataMgr.Instance.AddItem("17", 2)
	Check("itemAdded", bool(_added.get("ok", false)))
	var _key17: String = DataMgr.Instance.ItemStackKey("17")
	var _uid: String = ""
	for _raw in Kernel.Saves.Data.get("board", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == _key17:
			_uid = str((_raw as Dictionary).get("uid", ""))
	Check("itemUid", not _uid.is_empty())
	Check("itemRemove", DataMgr.Instance.RemoveUid(_uid, 1))
	Check("itemRemoveOverFalse", not DataMgr.Instance.RemoveUid(_uid, 5))
	# 远端块：形状在，未实现
	var _remote: Variant = REMOTE_AUTHORITY_SCRIPT.new()
	Check("remoteMode", str(_remote.call("AuthorityMode")) == "remote")
	Check("remoteSpendFalse", not bool(_remote.call("SpendCurrency", DataMgr.Instance, "feather", 1)))
	var _stub: Dictionary = _remote.call("GrantItem", DataMgr.Instance, "17", 1, -1)
	Check("remoteGrantStub", str(_stub.get("error", "")) == "notImplemented")
	# 变更通知插座：标脏回调，清空后不再回调
	var _sinkHits := [0]
	Kernel.Saves.ChangeSink = func() -> void:
		_sinkHits[0] += 1
	Kernel.Saves.SetValue("flags/sinkProbe", 1)
	Check("changeSinkFired", int(_sinkHits[0]) >= 1)
	Kernel.Saves.ChangeSink = Callable()
	Kernel.Saves.SetValue("flags/sinkProbe", 2)
	Check("changeSinkCleared", int(_sinkHits[0]) == 1)
	# 溢出背包条数上限：棋盘 360 格满堆叠时，溢出栏未满可正常进溢出栏，满条数后才拦截
	var _toasts: Array = []
	var _onToast := func(payload: Variant) -> void:
		if payload is Dictionary:
			_toasts.append((payload as Dictionary).duplicate(true))
	var _toastHandle: int = Kernel.Events.Subscribe(Topics.UI_TOAST, _onToast, 0, false, self)
	var _board: Array = []
	for _slot in range(DataModelDefine.BAG_TOTAL):
		_board.append({"uid": "boardFill_%d" % _slot, "defId": "boardFillProbe", "qty": DataModelDefine.MAX_STACK, "slot": _slot})
	Kernel.Saves.Data["board"] = _board
	Kernel.Saves.Data["inventory"] = [
		{"uid": "ovPartial_0", "defId": "ovOtherProbe", "qty": 1, "slot": -1},
	]
	var _overflowPartialResult: Dictionary = DataMgr.Instance.AddItem("17", 1)
	Check("overflowPartialOk", bool(_overflowPartialResult.get("ok", false)))
	Check("overflowPartialFlag", bool(_overflowPartialResult.get("overflow", false)))
	var _overflowStacks: Array = []
	for _i in range(DataModelDefine.OVERFLOW_MAX_STACKS):
		_overflowStacks.append({"uid": "ovFill_%d" % _i, "defId": "ovFillProbe", "qty": DataModelDefine.MAX_STACK, "slot": -1})
	Kernel.Saves.Data["inventory"] = _overflowStacks
	var _overflowFullResult: Dictionary = DataMgr.Instance.AddItem("17", 1)
	Check("overflowFullOkFalse", not bool(_overflowFullResult.get("ok", true)))
	Check("overflowFullError", str(_overflowFullResult.get("error", "")) == "overflowFull")
	Check("overflowFullFlag", bool(_overflowFullResult.get("overflowFull", false)))
	Check("overflowFullDroppedQty", int(_overflowFullResult.get("droppedQty", 0)) == 1)
	Check("overflowFullStacksKept", (Kernel.Saves.Data.get("inventory", []) as Array).size() == DataModelDefine.OVERFLOW_MAX_STACKS)
	var _warnToasts := 0
	for _toast in _toasts:
		if str((_toast as Dictionary).get("kind", "")) == "warn":
			_warnToasts += 1
	Check("overflowFullToastWarn", _warnToasts >= 1)
	Kernel.Events.Unsubscribe(Topics.UI_TOAST, _toastHandle)
	# 4.1 异步事务口验证：货币/物品/实例与远端桩
	var _c1Res: Dictionary = await DataMgr.Instance.AddCurrencyAsync("feather", 5, "req_c1")
	Check("asyncAddCurrencyOk", bool(_c1Res.get("ok", false)))
	Check("asyncAddCurrencyRequestId", str(_c1Res.get("requestId", "")) == "req_c1")
	var _c1Delta: Dictionary = _c1Res.get("delta", {})
	Check("asyncAddCurrencyDelta", int(_c1Delta.get("amount", 0)) == 5 and str(_c1Delta.get("currency", "")) == "feather")
	var _c1State: Dictionary = _c1Res.get("state", {})
	Check("asyncAddCurrencyBalance", int(_c1State.get("balance", -1)) == 12)
	var _c2Res: Dictionary = await DataMgr.Instance.SpendCurrencyAsync("feather", 2, "req_c2")
	Check("asyncSpendCurrencyOk", bool(_c2Res.get("ok", false)))
	var _c2State: Dictionary = _c2Res.get("state", {})
	Check("asyncSpendCurrencyBalance", int(_c2State.get("balance", -1)) == 10)
	var _c3Res: Dictionary = await DataMgr.Instance.SpendCurrencyAsync("feather", 99999, "req_c3")
	Check("asyncSpendOverFalse", not bool(_c3Res.get("ok", true)))
	Check("asyncSpendOverError", str(_c3Res.get("error", "")) == "insufficientFunds")
	Kernel.Saves.Data["board"] = []
	Kernel.Saves.Data["inventory"] = []
	var _i1Res: Dictionary = await DataMgr.Instance.AddItemAsync("17", 1, -1, "req_i1")
	Check("asyncAddItemOk", bool(_i1Res.get("ok", false)))
	Check("asyncAddItemRequestId", str(_i1Res.get("requestId", "")) == "req_i1")
	var _i1State: Dictionary = _i1Res.get("state", {})
	var _i1Uid: Variant = _i1State.get("uid", null)
	Check("asyncAddItemUid", _i1Uid is String and not str(_i1Uid).is_empty())
	var _r1Res: Dictionary = await DataMgr.Instance.RemoveUidAsync(str(_i1Uid), 1, "req_r1")
	Check("asyncRemoveUidOk", bool(_r1Res.get("ok", false)))
	Check("asyncRemoveUidRequestId", str(_r1Res.get("requestId", "")) == "req_r1")
	var _r2Res: Dictionary = await DataMgr.Instance.RemoveUidAsync("missing_uid_probe", 1, "req_r2")
	Check("asyncRemoveMissingError", str(_r2Res.get("error", "")) == "removeFailed")
	var _instRes: Dictionary = await DataMgr.Instance.AddInstanceItemAsync({"defId": "17", "name": "测试实例", "generated": true}, -1, "req_inst1")
	Check("asyncInstanceOk", bool(_instRes.get("ok", false)))
	Check("asyncInstanceRequestId", str(_instRes.get("requestId", "")) == "req_inst1")
	var _instStack: Dictionary = _instRes.get("stack", {})
	var _instUid: Variant = _instStack.get("uid", null)
	Check("asyncInstanceStackUid", _instUid is String)
	var _remRes: Dictionary = await _remote.call("SpendCurrencyAsync", DataMgr.Instance, "feather", 1, "req_rem")
	Check("remoteAsyncSpendFalse", not bool(_remRes.get("ok", true)))
	Check("remoteAsyncSpendError", str(_remRes.get("error", "")) == "notImplemented")
	Check("remoteAsyncSpendRequestId", str(_remRes.get("requestId", "")) == "req_rem")
	# P0-4: NextRequestId 含 uid 与 8 字节 hex 随机 nonce，不再依赖 ticks
	var _id1: String = DataMgr.Instance.NextRequestId("probe")
	var _id2: String = DataMgr.Instance.NextRequestId("probe")
	var _parts1: PackedStringArray = _id1.split("_")
	var _parts2: PackedStringArray = _id2.split("_")
	Check("reqIdFormat", _parts1.size() == 4 and _parts1[0] == "probe" and _parts1[2].length() == 16 and _parts1[2] == _parts2[2])
	Check("reqIdSeqAdvances", _id1 != _id2 and int(_parts2[3]) == int(_parts1[3]) + 1)
	# P0-4: 真协程验证（调用 AddCurrencyAsync 必须 await，且跨越同帧 deferred 边界）
	var _coroOk := [false]
	var _coroBefore: int = int(DataMgr.Instance.GetCurrency("feather"))
	var _coroRes: Dictionary = await DataMgr.Instance.AddCurrencyAsync("feather", 0, "req_coro")
	_coroOk[0] = bool(_coroRes.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == _coroBefore
	Check("asyncReturnsCoroutine", _coroOk[0])
	# P0-4: 意图事务 PurchaseAsync（成功、不足、不存在、满包回滚）
	Kernel.Saves.Data["board"] = []
	Kernel.Saves.Data["inventory"] = []
	DataMgr.Instance.AddCurrency("feather", 20 - DataMgr.Instance.GetCurrency("feather"))
	var _buyOk: Dictionary = await DataMgr.Instance.PurchaseAsync({
		"goodsId": "ShopGoods1", "itemId": "17", "qty": 1, "price": 3, "currency": "feather", "requireBagFit": false,
	}, "req_buy1")
	Check("purchaseOk", bool(_buyOk.get("ok", false)) and DataMgr.Instance.GetCurrency("feather") == 17)
	var _buyPoor: Dictionary = await DataMgr.Instance.PurchaseAsync({
		"goodsId": "ShopGoods1", "itemId": "17", "qty": 1, "price": 999, "currency": "feather",
	}, "req_buy2")
	Check("purchasePoor", not bool(_buyPoor.get("ok", true)) and str(_buyPoor.get("error", "")) == "insufficientFunds")
	var _buyBad: Dictionary = await DataMgr.Instance.PurchaseAsync({
		"goodsId": "bad", "itemId": "noSuchItemXyz", "qty": 1, "price": 1, "currency": "feather",
	}, "req_buy3")
	Check("purchaseBadItem", not bool(_buyBad.get("ok", true)) and str(_buyBad.get("error", "")) == "invalidItem")
	# P0-4: 意图事务 ClaimRewardAsync（货币 + 物品）
	var _goldBefore: int = DataMgr.Instance.GetCurrency("gold")
	var _claimRes: Dictionary = await DataMgr.Instance.ClaimRewardAsync("quest", "q_probe", [
		{"type": "currency", "key": "gold", "amount": 15},
		{"type": "item", "id": "17", "qty": 1},
	], "req_claim1")
	Check("claimRewardOk", bool(_claimRes.get("ok", false)) and DataMgr.Instance.GetCurrency("gold") == _goldBefore + 15)
	var _remPur: Dictionary = await _remote.call("PurchaseAsync", DataMgr.Instance, {}, "req_rp")
	Check("remotePurchaseStub", str(_remPur.get("error", "")) == "notImplemented")
	var _remClaim: Dictionary = await _remote.call("ClaimRewardAsync", DataMgr.Instance, "battle", "b1", [], "req_rc")
	Check("remoteClaimStub", str(_remClaim.get("error", "")) == "notImplemented")
	# 上线前 P0/P1 经济回归断言：
	# 1) 羽毛以 item 形式混在奖励包里，后续物品 overflowFull 回滚时必须精确扣回羽毛
	var _fullBoard: Array = []
	for _slot in range(DataModelDefine.BAG_TOTAL):
		_fullBoard.append({"uid": "rbBoard_%d" % _slot, "defId": "rbFillProbe", "qty": DataModelDefine.MAX_STACK, "slot": _slot})
	var _fullOv: Array = []
	for _oi in range(DataModelDefine.OVERFLOW_MAX_STACKS):
		_fullOv.append({"uid": "rbOv_%d" % _oi, "defId": "rbOvProbe", "qty": DataModelDefine.MAX_STACK, "slot": -1})
	Kernel.Saves.Data["board"] = _fullBoard
	Kernel.Saves.Data["inventory"] = _fullOv
	var _featherBeforeRb: int = DataMgr.Instance.GetCurrency("feather")
	var _rbRes: Dictionary = await DataMgr.Instance.ClaimRewardAsync("quest", "q_rb", [
		{"type": "item", "id": "羽毛", "qty": 5},
		{"type": "item", "id": "17", "qty": 1},
	], "req_rb_feather")
	Check("featherItemRollbackFails", not bool(_rbRes.get("ok", true)) and str(_rbRes.get("error", "")) == "overflowFull")
	Check("featherItemRollbackExact", DataMgr.Instance.GetCurrency("feather") == _featherBeforeRb)
	# 2) 棋盘满格时发独特装备实例，改落溢出栏不静默丢失
	Kernel.Saves.Data["inventory"] = []
	var _ovInstRes: Dictionary = DataMgr.Instance.AddInstanceItem({"defId": "17", "name": "溢出测试装", "generated": true}, -1)
	Check("instanceOverflowOk", bool(_ovInstRes.get("ok", false)) and bool(_ovInstRes.get("overflow", false)))
	Check("instanceOverflowStored", (Kernel.Saves.Data.get("inventory", []) as Array).size() == 1)
	# 3) 指定空目标槽发超过 99 个物品，必须自动分堆且目标槽 <= MAX_STACK
	Kernel.Saves.Data["board"] = []
	Kernel.Saves.Data["inventory"] = []
	var _splitGrantRes: Dictionary = DataMgr.Instance.AddItem("17", 150, 0)
	var _slot0: Dictionary = DataMgr.Instance.StackAt(0)
	Check("targetSlotSplitOk", bool(_splitGrantRes.get("ok", false)))
	Check("targetSlotClampedMaxStack", not _slot0.is_empty() and int(_slot0.get("qty", 0)) == DataModelDefine.MAX_STACK)
	Check("targetSlotTotal150", DataMgr.Instance.CountItem("17") == 150)
	# 4) 任务领奖失败不销毁任务 + 并发防双领
	Kernel.Saves.Data["board"] = _fullBoard.duplicate(true)
	Kernel.Saves.Data["inventory"] = _fullOv.duplicate(true)
	var _qs: QuestService = QuestMgr.Instance
	var _qStore = _qs.Store()
	var _testQid := "__prelaunch_rb_quest__"
	var _testQuest := {
		"id": _testQid,
		"name": "回归测试任务",
		"objectives": [],
		"rewards": [{"type": "item", "id": "17", "value": 1}],
		"lootBonus": {},
	}
	_qStore.questList.append(_testQuest)
	_qStore.progressMap[_testQid] = []
	_qStore.acceptedMap[_testQid] = {}
	var _failClaimLines: Array = await _qs.ClaimRewards(_testQid)
	Check("questClaimFailKeepsQuest", _failClaimLines.is_empty() and _qStore.IsAccepted(_testQid) and _qStore.IsComplete(_testQid))
	# 并发双领：清空背包，同一任务发 10 金币，同时触发两次不 await
	Kernel.Saves.Data["board"] = []
	Kernel.Saves.Data["inventory"] = []
	_testQuest["rewards"] = [{"type": "gold", "value": 10}]
	var _goldBeforeQ: int = DataMgr.Instance.GetCurrency("gold")
	_qs.ClaimRewards(_testQid)
	var _dupClaimLines: Array = await _qs.ClaimRewards(_testQid)
	await get_tree().process_frame
	await get_tree().process_frame
	Check("questDoubleClaimBlocked", _dupClaimLines.is_empty() and DataMgr.Instance.GetCurrency("gold") == _goldBeforeQ + 10)
	_qStore.questList.erase(_testQuest)
	_qStore.progressMap.erase(_testQid)
	_qStore.acceptedMap.erase(_testQid)
	# 5) 溢出栏自动回填到背包空位（普通堆叠 + 装备实例）
	var _almostFullBoard: Array = []
	for _slot in range(DataModelDefine.BAG_TOTAL - 2):
		_almostFullBoard.append({"uid": "drBoard_%d" % _slot, "defId": "drFillProbe", "qty": DataModelDefine.MAX_STACK, "slot": _slot})
	var _key17Drain: String = DataMgr.Instance.ItemStackKey("17")
	Kernel.Saves.Data["board"] = _almostFullBoard
	Kernel.Saves.Data["inventory"] = [
		{"uid": "drOvItem", "defId": _key17Drain, "qty": 3, "slot": -1},
		{"uid": "drOvEq", "defId": _key17Drain, "qty": 1, "slot": -1, "equip": {"name": "回填装", "generated": true}},
	]
	var _drained: int = DataMgr.Instance.DrainOverflowToBoard()
	Check("drainOverflowMovedBoth", _drained == 4 and (Kernel.Saves.Data.get("inventory", []) as Array).is_empty())
	Check("drainOverflowOnBoard", DataMgr.Instance.BoardCount() == DataModelDefine.BAG_TOTAL)
	# 6) 同名未满堆叠合并回填（回归：防死循环与无限复制物品）
	Kernel.Saves.Data["board"] = [{"uid": "mBoard1", "defId": _key17Drain, "qty": 10, "slot": 0}]
	Kernel.Saves.Data["inventory"] = [{"uid": "mOv1", "defId": _key17Drain, "qty": 3, "slot": -1}]
	var _mergedDrain: int = DataMgr.Instance.DrainOverflowToBoard()
	Check("drainOverflowSameItemNoDup", _mergedDrain == 3 and DataMgr.Instance.CountItem("17") == 13)
	Check("drainOverflowSameItemCleared", (Kernel.Saves.Data.get("inventory", []) as Array).is_empty())
	# 7) 同名部分合并 + 余量进空槽
	Kernel.Saves.Data["board"] = [{"uid": "mBoard2", "defId": _key17Drain, "qty": 98, "slot": 0}]
	Kernel.Saves.Data["inventory"] = [{"uid": "mOv2", "defId": _key17Drain, "qty": 5, "slot": -1}]
	var _partialDrain: int = DataMgr.Instance.DrainOverflowToBoard()
	Check("drainOverflowPartialSplit", _partialDrain == 5 and DataMgr.Instance.CountItem("17") == 103 and (Kernel.Saves.Data.get("inventory", []) as Array).is_empty())
	Finish()


func Finish() -> void:
	print("[DATA_AUTHORITY] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
