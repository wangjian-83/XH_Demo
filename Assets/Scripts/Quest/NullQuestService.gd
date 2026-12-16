class_name NullQuestService
extends RefCounted

# 任务模块没装载时使用的空实现 , 不挂面板也不消费按键 .
# 故意不 extends QuestService, 模块目录整个删掉也能编译 .


# HUD 就位, 空块不挂面板 .
func AttachHud(_trackerAnchor: Control, _detailAnchor: Control) -> void:
	pass


# 世界退树, 空块无面板可摘 .
func DetachHud() -> void:
	pass


# L 开关详情, 空块不消费按键 .
func ToggleDetail() -> bool:
	return false


# Esc 关详情, 空块让位 .
func CloseDetailIfOpen() -> bool:
	return false


# 详情是否开着, 空块恒 false .
func IsDetailOpen() -> bool:
	return false


# 任务是否能接, 空块恒 false .
func QuestAvailable(_questId: String) -> bool:
	return false


# 接取任务, 空块恒失败 .
func AcceptQuest(_questId: String, _lootBonus: float = 1.0) -> Dictionary:
	return {"ok": false, "message": "任务模块未装载"}


# 放弃任务, 空块恒失败 .
func AbandonQuest(_questId: String) -> Dictionary:
	return {"ok": false, "message": "任务模块未装载"}


# 任务是否达成, 空块恒 false .
func QuestComplete(_questId: String) -> bool:
	return false


# 任务名, 空块恒空 .
func QuestName(_questId: String) -> String:
	return ""


# 交付推进, 空块恒 0 .
func AdvanceCollect(_questId: String, _itemId: String, _qty: int) -> int:
	return 0


# 收集目标清单, 空块恒空 .
func CollectRequirements(_questId: String) -> Array:
	return []


# 胜利阵容推进, 空块恒 0 .
func AdvanceKillCounts(_kills: Dictionary) -> int:
	return 0


# 交付前检查, 空块恒 false .
func CanTurnIn(_questId: String) -> bool:
	return false


# 结算奖励, 空块恒空 .
func ClaimRewards(_questId: String) -> Array:
	return []