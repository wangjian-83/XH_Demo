class_name QuestMgr
extends RefCounted

# 任务模块固定入口 , 实现块由模块 setup 挂上 , teardown 摘掉 .
# 没装载时挂空实现 , Instance 永不为 null , 调用方拿到的永远是同方法集对象 .

# 空实现 .
const NULL_SERVICE := preload("res://Assets/Scripts/Quest/NullQuestService.gd")

# 当前实现块 .
static var Instance = null
# 是否已装载 .
static var live := false


# 启动先挂空实现 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定实现块 .
static func Bind(service) -> void:
	Instance = service
	live = true


# 解绑实现块, 换回空实现 .
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


# 是否已装载 .
static func IsLive() -> bool:
	return live


# 头顶感叹号只问这一句 , 判断任务能不能接 .
static func QuestAvailable(questId: String) -> bool:
	return bool(Instance.QuestAvailable(questId))


# 接取任务并挂材料爆率 .
static func AcceptQuest(questId: String, lootBonus: float = 1.0) -> Dictionary:
	# 接取任务返回结果 .
	var _result: Variant = Instance.AcceptQuest(questId, lootBonus)
	return _result if _result is Dictionary else {"ok": false, "message": "任务模块未就绪"}


# 放弃任务 , 清空进度与材料爆率 .
static func AbandonQuest(questId: String) -> Dictionary:
	# 放弃任务返回结果 .
	var _result: Variant = Instance.AbandonQuest(questId)
	return _result if _result is Dictionary else {"ok": false, "message": "任务模块未就绪"}


# 任务是否全部目标记满 .
static func QuestComplete(questId: String) -> bool:
	return bool(Instance.QuestComplete(questId))


# 任务名, toast 与日志用 .
static func QuestName(questId: String) -> String:
	return str(Instance.QuestName(questId))


# 交付推进, 返回实际记上的数量 .
static func AdvanceCollect(questId: String, itemId: String, qty: int) -> int:
	return int(Instance.AdvanceCollect(questId, itemId, qty))


# 收集目标清单 .
static func CollectRequirements(questId: String) -> Array:
	# 收集目标查询结果 .
	var _result: Variant = Instance.CollectRequirements(questId)
	return _result if _result is Array else []


# 胜利阵容推进击杀目标 .
static func AdvanceKillCounts(kills: Dictionary) -> int:
	return int(Instance.AdvanceKillCounts(kills))


# 交付前检查 .
static func CanTurnIn(questId: String) -> bool:
	return bool(Instance.CanTurnIn(questId))


# 结算奖励, 返回中文文案行 .
static func ClaimRewards(questId: String) -> Array:
	# 奖励结算结果 .
	var _result: Variant = await Instance.ClaimRewards(questId)
	return _result if _result is Array else []