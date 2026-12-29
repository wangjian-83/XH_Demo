# 制作持有者 , 读条与结算不依赖制作面板存活 .
extends Node

# 制作规则 .
const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
# 背包落点 .
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")
# 养成落点 .
const LANDING_META := preload("res://Assets/Scripts/Craft/LandingMeta.gd")
# 本场能力落点 .
const LANDING_CAPABILITY := preload("res://Assets/Scripts/Craft/LandingCapability.gd")
# 附魔落点 .
const LANDING_ENCHANT := preload("res://Assets/Scripts/Craft/LandingEnchant.gd")

# 数据服务 .
var dataService = null
# 当前配方 .
var currentRecipe: Dictionary = {}
# 当前本场能力 .
var currentCapabilities: Array = []
# 当前制作上下文 .
var currentContext: Dictionary = {}
# 读条总时长 .
var readDuration := 0.0
# 已读秒数 .
var readElapsed := 0.0
# 是否正在读条 .
var craftingActive := false
# 本次是否附魔 .
var enchantMode := false


# 装配数据服务与两条事件订阅 .
func Setup(data) -> void:
	dataService = data
	set_process(false)
	# 读条结束广播判定结果 , 结算由订阅方执行 .
	Kernel.Events.Subscribe(Topics.CRAFT_JUDGED, OnJudged, 0, false, self)
	# 拉档后把上次没做完的投入物退回背包 .
	Kernel.Events.Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)


# 是否正在读条 .
func IsActive() -> bool:
	return craftingActive


# 读条进度 0~1 .
func Progress() -> float:
	if not craftingActive or readDuration <= 0.0:
		return 0.0
	return clampf(readElapsed / readDuration, 0.0, 1.0)


# 当前配方名 .
func RecipeName() -> String:
	return str(currentRecipe.get("name", ""))


# 本次是否附魔 .
func IsEnchant() -> bool:
	return enchantMode


# 开始一次制作或附魔 , 校验不过原样返回错误 .
func Start(recipe: Dictionary, capabilities: Array = [], context: Dictionary = {}) -> Dictionary:
	if craftingActive:
		return {"ok": false, "error": "craftBusy", "message": "已经在制作中"}
	if recipe.is_empty():
		return {"ok": false, "error": "recipeMissing", "message": "没有选中配方"}
	# 本次投入物列表 .
	var _picks: Array = context.get("synthPicks", []) if context.get("synthPicks") is Array else []
	# 配方校验结果 .
	var _check := CRAFT_RULES.Check(dataService, recipe, capabilities, _picks)
	if not bool(_check.get("ok", false)):
		return _check
	# 校验通过后记录本次配方，能力和上下文 .
	currentRecipe = recipe.duplicate(true)
	currentCapabilities = capabilities.duplicate()
	currentContext = context.duplicate(true)
	enchantMode = CRAFT_RULES.IsEnchantRecipe(recipe)
	readDuration = maxf(0.1, float(recipe.get("durationSeconds", 1.0)))
	readElapsed = 0.0
	craftingActive = true
	set_process(true)
	# 合成盒投入物已从背包收走 , 清单写进存档保护未完成 .
	if not _picks.is_empty():
		PersistStash(_picks)
	return {"ok": true}


# 推进读条 , 到点结算 .
func _process(delta: float) -> void:
	if not craftingActive:
		set_process(false)
		return
	readElapsed += maxf(delta, 0.0)
	if readElapsed >= readDuration:
		Settle()


# 读条结束 , 判定并广播制作消息 .
func Settle() -> void:
	craftingActive = false
	set_process(false)
	# 本次配方副本 .
	var _recipe := currentRecipe
	# 本次已开启能力 .
	var _capabilities := currentCapabilities
	# 本次制作上下文 .
	var _context := currentContext
	# 本次投入物列表 .
	var _picks: Array = _context.get("synthPicks", []) if _context.get("synthPicks") is Array else []
	currentRecipe = {}
	currentCapabilities = []
	currentContext = {}
	enchantMode = false
	readElapsed = 0.0
	# 读条结束只做判定 , 扣料与给产物由消息处理方执行 .
	var _verdict: Dictionary = CRAFT_RULES.Judge(dataService, _recipe, _picks)
	Kernel.Events.Dispatch(Topics.CRAFT_JUDGED, {
		"recipe": _recipe,
		"capabilities": _capabilities,
		"context": _context,
		"verdict": _verdict,
	})


# 拉档后把未完成的投入物退回背包 .
func OnPlayerLoaded(_payload: Variant) -> void:
	RecoverUnfinished()
	ClearStash()


# 把进行中制作的投入物清单写进存档（放入白名单 flags/craftCube，确保能随云存档上传防丢） .
func PersistStash(picks: Array) -> void:
	# 存档仓库 .
	var _saves = Kernel.Saves
	if _saves == null:
		return
	var _flags: Dictionary = _saves.Data.get("flags", {}) if _saves.Data.get("flags", null) is Dictionary else {}
	_flags["craftCube"] = picks.duplicate(true)
	_saves.Data["flags"] = _flags
	_saves.Data.erase("craftCube")
	_saves.MarkDirty()


# 结算完成后清空未完成保护（同时清除兼容旧顶层键） .
func ClearStash() -> void:
	# 存档仓库 .
	var _saves = Kernel.Saves
	if _saves == null:
		return
	var _flags: Variant = _saves.Data.get("flags", null)
	if _flags is Dictionary and (_flags as Dictionary).has("craftCube"):
		(_flags as Dictionary).erase("craftCube")
	if _saves.Data.has("craftCube"):
		_saves.Data.erase("craftCube")


# 把未完成的投入物原样还回背包并广播库存变化（优先读 flags/craftCube，兼容旧顶层键） .
func RecoverUnfinished() -> int:
	# 存档仓库 .
	var _saves = Kernel.Saves
	if _saves == null:
		return 0
	var _merged: Array = []
	var _flags: Variant = _saves.Data.get("flags", null)
	if _flags is Dictionary:
		var _flagStash: Variant = (_flags as Dictionary).get("craftCube", [])
		if _flagStash is Array:
			_merged.append_array(_flagStash)
	# 兼容历史旧版顶层键 .
	var _legacyStash: Variant = _saves.Data.get("craftCube", [])
	if _legacyStash is Array:
		_merged.append_array(_legacyStash)
	if _merged.is_empty():
		return 0
	# 已退回件数 .
	var _restored := 0
	# 逐件退回投入物 .
	for _raw in _merged:
		if _raw is Dictionary and not (_raw as Dictionary).is_empty():
			RestoreStashUnit(_raw as Dictionary)
			_restored += 1
	ClearStash()
	_saves.MarkDirty()
	if _restored > 0:
		Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "craftUnfinishedRecover"})
	return _restored


# 把一件未完成投入物退回 .
func RestoreStashUnit(unit: Dictionary) -> void:
	if str(unit.get("kind", "")) == "instance":
		if MetaMgr.IsLive():
			MetaMgr.Instance.RestoreEquipmentInstance(unit.get("instance", {}))
		return
	if unit.get("equip") is Dictionary and not (unit.get("equip") as Dictionary).is_empty():
		dataService.AddInstanceItem(unit.get("equip"))
		return
	dataService.AddItem(str(unit.get("defId", "")), 1)


# 判定消息转结算：成功给产物 , 失败按配方规则回退 .
func OnJudged(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 判定结果数据。
	var _messageData: Dictionary = payload
	# 本次配方 .
	var _recipe: Dictionary = _messageData.get("recipe", {}) if _messageData.get("recipe") is Dictionary else {}
	if _recipe.is_empty():
		return
	# 本次已开启能力 .
	var _capabilities: Array = _messageData.get("capabilities", []) if _messageData.get("capabilities") is Array else []
	# 本次制作上下文 .
	var _context: Dictionary = _messageData.get("context", {}) if _messageData.get("context") is Dictionary else {}
	# 本次判定结果 .
	var _verdict: Dictionary = _messageData.get("verdict", {}) if _messageData.get("verdict") is Dictionary else {}
	# 是否附魔配方 .
	var _enchant := CRAFT_RULES.IsEnchantRecipe(_recipe)
	# 结算结果 .
	var _result: Dictionary
	if _enchant:
		_result = await LANDING_ENCHANT.new().Run(dataService, _recipe, _capabilities, _context, _verdict)
	else:
		_result = await ExecutorFor(_recipe).Run(dataService, _recipe, _capabilities, _context, _verdict)
	# 结果提示文案 .
	var _message := str(_result.get("message", ""))
	# 失败损失件数 .
	var _lost := int(_result.get("lost", 0))
	if not bool(_result.get("ok", false)) and _lost > 0 and str(_result.get("error", "")) == "craftFailed":
		_message = "合成失败，损失 %d 件，其余已退回" % _lost
	if bool(_result.get("ok", false)) and _message.is_empty() and _enchant:
		_message = "附魔完成：%s" % str(_result.get("name", ""))
	# 产成品新入包的 uid 记为"新物品" , 背包面板点过才解除 .
	var _newUids: Array = _result.get("newUids", []) if _result.get("newUids") is Array else []
	if bool(_result.get("ok", false)) and not _newUids.is_empty() and dataService != null:
		dataService.MarkNewItems(_newUids)
	# 清理未完成保护并广播制作结果 .
	ClearStash()
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "craft", "newUids": _newUids})
	# 通知背包刷新和制作完成事件 .
	Kernel.Events.Dispatch(Topics.CRAFT_FINISHED, {
		"ok": bool(_result.get("ok", false)),
		"message": _message,
		"error": str(_result.get("error", "")),
		"lost": _lost,
		"recipe": str(_recipe.get("name", "")),
	})


# 按落点取执行器 .
func ExecutorFor(recipe: Dictionary):
	# 根据配方落点选择执行器 .
	match str(recipe.get("landing", "bag")):
		"meta":
			return LANDING_META.new()
		"capability":
			return LANDING_CAPABILITY.new()
		"equipment":
			return LANDING_ENCHANT.new()
		_:
			return LANDING_BAG.new()
