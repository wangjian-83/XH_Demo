class_name QuestService
extends RefCounted

## 任务模块控制器（MVC 的 C）：分发 + 任务拆解 + 逻辑调用。
## 世界只经 QuestMgr 一条线呼叫（attach_hud / detach_hud / toggle_detail / close_detail_if_open）；
## 控制器把一条任务拆解成「渲染就绪」的视图模型（标题/描述/目标行/条件行/合并后的奖励格），喂给面板。
## 面板（quest_tracker / quest_detail）是独立 tscn，运行时 load 挂上 HUD 锚点，只负责渲染与用户直接交互，
## 不读表、不拆解、不合并——替换 tscn 即热更。模型是 quest_store（读表/归一化/逐条文案）。

const QUEST_STORE_SCRIPT := preload("res://Assets/Scripts/Quest/QuestStore.gd")
const TRACKER_SCENE := "res://Assets/Resources/UI/Quest/QuestTracker.tscn"
const DETAIL_SCENE := "res://Assets/Resources/UI/Quest/QuestDetail.tscn"
const NUMERIC_SEP := " · "

var store: QUEST_STORE_SCRIPT = null
var tracker: Control = null
var detail: Control = null
var module: Node = null


func Setup(module: Node) -> bool:
	self.module = module
	store = QUEST_STORE_SCRIPT.new()
	return true


## 模型句柄（供控制器内部与回归测试取用；面板不直接碰它）。
func Store() -> QUEST_STORE_SCRIPT:
	return store


## 世界 HUD 就位后调一次：读任务表，load 两块面板挂进锚点，接好「追踪行点击→控制器拆解→喂详情」。
## 每次进世界都重读任务表（与拆分前 world_view 逐次 load_all 的行为一致）。
func AttachHud(trackerAnchor: Control, detailAnchor: Control) -> void:
	DetachHud()
	if store == null:
		store = QUEST_STORE_SCRIPT.new()
	store.LoadAll()
	if trackerAnchor != null and is_instance_valid(trackerAnchor):
		tracker = (load(TRACKER_SCENE) as PackedScene).instantiate()
		trackerAnchor.add_child(tracker)
		tracker.SetQuests(store.quests())
		tracker.QuestClicked.connect(OnQuestRowClicked)
	if detailAnchor != null and is_instance_valid(detailAnchor):
		detail = (load(DETAIL_SCENE) as PackedScene).instantiate()
		detailAnchor.add_child(detail)


## 世界退树时调一次：断开信号、摘下面板引用。面板随 HUD 一起被释放，这里只防悬空引用。
func DetachHud() -> void:
	if tracker != null and is_instance_valid(tracker):
		if tracker.QuestClicked.is_connected(OnQuestRowClicked):
			tracker.QuestClicked.disconnect(OnQuestRowClicked)
		tracker.queue_free()
	if detail != null and is_instance_valid(detail):
		detail.queue_free()
	tracker = null
	detail = null


## L 键：开着就关；关着就拆解追踪列表第一条喂给详情。返回是否消费了这次按键。
func ToggleDetail() -> bool:
	if detail == null or not is_instance_valid(detail):
		return false
	if detail.IsOpen():
		detail.close()
		return true
	var _ids: Array = tracker.QuestIds() if tracker != null and is_instance_valid(tracker) else []
	if _ids.is_empty():
		return false
	detail.open(QuestView(str(_ids[0])))
	return true


## Esc 链里的一环：详情开着就关并消费；没开返回 false，让位给大地图/队伍面板。
func CloseDetailIfOpen() -> bool:
	if detail != null and is_instance_valid(detail) and detail.IsOpen():
		detail.close()
		return true
	return false


func IsDetailOpen() -> bool:
	return detail != null and is_instance_valid(detail) and detail.IsOpen()


## 任务拆解（控制器的核心活）：把一条任务翻成面板能直接画的视图模型。
## 目标/条件逐条取模型文案；奖励先按「数值型按类型 / 实体型按类型+编号」堆叠合并，
## 再翻成图标格数据（图标名/数量/说明）。合并只在控制器做，复制奖励字典再改数量，绝不回写模型原始数据。
## 返回空字典表示没有这条任务（面板收到空模型就不显示）。
func QuestView(questId: String) -> Dictionary:
	if store == null:
		return {}
	var _entry: Dictionary = store.quest(questId)
	if _entry.is_empty():
		return {}
	var _objectiveLines: Array = []
	for _index in range(_entry["objectives"].size()):
		_objectiveLines.append(store.ObjectiveText(questId, _index))
	var _conditionLines: Array = []
	for _condition in _entry["conditions"]:
		_conditionLines.append(store.ConditionText(_condition))

	var _numericSums: Dictionary = {}
	var _numericOrder: Array = []
	var _itemGroups: Dictionary = {}
	var _itemOrder: Array = []
	for _reward in _entry["rewards"]:
		var _type := str(_reward.get("type", ""))
		var _value := int(_reward.get("value", 0))
		var _view: Dictionary = store._rewardView(_reward)
		if bool(_view.get("numeric", false)):
			if not _numericSums.has(_type):
				_numericSums[_type] = 0
				_numericOrder.append(_type)
			_numericSums[_type] = int(_numericSums[_type]) + _value
		else:
			var _key := _type + ":" + str(_reward.get("id", ""))
			if not _itemGroups.has(_key):
				_itemGroups[_key] = {"reward": _reward, "total": 0}
				_itemOrder.append(_key)
			_itemGroups[_key]["total"] = int(_itemGroups[_key]["total"]) + _value
	var _numericTexts: Array = []
	for _type in _numericOrder:
		_numericTexts.append(store.RewardText({"type": _type, "value": _numericSums[_type]}))
	var _cells: Array = []
	for _key in _itemOrder:
		var _group: Dictionary = _itemGroups[_key]
		var _merged: Dictionary = (_group["reward"] as Dictionary).duplicate()
		_merged["value"] = _group["total"]
		var _rewardView: Dictionary = store._rewardView(_merged)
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


## 奖励说明富文本，口径同背包：品阶 · 类别 · 名称 ×数量，另起一行接描述。
## 角色/技能等实体表没有品阶/类别时自动省略对应段，避免出现空的分隔点。
func RewardDescription(view: Dictionary) -> String:
	var _parts: Array = []
	var _tierName := GradeDefine.NameOf(int(view.get("tier", 0)))
	if not _tierName.is_empty():
		_parts.append(_tierName)
	var _categoryName := str(view.get("categoryName", ""))
	if not _categoryName.is_empty():
		_parts.append(_categoryName)
	_parts.append("%s ×%d" % [str(view.get("name", "")), int(view.get("count", 0))])
	var _text := " · ".join(_parts)
	var _desc := str(view.get("desc", ""))
	if not _desc.is_empty():
		_text += "\n" + _desc
	return _text


func OnQuestRowClicked(questId: String) -> void:
	if detail != null and is_instance_valid(detail):
		detail.open(QuestView(questId))