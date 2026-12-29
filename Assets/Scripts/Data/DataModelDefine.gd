class_name DataModelDefine
extends RefCounted

# 数据模型常量：背包格数，方块尺寸，堆叠上限，物品分类与必需内容表。

const BAG_COUNT := 8
# 每行格子数 .
const BAG_COLS := 9
# 每包行数 .
const BAG_ROWS := 5
# 一个包的格子数 .
const BAG_SIZE := BAG_COLS * BAG_ROWS
# 全部背包格子总数 .
const BAG_TOTAL := BAG_COUNT * BAG_SIZE
# 方块每行格数 .
const CUBE_COLS := 3
# 方块行数 .
const CUBE_ROWS := 4
# 方块格子总数 .
const CUBE_SIZE := 12
# 单格堆叠上限 .
const MAX_STACK := 99
# 溢出背包最大堆叠条数 , 防单玩家存档突破 256KB .
const OVERFLOW_MAX_STACKS := 50
# 物品分类列表 .
const CATEGORIES := [
	"character", "equipment", "skill", "artifact", "talent", "heart",
	"material", "consumable", "rune", "blueprint",
]
# 分类显示名 .
const CATEGORY_NAMES := {
	# 角色，装备，技能，法器和天赋等分类名称 .
	"character": "角色",
	"equipment": "装备",
	"skill": "技能",
	"artifact": "法器",
	"talent": "天赋",
	"heart": "心法",
	# 材料，消耗品，符文和图纸分类名称 .
	"material": "材料",
	"consumable": "消耗品",
	"rune": "符文",
	"blueprint": "图纸",
}
# 货币显示名（与数据编辑器商店/传授表的货币枚举保持一致）。
const CURRENCY_NAMES := {
	"gold": "金币",
	"feather": "羽毛",
	"shard": "碎片",
}
# 物品子类型显示名（背包详情的「类型」行用），与数据编辑器物品表的枚举保持一致。
const EQUIP_TYPE_NAMES := {
	"weapon": "武器", "armor": "护甲", "accessory": "饰品",
}
# 材料子类型显示名 .
const MATERIAL_TYPE_NAMES := {
	"ore": "矿石", "herb": "草药", "cloth": "布料", "leather": "皮革", "wood": "木材",
	"gem": "宝石", "thread": "线材", "powder": "粉末", "parts": "零件",
	"container": "容器", "stone": "石料", "other": "其他",
}
# 符文字类型显示名 .
const RUNE_TYPE_NAMES := {
	"thunder": "雷符", "wind": "风符", "poison": "毒雾符", "fire": "火攻符",
	"frost": "霜寒符", "stun": "眩晕符", "other": "其他",
}
# 战斗道具子类型显示名 .
const BATTLE_ITEM_TYPE_NAMES := {
	"medicine": "药品", "weapon": "武器暗器", "rune": "符文",
}

# 必需内容表清单 .
const REQUIRED_TABLES := [
	"items", "heroes", "skills", "statuses", "enemies", "artifacts", "talents", "talentTrees", "talentNodes",
	# 角色，技能，地图与制作相关必需表 .
	"heartMethods", "affixes", "enchantRecipes", "maps", "loot",
	"graphMaps", "nodeTypes", "scenes",
	"craftDoors", "craftRecipes",
	# 各制作分类配方表 .
	"alchemyRecipes", "forgeRecipes", "tailorRecipes", "talismanRecipes", "synthRecipes",
	"equipBases",
	# 资源，宝箱与 NPC 相关必需表 .
	"resources", "chests",
	"npcShops", "npcTeach", "digLevels",
]
