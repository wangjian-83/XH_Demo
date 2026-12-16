# 养成模型常量 , 定义装备槽列表，槽位到装备类型映射与槽位显示名 .
class_name MetaModelDefine
extends RefCounted



# 全身可穿戴装备槽 , 顺序即界面展示顺序 .
const EQUIP_SLOTS := [
	"weapon", "weaponOff", "helmet", "shoulderL", "shoulderR", "armor",
	"gloveL", "gloveR", "belt", "legs", "boots",
	"necklace", "ring", "bracelet",
]


# 装备槽到基础装备类型的映射 .
const SLOT_EQUIP_TYPE := {
	"weapon": "weapon",
	"weaponOff": "weapon",
	"helmet": "armor",
	"shoulderL": "armor",
	"shoulderR": "armor",
	"armor": "armor",
	"gloveL": "armor",
	# 防具槽位都映射到 armor 类型 .
	"gloveR": "armor",
	"belt": "armor",
	"legs": "armor",
	"boots": "armor",
	"necklace": "accessory",
	"ring": "accessory",
	"bracelet": "accessory",
}



# 取槽位对应的装备类型 , 未知槽位返回空 .
static func EquipTypeForSlot(slot: String) -> String:
	return str(SLOT_EQUIP_TYPE.get(slot.strip_edges(), ""))



# 装备槽到中文显示名 .
const SLOT_NAMES := {
	"weapon": "主手武器",
	"weaponOff": "副手武器",
	"helmet": "头盔",
	"shoulderL": "左肩甲",
	"shoulderR": "右肩甲",
	"armor": "胸甲",
	# 防具与饰品槽位的中文显示名 .
	"gloveL": "左手套",
	"gloveR": "右手套",
	"belt": "腰带",
	"legs": "裤子",
	"boots": "靴子",
	"necklace": "项链",
	"ring": "戒指",
	"bracelet": "手镯",
}
