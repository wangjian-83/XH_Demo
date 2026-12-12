class_name QuestService
extends RefCounted

# 任务控制器: 分发、任务拆解、逻辑调用; 世界只经 QuestMgr 一条线进来 .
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


# 世界 HUD 就位: 重读任务表、回填进度、挂两块面板 .
func AttachHud(trackerAnchor: Control, detailAnchor: Control) -> void:
	DetachHud()
	if questStore == null:
		questStore = QUEST_STORE_SCRIPT.new()
	questStore.LoadAll()
	RestoreProgress()
	ReapplyAllQuestBonus()
	if trackerAnchor != null and is_instance_valid(trackerAnchor):
		tracker = (load(TRACKER_SCENE) as PackedScene).instantiate()
		trackerAnchor.add_child(tracker)
		tracker.SetQuests(questStore.Quests())
		tracker.QuestClicked.connect(OnQuestRowClicked)
	if detailAnchor != null and is_instance_valid(detailAnchor):
		detail = (load(DETAIL_SCENE) as PackedScene).instantiate()
		detailAnchor.add_child(detail)


# 世界退树: 断信号、摘面板引用 .
func DetachHud() -> void:
	if tracker != null and is_instance_valid(tracker):
		if tracker.QuestClicked.is_connected(OnQuestRowClicked):
			tracker.QuestClicked.disconnect(OnQuestRowClicked)
		tracker.queue_free()
	if detail != null and is_instance_valid(detail):
		detail.queue_free()
	tracker = null
	detail = null


# L 键: 开着就关, 关着就拆追踪列表第一条喂详情 .
func ToggleDetail() -> bool:
	if detail == null or not is_instance_valid(detail):
		return false
	if detail.IsOpen():
		detail.Close()
		return true
	var _ids: Array = tracker.QuestIds() if tracker != null and is_instance_valid(tracker) else []
	if _ids.is_empty():
		return false
	detailQuestId = str(_ids[0])
	detail.Open(QuestView(detailQuestId))
	return true


# Esc 一环: 详情开着就关并消费按键 .
func CloseDetailIfOpen() -> bool:
	if detail != null and is_instance_valid(detail) and detail.IsOpen():
		detail.Close()
		return true
	return false


# 详情是否开着 .
func IsDetailOpen() -> bool:
	return detail != null and is_instance_valid(detail) and detail.IsOpen()


# 头顶“!”的数据源: 任务存在且没接没完成就算可接 .
func QuestAvailable(questId: String) -> bool:
	if questStore == null or questId.is_empty():
		return false
	if questStore.Quest(questId).is_empty():
		return false
	return not questStore.IsComplete(questId) and not questStore.IsAccepted(questId)


# 接取任务: 记状态、挂材料爆率、落档刷新 .
func AcceptQuest(questId: String, lootBonus: float = 1.0) -> Dictionary:
	if questStore == null:
		return {"ok": false, "message": "任务模块未就绪"}
	if questStore.Quest(questId).is_empty():
		return {"ok": false, "message": "没有这条任务：" + questId}
	if not questStore.Accept(questId, lootBonus):
		return {"ok": false, "message": "任务已接取"}
	PersistCharacterProgress()
	RefreshViews()
	var _bonus := ReapplyAllQuestBonus()
	var _message := "已接取：" + QuestName(questId)
	if _bonus > 1.0:
		_message += "（材料爆率 ×%s）" % FormatMultiplier(_bonus)
	return {"ok": true, "message": _message, "lootBonus": _bonus}


# 放弃任务: 清进度与爆率 .
func AbandonQuest(questId: String) -> Dictionary:
	if questStore == null or not questStore.Release(questId):
		return {"ok": false, "message": "任务未接取"}
	PersistCharacterProgress()
	RefreshViews()
	ReapplyAllQuestBonus()
	return {"ok": true, "message": "已放弃：" + QuestName(questId)}


# 重挂材料爆率: 只作用于已接任务的收集目标, 同材料取最大倍率 .
func ReapplyAllQuestBonus() -> float:
	if questStore == null:
		return 1.0
	var _bonus: Dictionary = {}
	var _top := 1.0
	for _questId in questStore.AcceptedIds():
		var _multiplier := questStore.AcceptedBonus(str(_questId))
		if _multiplier <= 1.0:
			continue
		_top = maxf(_top, _multiplier)
		for _requirement in CollectRequirements(str(_questId)):
			var _target := str((_requirement as Dictionary).get("id", "")).strip_edges()
			if not _target.is_empty():
				_bonus[_target] = maxf(_multiplier, float(_bonus.get(_target, 1.0)))
	if DataMgr.IsLive():
		DataMgr.Instance.SetLootBonus(_bonus)
	return _top


# 倍率文案 .
func FormatMultiplier(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


# 任务拆解: 翻成面板能直接画的视图模型, 奖励格在这里合并 .
func QuestView(questId: String) -> Dictionary:
	if questStore == null:
		return {}
	var _entry: Dictionary = questStore.Quest(questId)
	if _entry.is_empty():
		return {}
	var _objectiveLines: Array = []
	for _index in range(_entry["objectives"].size()):
		_objectiveLines.append(questStore.ObjectiveText(questId, _index))
	var _conditionLines: Array = []
	for _condition in _entry["conditions"]:
		_conditionLines.append(questStore.ConditionText(_condition))

	var _numericSums: Dictionary = {}
	var _numericOrder: Array = []
	var _itemGroups: Dictionary = {}
	var _itemOrder: Array = []
	for _reward in _entry["rewards"]:
		var _type := str(_reward.get("type", ""))
		var _value := int(_reward.get("value", 0))
		var _chance := RewardChance(_reward)
		var _view: Dictionary = questStore.RewardView(_reward)
		if bool(_view.get("numeric", false)):
			var _numericKey := _type + ":" + str(_chance)
			if not _numericSums.has(_numericKey):
				_numericSums[_numericKey] = {"type": _type, "chance": _chance, "total": 0}
				_numericOrder.append(_numericKey)
			var _numericGroup: Dictionary = _numericSums[_numericKey]
			_numericGroup["total"] = int(_numericGroup["total"]) + _value
		else:
			var _key := _type + ":" + str(_reward.get("id", "")) + ":" + str(_chance)
			if not _itemGroups.has(_key):
				_itemGroups[_key] = {"reward": _reward, "total": 0}
				_itemOrder.append(_key)
			_itemGroups[_key]["total"] = int(_itemGroups[_key]["total"]) + _value
	var _numericTexts: Array = []
	for _key in _numericOrder:
		var _numericGroup: Dictionary = _numericSums[_key]
		var _numericText := questStore.RewardText({"type": _numericGroup["type"], "value": _numericGroup["total"]})
		_numericTexts.append(_numericText + ChanceSuffix(float(_numericGroup["chance"])))
	var _cells: Array = []
	for _key in _itemOrder:
		var _group: Dictionary = _itemGroups[_key]
		var _merged: Dictionary = (_group["reward"] as Dictionary).duplicate()
		_merged["value"] = _group["total"]
		var _rewardView: Dictionary = questStore.RewardView(_merged)
		_cells.append({
			"icon": str(_rewardView.get("icon", "")),
			"count": int(_rewardView.get("count", 0)),
			"description": RewardDescription(_rewardView),
		})
	return {
		"id": questId,
		"title": str(_entry["name"]),
		"description": str(_entry["description"]),
		"objectiveLines": _objectiveLines,
		"conditionLines": _conditionLines,
		"numericText": NUMERIC_SEP.join(_numericTexts),
		"rewardCells": _cells,
	}


# 奖励说明富文本, 口径同背包 .
func RewardDescription(view: Dictionary) -> String:
	var _parts: Array = []
	var _tierName := GradeDefine.NameOf(int(view.get("tier", 0)))
	if not _tierName.is_empty():
		_parts.append(_tierName)
	var _categoryName := str(view.get("categoryName", ""))
	if not _categoryName.is_empty():
		_parts.append(_categoryName)
	_parts.append("%s ×%d" % [str(view.get("name", "")), int(view.get("count", 0))])
	var _chance := clampf(float(view.get("chance", 1.0)), 0.0, 1.0)
	if _chance < 1.0:
		_parts.append("爆率 " + ChanceText(_chance))
	var _text := " · ".join(_parts)
	var _desc := str(view.get("desc", ""))
	if not _desc.is_empty():
		_text += "\n" + _desc
	return _text


# 追踪行点击: 拆给详情 .
func OnQuestRowClicked(questId: String) -> void:
	if detail != null and is_instance_valid(detail):
		detailQuestId = questId
		detail.Open(QuestView(questId))


# 玩家胜利后按敌方出战名单推进击杀目标 .
func OnBattleFinished(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _result: Dictionary = payload
	if not bool(_result.get("playerVictory", false)):
		return
	var _roster: Variant = _result.get("enemyRoster", {})
	if _roster is Dictionary:
		AdvanceKillCounts(_roster)


# 胜利阵容推进击杀目标 .
func AdvanceKillCounts(kills: Dictionary) -> int:
	if questStore == null:
		return 0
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


# 交付推进: 记到任务目标上, 返回实际记上的数量 .
func AdvanceCollect(questId: String, itemId: String, qty: int) -> int:
	if questStore == null or questId.is_empty():
		return 0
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
	var _lines: Array = []
	if questStore == null or questId.is_empty():
		return _lines
	if not questStore.IsAccepted(questId) or not questStore.IsComplete(questId):
		return _lines
	if not DataMgr.IsLive():
		return _lines
	var _rollRng: RandomNumberGenerator = rng if rng != null else rewardRng
	for _reward in questStore.RewardsOf(questId):
		var _row: Dictionary = _reward
		var _type := str(_row.get("type", "")).to_lower()
		var _value := maxi(int(_row.get("value", 0)), 0)
		var _target := str(_row.get("id", ""))
		var _chance := RewardChance(_row)
		if _chance <= 0.0:
			continue
		if _chance < 1.0 and _rollRng.randf() >= _chance:
			continue
		match _type:
			"gold", "spirit", "talentPoint", "manualPoint":
				DataMgr.Instance.AddCurrency(_type, _value)
				_lines.append(questStore.RewardText({"type": _type, "value": _value}))
			"item":
				if not _target.is_empty() and _value > 0:
					DataMgr.Instance.AddItem(_target, _value)
					_lines.append(questStore.RewardText({"type": "item", "id": _target, "value": _value}))
			"character", "skill", "talent", "manual":
				_lines.append(questStore.RewardText(_row) + "（发放未接）")
	if not _lines.is_empty():
		RefreshViews()
	if questStore.IsComplete(questId) and questStore.Release(questId, false):
		PersistCharacterProgress()
		ReapplyAllQuestBonus()
	return _lines


# 奖励爆率归一 .
func RewardChance(reward: Dictionary) -> float:
	return clampf(float(reward.get("chance", 1.0)), 0.0, 1.0)


# 百分比文案 .
func ChanceText(chance: float) -> String:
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