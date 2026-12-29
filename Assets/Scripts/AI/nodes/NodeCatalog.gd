extends RefCounted

# 节点注册表：框架条件 + 业务条件两张表。解释器只查表派发，不认识任何具体条件。
# 框架条件（比较算子）在 paramSchema.json；业务条件在 businessConditions.json，
# 属于这个游戏自己的世界判断（在雨中 / 靠近主角 …），每个都是图里的一个独立节点类型。

const CONDITION_DIR := "res://Assets/Scripts/AI/nodes/conditions/"
# 业务条件目录 .
const BUSINESS_DIR := "res://Assets/Scripts/AI/nodes/business/"

# 框架条件（算子）：check id → 实现文件。别名 true/false/never 指向 always。
const CONDITION_SCRIPTS := {
	"gt": "Gt.gd",
	"gte": "Gte.gd",
	"lt": "Lt.gd",
	"lte": "Lte.gd",
	"eq": "Eq.gd",
	"neq": "Neq.gd",
	# 存在判断与 always 别名映射
	"exists": "Exists.gd",
	"always": "Always.gd",
	"true": "Always.gd",
	"false": "AlwaysNot.gd",
	"never": "AlwaysNot.gd",
}

# 业务条件：节点类型 id → 实现文件。它们不是 check，是图里独立的节点类型。
const BUSINESS_SCRIPTS := {
	"actorNear": "ActorNear.gd",
	"actorFar": "ActorFar.gd",
	"chaseFar": "ChaseFar.gd",
	"enemyNear": "EnemyNear.gd",
	"inRain": "InRain.gd",
	"rainFar": "RainFar.gd",
	"perchNear": "PerchNear.gd",
	# 栖息与位置类业务条件, 包括家 / 点位 / 昼夜 / NPC 附近
	"perched": "Perched.gd",
	"airborne": "Airborne.gd",
	"homeNear": "HomeNear.gd",
	"pointNear": "PointNear.gd",
	# 地点库: 靠近某类地点
	"placeNear": "PlaceNear.gd",
	"isDay": "IsDay.gd",
	"isNight": "IsNight.gd",
	"npcNear": "NpcNear.gd",
	"npcAngryNear": "NpcAngryNear.gd",
	# 可破坏物 / 对话 / 敌人类型 / 随机概率等业务条件
	"propNear": "PropNear.gd",
	"dialogueActive": "DialogueActive.gd",
	"enemyTypeBoss": "EnemyTypeBoss.gd",
	"randomChance": "RandomChance.gd",
	"enemyTypeRanged": "EnemyTypeRanged.gd",
	"enemyTypeHealer": "EnemyTypeHealer.gd",
	# 关系库: 附近有满足关系阈值的人
	"relationNear": "RelationNear.gd",
	# 当前动作是否已完成（普通流程推进用）
	"actionDone": "ActionDone.gd",
}

# 框架条件实例缓存 .
static var conditions: Dictionary = {}
# 业务条件实例缓存 .
static var businessNodes: Dictionary = {}


# 按 id 取框架条件 .
static func Condition(id: String) -> RefCounted:
	# 按 id 查实现文件名, 没有注册时返回 null
	var _fileName := str(CONDITION_SCRIPTS.get(id, ""))
	if _fileName.is_empty():
		return null
	if not conditions.has(id):
		# 首次使用时加载脚本并创建实例, 缓存到 conditions
		var _script: GDScript = load(CONDITION_DIR + _fileName)
		if _script == null:
			return null
		conditions[id] = _script.new()
	return conditions[id]


# 业务条件节点：按节点类型 id 取实现；不是业务节点返回 null。
static func Business(id: String) -> RefCounted:
	# 按 id 查业务条件文件名, 没有注册时返回 null
	var _fileName := str(BUSINESS_SCRIPTS.get(id, ""))
	if _fileName.is_empty():
		return null
	if not businessNodes.has(id):
		# 首次使用时加载脚本并创建实例, 缓存到 businessNodes
		var _script: GDScript = load(BUSINESS_DIR + _fileName)
		if _script == null:
			return null
		businessNodes[id] = _script.new()
	return businessNodes[id]


# 取全部框架条件 id .
static func ConditionIds() -> Array:
	return CONDITION_SCRIPTS.keys()


# 取全部业务条件 id .
static func BusinessIds() -> Array:
	return BUSINESS_SCRIPTS.keys()
