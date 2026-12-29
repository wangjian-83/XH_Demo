class_name QuestService
extends RefCounted

# 任务控制器 , 负责任务分发 , 任务拆解和逻辑调用 , 外部统一通过 QuestMgr 进入 .
# 拆好的视图模型喂给两块独立面板, 替换 tscn 即热更; 模型是 QuestStore .

const QUEST_STORE_SCRIPT := preload("res://Assets/Scripts/Quest/QuestStore.gd")
# 追踪面板场景 .
const TRACKER_SCENE := "res://Assets/Resources/UI/Quest/QuestTracker.tscn"
# 详情面板场景 .
const DETAIL_SCENE := "res://Assets/Resources/UI/Quest/QuestDetail.tscn"
# 数值奖励分隔 .
const NUMERIC_SEP := " · "

# 模型 .
var questStore: QUEST_STORE_SCRIPT = null
# 追踪面板 .
var tracker: Control = null
# 详情面板 .
var detail: Control = null
# 所属模块 .
var module: Node = null
# 详情当前显示的任务 id .
var detailQuestId := ""
# 奖励爆率掷骰 .
var rewardRng := RandomNumberGenerator.new()
# 领奖在途防重入锁（questId -> true）.
var claimInFlight: Dictionary = {}


# 装配 .
func Setup(host: Node) -> bool:
	module = host
	questStore = QUEST_STORE_SCRIPT.new()
	rewardRng.randomize()
	Kernel.Events.Subscribe(Topics.BATTLE_FINISHED, OnBattleFinished, 0, false, self)
	return true


# 模型句柄, 调试与回归测试用 .
func Store() -> QUEST_STORE_SCRIPT:
	return questStore


# 世界 HUD 就位时重读任务表 , 回填进度并挂载两块面板 .
func AttachHud(trackerAnchor: Control, detailAnchor: Control) -> void:
	# 先清理旧的追踪和详情面板 .
	DetachHud()
	if questStore == null:
		questStore = QUEST_STORE_SCRIPT.new()
	# 重读任务表 , 恢复角色进度并重新应用任务掉落加成 .
	questStore.LoadAll()
	RestoreProgress()
	ReapplyAllQuestBonus()
	# 有追踪面板挂点时创建追踪面板并绑定点击事件 .
	if trackerAnchor != null and is_instance_valid(trackerAnchor):
		tracker = (load(TRACKER_SCENE) as PackedScene).instantiate()
		trackerAnchor.add_child(tracker)
		tracker.SetQuests(questStore.Quests())
		tracker.QuestClicked.connect(OnQuestRowClicked)
	# 有详情面板挂点时创建详情面板 .
	if detailAnchor != null and is_instance_valid(detailAnchor):
		detail = (load(DETAIL_SCENE) as PackedScene).instantiate()
		detailAnchor.add_child(detail)


# 世界场景退出时断开信号并摘除面板引用 .
func DetachHud() -> void:
	if tracker != null and is_instance_valid(tracker):
		if tracker.QuestClicked.is_connected(OnQuestRowClicked):
			tracker.QuestClicked.disconnect(OnQuestRowClicked)
		tracker.queue_free()
	if detail != null and is_instance_valid(detail):
		detail.queue_free()
	tracker = null
	detail = null


# 按 L 键切换详情 , 已打开就关闭 , 未打开就用追踪列表第一条喂给详情 .
func ToggleDetail() -> bool:
	if detail == null or not is_instance_valid(detail):
		return false
	if detail.IsOpen():
		detail.Close()
		return true
	# 当前追踪面板里的任务 id 列表 .
	var _ids: Array = tracker.QuestIds() if tracker != null and is_instance_valid(tracker) else []
	if _ids.is_empty():
		return false
	detailQuestId = str(_ids[0])
	detail.Open(QuestView(detailQuestId))
	return true


# 按 Esc 时如果详情已打开就关闭并消费按键 .
func CloseDetailIfOpen() -> bool:
	if detail != null and is_instance_valid(detail) and detail.IsOpen():
		detail.Close()
		return true
	return false


# 详情是否开着 .
func IsDetailOpen() -> bool:
	return detail != null and is_instance_valid(detail) and detail.IsOpen()


# 头顶感叹号的数据源 , 任务存在且未接取未完成时视为可接 .
func QuestAvailable(questId: String) -> bool:
	if questStore == null or questId.is_empty():
		return false
	if questStore.Quest(questId).is_empty():
		return false
	return not questStore.IsComplete(questId) and not questStore.IsAccepted(questId)


# 接取任务 , 记录状态 , 应用材料爆率并写档刷新 .
func AcceptQuest(questId: String, lootBonus: float = 1.0) -> Dictionary:
	if questStore == null:
		return {"ok": false, "message": "任务模块未就绪"}
	if questStore.Quest(questId).is_empty():
		return {"ok": false, "message": "没有这条任务：" + questId}
	if not questStore.Accept(questId, lootBonus):
		return {"ok": false, "message": "任务已接取"}
	PersistCharacterProgress()
	RefreshViews()
	# 应用后的最高材料爆率 .
	var _bonus := ReapplyAllQuestBonus()
	# 接取成功提示文字 .
	var _message := "已接取：" + QuestName(questId)
	if _bonus > 1.0:
		_message += "（材料爆率 ×%s）" % FormatMultiplier(_bonus)
	return {"ok": true, "message": _message, "lootBonus": _bonus}


# 放弃任务 , 清空进度与材料爆率 .
func AbandonQuest(questId: String) -> Dictionary:
	if questStore == null or not questStore.Release(questId):
		return {"ok": false, "message": "任务未接取"}
	PersistCharacterProgress()
	RefreshViews()
	ReapplyAllQuestBonus()
	return {"ok": true, "message": "已放弃：" + QuestName(questId)}


# 重新应用材料爆率 , 只作用于已接任务的收集目标 , 同材料取最大倍率 .
func ReapplyAllQuestBonus() -> float:
	if questStore == null:
		return 1.0
	# 每个材料对应的最高爆率表 .
	var _bonus: Dictionary = {}
	# 当前最高爆率 .
	var _top := 1.0
	# 遍历全部已接任务 .
	for _questId in questStore.AcceptedIds():
		# 当前任务的爆率倍率 .
		var _multiplier := questStore.AcceptedBonus(str(_questId))
		if _multiplier <= 1.0:
			continue
		_top = maxf(_top, _multiplier)
		# 遍历当前任务的收集目标 .
		for _requirement in CollectRequirements(str(_questId)):
			# 目标物品键 .
			var _target := str((_requirement as Dictionary).get("id", "")).strip_edges()
			if not _target.is_empty():
				_bonus[_target] = maxf(_multiplier, float(_bonus.get(_target, 1.0)))
	if DataMgr.IsLive():
		DataMgr.Instance.SetLootBonus(_bonus)
	return _top


# 倍率文案 .
func FormatMultiplier(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


# 把任务拆解成面板可直接显示的视图模型 , 并在这里合并奖励格 .
func QuestView(questId: String) -> Dictionary:
	if questStore == null:
		return {}
	# 任务原始数据 .
	var _entry: Dictionary = questStore.Quest(questId)
	if _entry.is_empty():
		return {}
	# 目标文案行列表 .
	var _objectiveLines: Array = []
	# 逐条生成目标文案 .
	for _index in range(_entry["objectives"].size()):
		_objectiveLines.append(questStore.ObjectiveText(questId, _index))
	# 前置条件文案行列表 .
	var _conditionLines: Array = []
	# 逐条生成前置条件文案 .
	for _condition in _entry["conditions"]:
		_conditionLines.append(questStore.ConditionText(_condition))

	# 数值奖励合并表 .
	var _numericSums: Dictionary = {}
	# 数值奖励合并顺序 .
	var _numericOrder: Array = []
	# 物品奖励合并表 .
	var _itemGroups: Dictionary = {}
	# 物品奖励合并顺序 .
	var _itemOrder: Array = []
	# 逐条整理任务奖励 .
	for _reward in _entry["rewards"]:
		# 奖励类型 .
		var _type := str(_reward.get("type", ""))
		# 奖励数值 .
		var _value := int(_reward.get("value", 0))
		# 奖励爆率 .
		var _chance := RewardChance(_reward)
		# 奖励视图数据 .
		var _view: Dictionary = questStore.RewardView(_reward)
		if bool(_view.get("numeric", false)):
			# 数值奖励合并键 .
			var _numericKey := _type + ":" + str(_chance)
			if not _numericSums.has(_numericKey):
				_numericSums[_numericKey] = {"type": _type, "chance": _chance, "total": 0}
				_numericOrder.append(_numericKey)
			# 对应合并组 .
			var _numericGroup: Dictionary = _numericSums[_numericKey]
			_numericGroup["total"] = int(_numericGroup["total"]) + _value
		else:
			# 物品奖励合并键 .
			var _key := _type + ":" + str(_reward.get("id", "")) + ":" + str(_chance)
			if not _itemGroups.has(_key):
				_itemGroups[_key] = {"reward": _reward, "total": 0}
				_itemOrder.append(_key)
			_itemGroups[_key]["total"] = int(_itemGroups[_key]["total"]) + _value
	# 数值奖励文案列表 .
	var _numericTexts: Array = []
	# 按顺序生成数值奖励文案 .
	for _key in _numericOrder:
		# 当前数值奖励合并组 .
		var _numericGroup: Dictionary = _numericSums[_key]
		# 当前数值奖励文案 .
		var _numericText := questStore.RewardText({"type": _numericGroup["type"], "value": _numericGroup["total"]})
		_numericTexts.append(_numericText + ChanceSuffix(float(_numericGroup["chance"])))
	# 物品奖励格列表 .
	var _cells: Array = []
	# 按顺序生成物品奖励格 .
	for _key in _itemOrder:
		# 当前物品奖励合并组 .
		var _group: Dictionary = _itemGroups[_key]
		# 合并后的奖励条目 .
		var _merged: Dictionary = (_group["reward"] as Dictionary).duplicate()
		_merged["value"] = _group["total"]
		# 合并奖励的视图数据 .
		var _rewardView: Dictionary = questStore.RewardView(_merged)
		# 把合并后的奖励整理成图标格数据 .
		_cells.append({
			"icon": str(_rewardView.get("icon", "")),
			"count": int(_rewardView.get("count", 0)),
			"description": RewardDescription(_rewardView),
		})
	# 返回面板需要的完整任务视图模型 .
	return {
		"id": questId,
		"title": str(_entry["name"]),
		"description": str(_entry["description"]),
		"objectiveLines": _objectiveLines,
		"conditionLines": _conditionLines,
		"numericText": NUMERIC_SEP.join(_numericTexts),
		"rewardCells": _cells,
	}


# 生成奖励说明文本 , 格式与背包一致 .
func RewardDescription(view: Dictionary) -> String:
	# 奖励说明文本片段 .
	var _parts: Array = []
	# 物品品阶名称 .
	var _tierName := GradeDefine.NameOf(int(view.get("tier", 0)))
	if not _tierName.is_empty():
		_parts.append(_tierName)
	# 物品分类名称 .
	var _categoryName := str(view.get("categoryName", ""))
	if not _categoryName.is_empty():
		_parts.append(_categoryName)
	_parts.append("%s ×%d" % [str(view.get("name", "")), int(view.get("count", 0))])
	# 奖励爆率 .
	var _chance := clampf(float(view.get("chance", 1.0)), 0.0, 1.0)
	if _chance < 1.0:
		_parts.append("爆率 " + ChanceText(_chance))
	# 拼接后的奖励说明 .
	var _text := " · ".join(_parts)
	# 奖励附加描述 .
	var _desc := str(view.get("desc", ""))
	if not _desc.is_empty():
		_text += "\n" + _desc
	return _text


# 追踪行被点击时转给详情面板显示 .
func OnQuestRowClicked(questId: String) -> void:
	if detail != null and is_instance_valid(detail):
		detailQuestId = questId
		detail.Open(QuestView(questId))


# 玩家胜利后按敌方出战名单推进击杀目标 .
func OnBattleFinished(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 战斗结果数据 .
	var _result: Dictionary = payload
	if not bool(_result.get("playerVictory", false)):
		return
	# 敌方出战名单原始值 .
	var _roster: Variant = _result.get("enemyRoster", {})
	if _roster is Dictionary:
		AdvanceKillCounts(_roster)


# 胜利阵容推进击杀目标 .
func AdvanceKillCounts(kills: Dictionary) -> int:
	if questStore == null:
		return 0
	# 击杀目标实际记入数量 .
	var _credited := questStore.AdvanceKillCounts(kills)
	if _credited > 0:
		PersistCharacterProgress()
		RefreshViews()
	return _credited


# 交付前检查 .
func CanTurnIn(questId: String) -> bool:
	return questStore != null and questStore.CanTurnIn(questId)


# 任务是否全部目标记满 .
func QuestComplete(questId: String) -> bool:
	if questStore == null or questId.is_empty():
		return false
	return questStore.IsComplete(questId)


# 任务名, 查不到给空 .
func QuestName(questId: String) -> String:
	if questStore == null or questId.is_empty():
		return ""
	return str(questStore.Quest(questId).get("name", ""))


# 交付推进 , 把数量记到任务目标上并返回实际记入的数量 .
func AdvanceCollect(questId: String, itemId: String, qty: int) -> int:
	if questStore == null or questId.is_empty():
		return 0
	# 收集目标实际记入数量 .
	var _credited := questStore.AdvanceCollect(questId, itemId, qty)
	if _credited > 0:
		PersistCharacterProgress()
		RefreshViews()
	return _credited


# 收集目标清单, NPC 索要与触发器共用 .
func CollectRequirements(questId: String) -> Array:
	if questStore == null or questId.is_empty():
		return []
	return questStore.CollectRequirements(questId)


# 结算奖励, 返回中文文案行 .
func ClaimRewards(questId: String, rng: RandomNumberGenerator = null) -> Array:
	# 奖励结算文案行 .
	var _lines: Array = []
	if questStore == null or questId.is_empty():
		return _lines
	if not questStore.IsAccepted(questId) or not questStore.IsComplete(questId):
		return _lines
	if not DataMgr.IsLive():
		return _lines
	if claimInFlight.has(questId):
		return _lines
	claimInFlight[questId] = true
	# 本次奖励判定使用的随机数发生器 .
	var _rollRng: RandomNumberGenerator = rng if rng != null else rewardRng
	# 收集本次命中的经济奖励，统一走单一意图事务 ClaimRewardAsync .
	var _grants: Array = []
	var _pendingTexts: Array = []
	for _reward in questStore.RewardsOf(questId):
		if not (_reward is Dictionary):
			continue
		var _row: Dictionary = _reward
		# 奖励类型: 原样优先匹配驼峰写法, 全小写写法兜底 .
		var _typeRaw := str(_row.get("type", "")).strip_edges()
		var _type := _typeRaw if _typeRaw in ["talentPoint", "manualPoint", "spirit"] else _typeRaw.to_lower()
		# 奖励数值 .
		var _value := maxi(int(_row.get("value", 0)), 0)
		# 奖励目标 id .
		var _target := str(_row.get("id", ""))
		# 奖励爆率 .
		var _chance := RewardChance(_row)
		if _chance <= 0.0:
			continue
		if _chance < 1.0 and _rollRng.randf() >= _chance:
			continue
		match _type:
			"gold", "spirit", "talentPoint", "manualPoint":
				_grants.append({"type": "currency", "key": _type, "amount": _value})
				_pendingTexts.append(questStore.RewardText({"type": _type, "value": _value}))
			"item":
				if not _target.is_empty() and _value > 0:
					_grants.append({"type": "item", "id": _target, "qty": _value})
					_pendingTexts.append(questStore.RewardText({"type": "item", "id": _target, "value": _value}))
			"character", "skill", "talent", "manual":
				_lines.append(questStore.RewardText(_row) + "（发放未接）")
	if not _grants.is_empty():
		var _claimRes: Dictionary = await DataMgr.Instance.ClaimRewardAsync(
			"quest", questId, _grants, DataMgr.Instance.NextRequestId("questReward")
		)
		if not bool(_claimRes.get("ok", false)):
			claimInFlight.erase(questId)
			var _err := str(_claimRes.get("error", "grantFailed"))
			if module != null and module.has_method("Events") and module.Events() != null:
				var _msg := "背包及溢出栏已满，请清理后再领取奖励" if _err == "overflowFull" else "奖励领取失败，任务未消耗"
				module.Events().Dispatch(Topics.UI_TOAST, {"text": _msg, "kind": "warn"})
			return _lines
		for _txt in _pendingTexts:
			_lines.append(_txt)
	claimInFlight.erase(questId)
	# 更新界面 , 完成后推进任务状态并重新应用掉落加成 .
	if not _lines.is_empty():
		RefreshViews()
	if questStore != null and questStore.IsAccepted(questId) and questStore.IsComplete(questId) and questStore.Release(questId, false):
		PersistCharacterProgress()
		ReapplyAllQuestBonus()
	return _lines


# 把奖励爆率限制在 0 到 1 之间 .
func RewardChance(reward: Dictionary) -> float:
	return clampf(float(reward.get("chance", 1.0)), 0.0, 1.0)


# 百分比文案 .
func ChanceText(chance: float) -> String:
	# 百分比数值 .
	var _percent := chance * 100.0
	if is_equal_approx(_percent, roundf(_percent)):
		return "%d%%" % int(roundf(_percent))
	return "%.1f%%" % _percent


# 爆率后缀, 满爆率不写 .
func ChanceSuffix(chance: float) -> String:
	return "" if chance >= 1.0 else "（爆率 %s）" % ChanceText(chance)


# 进度写进当前角色记录 .
func PersistCharacterProgress() -> void:
	if questStore == null or not DataMgr.IsLive():
		return
	if not is_instance_valid(Kernel):
		return
	Kernel.Roster.SetCharacterQuests(questStore.ProgressSnapshot())


# 进世界回填当前角色进度 .
func RestoreProgress() -> void:
	if questStore == null or not DataMgr.IsLive():
		return
	# 角色任务进度快照 .
	var _snapshot: Variant = {}
	if is_instance_valid(Kernel):
		_snapshot = Kernel.Roster.CharacterQuests()
	if _snapshot is Dictionary:
		questStore.RestoreProgress(_snapshot)


# 推进或结算后刷新追踪列表, 详情开着就原地重画 .
func RefreshViews() -> void:
	if tracker != null and is_instance_valid(tracker):
		tracker.SetQuests(questStore.Quests())
	if detail != null and is_instance_valid(detail) and detail.IsOpen() \
			and not detailQuestId.is_empty():
		detail.Open(QuestView(detailQuestId))