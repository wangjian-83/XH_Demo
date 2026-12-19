class_name AdventureModelDefine
extends RefCounted

# 冒险地图模型定义,地形编号与词表,景物/建筑/资源关键字分组,归属显示名 .
# 草地地形编号 .
const GRASS := 0
# 泥土地形编号 .
const DIRT := 1
# 森林地形编号 .
const FOREST := 2
# 水域地形编号 .
const WATER := 3
# 山岩地形编号 .
const ROCK := 4
# 土路地形编号 .
const ROAD := 5
# 砖石路地形编号 .
const CITY_ROAD := 6
# 石阶地形编号 .
const MOUNTAIN_STAIRS := 7
# 石板地地形编号 .
const TOWN_PLAZA := 8
# 石桥地形编号 .
const BRIDGE := 9
# 废墟地形编号 .
const RUIN := 10
# 熔岩地形编号 .
const LAVA := 11

# 每种地形编号对应的中文显示名 .
const TERRAIN_NAMES := ["草地", "泥土", "森林", "水域", "山岩", "土路", "砖石路", "石阶", "石板地", "石桥", "废墟", "熔岩"]
# 地图物件类型对应的中文显示名 .
const OBJECT_NAMES := {
	"town": "城堡",
	"mine": "矿场",
	"resource": "资源",
	# 只作类型统称,具体怪名由 enemyId 查敌人表得出,查不到才落到这个名字 .
	"monster": "怪物",
	"chest": "宝箱",
	"mountain": "山脉",
	"rock": "岩石",
	"npc": "人物",
	"cave": "洞",
}
# 怪物物件的扩展字段,生成器只负责原样带上,执行器和队伍账本各取所需 .
const MONSTER_META_KEYS := ["teamId", "teamKind", "targetKind", "targetId", "engageMode", "sightRadius"]


# 把 row 里的怪物扩展字段复制到 target,空值忽略 .
static func CopyMonsterMeta(target: Dictionary, row: Dictionary) -> void:
	# 逐个扩展字段从 row 取值,空串跳过 .
	for _key in MONSTER_META_KEYS:
		# 取出当前字段的文本并去掉首尾空白 .
		var _value := str(row.get(_key, "")).strip_edges()
		if not _value.is_empty():
			target[_key] = _value
	if bool(row.get("teamLeader", false)):
		target["teamLeader"] = true
# 地图可摆放的景物与建筑列表,每项含键名/显示名/是否挡路/摆放数量 .
const PROPS := [
	{"key": "treePineLarge", "name": "古松", "block": true, "count": 3},
	{"key": "treePine", "name": "松树", "block": true, "count": 3},
	# 树木类道具,block 表示挡路,count 表示摆放数量 .
	{"key": "treePineSmall", "name": "小松", "block": true, "count": 3},
	{"key": "treeWillow", "name": "垂柳", "block": true, "count": 2},
	{"key": "treeGreen", "name": "绿树", "block": true, "count": 3},
	{"key": "treePink", "name": "花树", "block": true, "count": 2},
	{"key": "treeYellow", "name": "黄叶树", "block": true, "count": 2},
	{"key": "treeAutumn", "name": "秋树", "block": true, "count": 2},
	{"key": "bushClump", "name": "灌木", "block": false, "count": 3},
	{"key": "bushCluster", "name": "灌木丛", "block": false, "count": 3},
	{"key": "shrubs", "name": "矮灌木", "block": false, "count": 3},
	# 建筑类道具,block 表示挡路,count 表示摆放数量 .
	{"key": "inn", "name": "客栈", "block": true, "count": 2},
	{"key": "pavilion", "name": "茅亭", "block": true, "count": 2},
	{"key": "cottage", "name": "茅屋", "block": true, "count": 2},
	{"key": "temple", "name": "庙宇", "block": true, "count": 2},
	{"key": "watchtower", "name": "瞭望塔", "block": true, "count": 2},
	{"key": "tower", "name": "楼阁", "block": true, "count": 2},
	{"key": "rockery", "name": "假山", "block": true, "count": 4},
	{"key": "rockFormation", "name": "石阵", "block": true, "count": 5},
	{"key": "rocksA", "name": "山石", "block": true, "count": 6},
	# 石丛与火堆和草堆等点景物道具 .
	{"key": "bushRock", "name": "石丛", "block": true, "count": 3},
	{"key": "bonfire", "name": "火堆", "block": false, "count": 1},
	{"key": "haystack", "name": "草堆", "block": false, "count": 1},
]

# 可放在水里的石头道具键列表 .
const WATER_ROCKS := ["rocksA", "rockFormation", "rockery"]
# 水中石头的显示名对照表 .
const WATER_ROCK_NAMES := {"rocksA": "水中山石", "rockFormation": "水中石阵", "rockery": "水中假山"}

# 城镇里可摆放的建筑道具键列表 .
const CITY_BUILDINGS := ["cottage", "inn", "pavilion", "tower", "watchtower", "temple"]
# 所有树木类道具键列表 .
const TREE_PROPS := [
	"treePineLarge", "treePine", "treePineSmall", "treeWillow",
	"treeGreen", "treePink", "treeYellow", "treeAutumn",
]
# 建筑和城镇装饰的显示名对照表 .
const CITY_BUILDING_NAMES := {
	"cottage": "茅屋", "inn": "客栈", "pavilion": "茅亭", "tower": "楼阁",
	"watchtower": "瞭望塔", "temple": "庙宇", "paifang": "牌坊",
	"lantern": "石灯", "shrine": "石龛",
}
# 水边建筑道具键列表,当前为空表示没有 .
const WATER_BUILDING_KEYS: Array = []

# 矿场可产出的资源键列表 .
const MINE_RESOURCES := ["gold", "sawmill", "ore", "crystal"]
# 资源键对应的中文显示名 .
const RESOURCE_NAMES := {
	"gold": "金币",
	"sawmill": "木材",
	"ore": "矿石",
	"crystal": "水晶",
	"herb": "草药",
}
# 归属键对应的中文显示名,空键表示中立 .
const OWNER_NAMES := {
	"blue": "蓝方",
	"red": "红方",
	"": "中立",
}

# 这几种石头道具的立绘比底座大,按立绘可见轮廓把它们盖住的格子也标成不可走 .
const ROCK_FOOTPRINT_PROPS := ["rockery", "rockFormation", "rocksA", "bushRock"]
# 房子,立绘比底座偏后上,按立绘实际盖住的格子封路,不再只封锚点格 .
const BUILDING_PROPS := ["cottage", "inn", "pavilion", "temple", "tower"]
# 城门,牌坊整格可走 .
const GATE_PASSABLE_PROPS := ["paifang"]
# 建筑立绘放大系数,房子/城门件/城镇主楼/矿洞统一按这一档整体放大,原比例相对格子太小 .
const BUILDING_ART_SCALE := 1.4
# 会按建筑放大系数缩放立绘的道具键列表 .
const BUILDING_ART_PROPS := [
	"cottage", "inn", "pavilion", "tower", "watchtower", "temple", "paifang", "shrine",
]
# 瞭望塔门缝,两座塔基夹角上那一步斜走,锚点格与这格永远留成可走 .
const WATCHTOWER_PASSAGE := Vector2i(-1, -1)
# 各道具立绘的高度表,按道具键查对应数值 .
const PROP_HEIGHTS := {
	"treePineLarge": 300.0, "treePine": 250.0, "treePineSmall": 180.0,
	"treeWillow": 260.0, "treeGreen": 240.0, "treePink": 230.0,
	"treeYellow": 240.0, "treeAutumn": 250.0,
	"bushClump": 110.0, "bushCluster": 100.0, "shrubs": 90.0,
	"inn": 320.0, "pavilion": 280.0, "cottage": 260.0, "paifang": 300.0,
	"temple": 240.0, "shrine": 130.0,
	"watchtower": 340.0, "tower": 360.0,
	# 石头和灯具等小件的高度值 .
	"rockery": 180.0, "rockFormation": 200.0, "rocksA": 160.0, "bushRock": 130.0,
	"lantern": 110.0, "streetLamp": 140.0, "bonfire": 90.0, "haystack": 110.0,
}

# 鸟飞行轨迹形状的显示名对照表 .
const BIRD_SHAPE_NAMES := {
	"straight": "直飞",
	"longArc": "长弧",
	"shortArc": "短弧",
	"sCurve": "S形",
	"doubleBend": "双弯",
	# 转弯/跳跃/盘旋类轨迹的显示名 .
	"swoop": "大弯掠过",
	"hop": "短跳",
	"loopSmall": "小水滴环",
	"loopBig": "大椭圆环",
	"spiral": "收小盘旋",
}
# 角色追鸟时鸟的反应方式显示名,共四档 .
const BIRD_CHASE_NAMES := {
	"flee": "逃离",
	"fleeFast": "加速逃离",
	"repeat": "重复",
	"vanish": "消失",
}
