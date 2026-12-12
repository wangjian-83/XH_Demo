class_name MetaModelDefine
extends RefCounted



const EQUIP_SLOTS := [
	"weapon", "weaponOff", "helmet", "shoulderL", "shoulderR", "armor",
	"gloveL", "gloveR", "belt", "legs", "boots",
	"necklace", "ring", "bracelet",
]


const SLOT_EQUIP_TYPE := {
	"weapon": "weapon",
	"weaponOff": "weapon",
	"helmet": "armor",
	"shoulderL": "armor",
	"shoulderR": "armor",
	"armor": "armor",
	"gloveL": "armor",
	"gloveR": "armor",
	"belt": "armor",
	"legs": "armor",
	"boots": "armor",
	"necklace": "accessory",
	"ring": "accessory",
	"bracelet": "accessory",
}



static func EquipTypeForSlot(slot: String) -> String:
	return str(SLOT_EQUIP_TYPE.get(slot.strip_edges(), ""))



const SLOT_NAMES := {
	"weapon": "主手武器",
	"weaponOff": "副手武器",
	"helmet": "头盔",
	"shoulderL": "左肩甲",
	"shoulderR": "右肩甲",
	"armor": "胸甲",
	"gloveL": "左手套",
	"gloveR": "右手套",
	"belt": "腰带",
	"legs": "裤子",
	"boots": "靴子",
	"necklace": "项链",
	"ring": "戒指",
	"bracelet": "手镯",
}
