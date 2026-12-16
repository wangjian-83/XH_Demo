class_name NullMetaService
extends RefCounted

# meta 模块没装载时的空执行块：没有队伍、没有英雄名片，读给空结构，写什么也不做。
# 故意不 extends MetaService：模块目录整个删掉时这里照样能编译。


# 承诺面：养成存档根节点（空块没有存档片段，给空字典）
func Meta() -> Dictionary:
	return {}


# 调用点：UI/main.gd、Adventure/WorldView.gd（空队伍 = 主界面显示"队伍里还没有人"）
func Team() -> Array:
	return []


# 承诺面：分离队伍（空块 = 没有人）
func SplitTeam() -> Array:
	return []


# 承诺面：是否拥有该英雄（空块一律 false）
func OwnsHero(_heroId: String) -> bool:
	return false


# 承诺面：已拥有的英雄 id 列表（空块 = 一个人也没有）
func OwnedHeroIds() -> Array:
	return []


# 承诺面：重设队伍（写类，空块什么也不做）
func SetTeam(_heroIds: Array) -> void:
	pass


# 承诺面：重设当前队伍与分离队伍（写类，空块什么也不做）
func SetTeams(_teamIds: Array, _splitIds: Array) -> void:
	pass


# 承诺面：英雄等级（0 = 没有这个英雄）
func HeroLevel(_heroId: String) -> int:
	return 0


# 承诺面：英雄当前经验（0 = 没有 / 空块）
func HeroExp(_heroId: String) -> int:
	return 0


# 承诺面：加英雄经验（写类，空块什么也不做）
func AddHeroExp(_heroId: String, _amount: int) -> void:
	pass


# 承诺面：设置玩家等级上限（空块什么也不做）
func SetHeroLevelCap(_cap: int) -> void:
	pass


# 承诺面：使用完整形态物件（写类，空块不消耗材料，给空结果）
func UseFinalItem(_uid: String) -> Dictionary:
	return {}


# 承诺面：制作落点直接发放完整形态产物（空块不写）
func GrantFinalItem(_defId: String) -> Dictionary:
	return {}


# 承诺面：附魔写到装备实例（空块不写）
func ApplyEnchant(_equipmentUid: String, _enchantId: String) -> Dictionary:
	return {}


# 承诺面：背包里的装备实例
func OwnedEquipment() -> Array:
	return []


# 承诺面：背包里的心法实例
func OwnedHeartMethods() -> Array:
	return []


# 承诺面：已拥有的法器 ID
func OwnedArtifactIds() -> Array:
	return []


# 承诺面：已拥有的天赋 ID
func OwnedTalentIds() -> Array:
	return []


# 承诺面：角色天赋层选择（空块给空字典） .
func HeroTalentPicks(_heroId: String) -> Dictionary:
	return {}


# 承诺面：记天赋层选择（写类，空块什么也不做） .
func SetHeroTalentPick(_heroId: String, _tierLevel: int, _nodeId: String) -> void:
	pass


# 承诺面：清天赋层选择（写类，空块什么也不做） .
func ClearHeroTalentPick(_heroId: String, _tierLevel: int) -> void:
	pass


# 承诺面：当前法器 ID（"" = 没挂）
func ActiveArtifactId() -> String:
	return ""


# 承诺面：当前挂上的天赋 ID
func ActiveTalentIds() -> Array:
	return []


# 承诺面：某个英雄的穿戴表（空字典 = 什么都没穿）
func Equipped(_heroId: String) -> Dictionary:
	return {}


# 承诺面：装备实例（空字典 = 没有这件）
func EquipmentInstance(_uid: String) -> Dictionary:
	return {}


# 承诺面：谁穿着这件装备（"" = 没人穿）
func EquipmentOwner(_uid: String) -> String:
	return ""


# 承诺面：谁挂着这件心法（"" = 没人挂）
func HeartOwner(_uid: String) -> String:
	return ""


# 承诺面：心法实例（空字典 = 没有这件）
func HeartInstance(_uid: String) -> Dictionary:
	return {}


# 承诺面：心法修炼进度（空块给初始值，不落盘）
func HeartProgress(_heroId: String, _heartName: String) -> Dictionary:
	return {"rate": 100.0, "nodes": {}}


# 承诺面：写心法修炼进度（空块什么也不做）
func UpdateHeartProgress(_heroId: String, _heartName: String, _progress: Dictionary) -> void:
	pass


# 承诺面：废弃心法（空块什么也不做）
func ForgetHeartMethod(_heroId: String, _heartName: String) -> bool:
	return false


# 承诺面：角色已掌握的心法列表（空数组 = 没学）
func HeroHeartMethods(_heroId: String) -> Array:
	return []


# 承诺面：学习心法（空块返回失败）
func LearnHeartMethod(_heroId: String, _heartId: String) -> Dictionary:
	return {"ok": false, "error": "metaOffline", "message": "养成模块未装载"}


# 承诺面：背包装备生成实例并穿戴（写类，空块什么也不做）
func EquipFromStack(_heroId: String, _stackUid: String) -> Dictionary:
	return {}


# 承诺面：穿装备（写类，空块什么也不做）
func EquipEquipment(_heroId: String, _equipmentUid: String) -> Dictionary:
	return {}


# 承诺面：脱装备（写类，空块什么也不做）
func Unequip(_heroId: String, _slot: String) -> void:
	pass


# 承诺面：心法槽位数（0 = 没有英雄）
func HeartSlots(_heroId: String) -> int:
	return 0


# 承诺面：挂心法（写类，空块什么也不做）
func EquipHeart(_heroId: String, _heartUid: String, _slotIndex: int = -1) -> Dictionary:
	return {}


# 承诺面：摘心法（写类，空块什么也不做）
func UnequipHeart(_heroId: String, _slotIndex: int) -> void:
	pass


# 承诺面：换法器（写类，空块什么也不做）
func EquipArtifact(_artifactId: String) -> void:
	pass


# 承诺面：卸法器（写类，空块什么也不做）
func UnequipArtifact() -> void:
	pass


# 承诺面：日常增益（空块不写）
func AddBuff(_buff: Dictionary, _durationSeconds: float) -> Dictionary:
	return {"ok": false}


# 空块不推进增益 .
func TickBuffs(_delta: float) -> void:
	pass


# 空块没有增益剩余 .
func BuffRemain(_buffId: String) -> float:
	return 0.0


# 空块没有生效增益 .
func ActiveBuffs() -> Array:
	return []


# 空块不清理增益 .
func ClearBuffs() -> void:
	pass


# 空块永远没有增益 .
func HasBuff(_buffId: String) -> bool:
	return false


# 空块没有增益修正 .
func BuffMods() -> Dictionary:
	return {}


# 承诺面：勾选/取消天赋（写类，空块什么也不做）
func ToggleTalent(_talentId: String) -> void:
	pass


# 承诺面：事件奖励直接学技能（空块不写入）
func LearnSkill(_skillId: String) -> Dictionary:
	return {"ok": false, "error": "metaUnavailable", "message": "养成模块未装载"}


# 承诺面：附魔（写类，空块不扣材料，给空结果）
func CraftEnchant(_equipmentUid: String, _recipeId: String) -> Dictionary:
	return {}


# 调用点：Battle/battle_service.gd（空数组 = 没有可上场的队伍）
func BuildParty() -> Array:
	return []


# 承诺面：队长 id（空块 = 没有队长）
func CaptainId() -> String:
	return ""


# 承诺面：角色最终速度点数（空块 = 0）
func HeroSpeedPoints(_heroId: String) -> float:
	return 0.0


# 承诺面：所有上阵角色最高等级（空块 = 0）
func DeployedMaxLevel() -> int:
	return 0


# 承诺面：世界出场名单（空块 = 没有人）
func WorldRoster() -> Array:
	return []


# 承诺面：战斗上场名单（空块 = 没有人）
func BattleRoster() -> Array:
	return []


# 调用点：Battle/battle_service.gd（空数组 = 没有可上场的队伍）
func BuildWorldParty() -> Array:
	return []


# 调用点：Battle/battle_service.gd（空字典 = 敌人数据缺失，Battle 按 no_enemies 返回）
func BuildEnemy(_enemyId: String, _levelOverride: int = 0, _uid: String = "",
		_equipment: Array = []) -> Dictionary:
	return {}


# 承诺面：战斗全局加成（空字典 = 无法器效果、无天赋加成）
func BuildBattleGlobals() -> Dictionary:
	return {}


# 调用点：UI/main.gd（空字典 = 跳过这张英雄卡）
func HeroSummary(_heroId: String) -> Dictionary:
	return {}
