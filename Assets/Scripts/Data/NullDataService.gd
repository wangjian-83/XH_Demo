class_name NullDataService
extends RefCounted

# data 模块没装载时的空执行块：方法集对准调用点，读给空结构，写什么也不做。
# 故意不 extends DataService：模块目录整个删掉时这里照样能编译。
# 方法名/参数/返回类型与 DataService.gd 的公开业务口一一对应；参数名带下划线前缀只为消掉未使用告警。

# ------------------------------------------------------------------ tables

# 调用点：UI/views/SettingsView.gd（重置存档后补初始数据）
func SeedStarterIfNeeded() -> void:
	pass


# 调用点：Battle/BattleService.gd（items）、Battle/SkillService.gd（skills）、Battle/BattleUnitToken.gd（statuses）、Meta/MetaService.gd（affixes/equipBases）、Adventure/InteractionService.gd（resources）、Adventure/interactions/ChestProvider.gd（chests）、UI/CharacterSelectView.gd（heroes/scenes）
func Table(_tableName: String) -> Variant:
	return []


# 取制作子表 , 空块恒空数组 .
func CraftTable(_tableName: String) -> Variant:
	return []


# 调用点：Battle/TacticsView.gd（战利品名字）、Meta/MetaService.gd（材料定义）
func Item(_defId: String) -> Dictionary:
	return {}


# 调用点：Adventure/WorldHeroView.gd（主角造型）、Meta/MetaService.gd（英雄底牌）
func Hero(_heroId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（战利品技能名/队伍技能存在性）、AI/AIService.gd（技能行）
func Skill(_skillId: String) -> Dictionary:
	return {}


# 用途：状态表按 ID 取行；空字典 = 没有这个状态
func Status(_statusId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（BuildEnemy 的底牌）
func Enemy(_enemyId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（战利品法器名、器灵效果）
func Artifact(_artifactId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（天赋名与属性修正）
func Talent(_talentId: String) -> Dictionary:
	return {}


# 角色天赋（每个角色选用一套）
func TalentTree(_talentTreeId: String) -> Dictionary:
	return {}


# 天赋节点（天赋里的可选条目）
func TalentNode(_talentNodeId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（装配心法）
func HeartMethod(_heartId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（装备词条修正）
func Affix(_affixId: String) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（附魔配方校验）
func EnchantRecipe(_recipeId: String) -> Dictionary:
	return {}


# 用途：地图表按 ID 取行；空字典 = 没有这张图
func MapDef(_mapId: String) -> Dictionary:
	return {}


# 用途：地图表整表；空数组 = 没有可选地图
func AllMaps() -> Array:
	return []


# 用途：图地图整表（世界图连线）；空数组 = 没有图
func GraphMaps() -> Array:
	return []


# 用途：图地图按 ID 取行
func GraphMapDef(_mapId: String) -> Dictionary:
	return {}


# 用途：节点类型表整表
func NodeTypes() -> Array:
	return []


# 用途：节点类型按 ID 取行
func NodeType(_typeId: String) -> Dictionary:
	return {}


# 用途：分类陈列（背包按 category 分组）；空数组 = 陈列空
func ItemsInCategory(_category: String) -> Array:
	return []


# 用途：掉落池按 poolKey 取；空数组 = 这个池子不掉东西
func GetLootTable(_poolKey: String) -> Array:
	return []


# ------------------------------------------------------------------ board

# 用途：背包格子里的堆叠列表；空数组 = 背包空
func Board() -> Array:
	return []


# 用途：格子号落在第几个包；-1 = 不在任何包里
func BagOf(_slot: int) -> int:
	return -1


# 用途：某个包的定长格子表（界面按格号摆）；空数组 = 不摆
func BagSlots(_bag: int) -> Array:
	return []


# 用途：某个包里的堆叠列表；空数组 = 这个包空
func BagStacks(_bag: int) -> Array:
	return []


# 用途：某个包第一个空格子的全局格号；-1 = 这个包满了
func FreeSlotInBag(_bag: int) -> int:
	return -1


# 用途：按格号取堆叠；空字典 = 这一格空着
func StackAt(_slot: int) -> Dictionary:
	return {}


# 调用点：Meta/MetaService.gd（按 uid 找堆叠）
func StackByUid(_uid: String) -> Dictionary:
	return {}


# 用途：背包 + 溢出摊平；空数组 = 一件东西都没有
func AllStacks() -> Array:
	return []


# 用途：背包里堆叠数
func BoardCount() -> int:
	return 0


# 用途：背包 + 溢出总数（界面角标）
func TotalItemCount() -> int:
	return 0


# ------------------------------------------------------------------ cube

# 用途：方块里的材料；空数组 = 方块空
func Cube() -> Array:
	return []


# 用途：方块定长格子表
func CubeSlots() -> Array:
	return []


# 用途：方块按格号取材料；空字典 = 这一格空着
func CubeStackAt(_slot: int) -> Dictionary:
	return {}


# 用途：背包 -> 方块（写）；空字典 = 一步也没挪
func MoveBoardToCube(_fromSlot: int, _toCubeSlot: int) -> Dictionary:
	return {}


# 用途：方块 -> 背包（写）；空字典 = 一步也没挪
func MoveCubeToBoard(_cubeSlot: int, _toBoardSlot: int) -> Dictionary:
	return {}


# 用途：方块清回背包（写）；空字典 = 一步也没挪
func EmptyCubeToBag() -> Dictionary:
	return {}


# 用途：方块内挪格（写）；空字典 = 一步也没挪
func MoveCubeSlots(_fromSlot: int, _toSlot: int) -> Dictionary:
	return {}


# 用途：背包内拖动/叠加/交换（写）；空字典 = 一步也没挪
func RearrangeBoardSlots(_fromSlot: int, _toSlot: int) -> Dictionary:
	return {}


# 用途：从堆叠分离数量到当前背包空格（写）；空字典 = 没分离
func SplitStack(_uid: String, _qty: int, _bag: int = -1) -> Dictionary:
	return {}


# 用途：方块里材料件数
func CubeTotalQty() -> int:
	return 0


# 用途：方块提示文案；空串 = 不提示
func CubeHint() -> String:
	return ""


# 用途：方块三件转换（写 + 发 MERGE_COMPLETED）；空字典 = 没转成
func CubeTransmute() -> Dictionary:
	return {}


# ------------------------------------------------------------------ items

# 用途：购买前检查正常背包容量；空块永远放不下。
func CanAcceptItem(_defId: String, _qty: int = 1) -> bool:
	return false


# 用途：加物品（写，满格进溢出背包）；空字典 = 一件也没加
func AddItem(_defId: String, _qty: int = 1, _targetSlot: int = -1) -> Dictionary:
	return {}


# 用途：制作新物品提醒（会话内）；空块永远没有提醒
func MarkNewItems(_uids: Array) -> void:
	pass


# 空块永远没有新入包标记 .
func IsNewItem(_uid: String) -> bool:
	return false


# 空块清除新入包标记 .
func ClearNewItem(_uid: String) -> void:
	pass


# 空块没有新入包 uid .
func NewItemUids() -> Array:
	return []


# 调用点：Meta/MetaService.gd（按 uid 扣材料）；false = 没扣到
func RemoveUid(_uid: String, _qty: int = 1) -> bool:
	return false


# 用途：按格号扣物品（写）；false = 没扣到
func RemoveSlot(_slot: int, _qty: int = 1) -> bool:
	return false


# 用途：按物品数总数（读）；空执行块恒 0
func CountItem(_defId: String) -> int:
	return 0


# 用途：按物品扣数量（写）；false = 没扣到
func TakeItem(_defId: String, _qty: int) -> bool:
	return false


# 用途：两格合成（写 + 发 MERGE_COMPLETED）；空字典 = 没动
func CombineSlots(_fromSlot: int, _toSlot: int) -> Dictionary:
	return {}


# 用途：两格能不能合成；false = 不能
func CanMergeSlots(_fromSlot: int, _toSlot: int) -> bool:
	return false


# 用途：合成提示文案；空串 = 不提示
func MergeHint(_slot: int) -> String:
	return ""


# ------------------------------------------------------------------ loot

# 调用点：Battle/BattleService.gd（战后战利品）；空数组 = 这一局什么也没掉
func GrantLoot(_poolKey: String, _count: int = 1, _rng: RandomNumberGenerator = null) -> Array:
	return []


# 空块不发放战利品 .
func GrantLootEntries(_entries: Array, _count: int = 1, _rng: RandomNumberGenerator = null) -> Array:
	return []


# 用途：按清单批量发放；空数组 = 一件也没发
func GrantItems(_entries: Array) -> Array:
	return []


# ------------------------------------------------------------------ loot bonus

# 用途：任务期间临时材料爆率（空块没有数据表，恒 1）
func LootBonusFor(_defId: String) -> float:
	return 1.0


# 空块不改变任务掉落概率 .
func TaskLootChance(_itemId: String, baseChance: float) -> float:
	return baseChance


# 空块没有掉落加成表 .
func LootBonusMap() -> Dictionary:
	return {}


# 空块不设置掉落加成 .
func SetLootBonus(_bonus: Dictionary) -> void:
	pass


# 空块不清掉落加成 .
func ClearLootBonus() -> void:
	pass


# ------------------------------------------------------------------ currencies

# 调用点：UI/views/CharacterView.gd、CraftView.gd、LearnListView.gd、NpcShopView.gd、ShopView.gd（金币等货币）、Adventure/MonsterWorld.gd、NpcWorld.gd、WorldMonsterBridge.gd、WorldNpcView.gd、Craft/CraftRules.gd（货币余额）
func GetCurrency(_key: String) -> int:
	return 0


# 调用点：Battle/BattleService.gd（战后金币与附魔尘）
func AddCurrency(_key: String, _amount: int) -> void:
	pass


# 调用点：Craft/LandingEnchant.gd、UI/views/LearnListView.gd、NpcShopView.gd、ShopView.gd（扣费）；false = 没扣成
func SpendCurrency(_key: String, _amount: int) -> bool:
	return false


# 调用点：Battle/BattleService.gd（胜场/总场统计）
func AddStat(_key: String, _amount: int = 1) -> void:
	pass


# 用途：统计表；空字典 = 没有统计
func Statistics() -> Dictionary:
	return {}


# 用途：玩家档案（名字/等级由 Profile 取）；空字典 = 没有档案
func Profile() -> Dictionary:
	return {}
