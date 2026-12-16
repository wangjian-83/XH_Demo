class_name Talent
extends RefCounted

# 天赋模型：一套天赋，内含 N 个天赋节点（列表） .
# 节点自带激活等级，同一等级的多个节点互为候选，玩家每档只能选一个 .
# 品质截断：节点配到哪一档，这套天赋就到哪一档（低 10 / 中 20 / 高 30） .

# 固定激活等级 .
const ACTIVATION_LEVELS := [1, 4, 7, 10, 13, 16, 20, 24, 28, 30]

# ID .
var Id := ""
# 名称 .
var Name := ""
# 描述 .
var Desc := ""
# 节点列表 .
var Nodes: Array[TalentNode] = []


# 某一激活等级上的所有节点（该档候选） .
func NodesAtLevel(level: int) -> Array[TalentNode]:
	# 匹配的节点列表 .
	var _result: Array[TalentNode] = []
	# 遍历全部节点 .
	for _node in Nodes:
		if _node.Level == level:
			_result.append(_node)
	return _result


# 已配置的最高激活等级（这套天赋的截断档） .
func MaxLevel() -> int:
	# 最高激活等级 .
	var _max := 0
	# 遍历全部节点 .
	for _node in Nodes:
		_max = maxi(_max, _node.Level)
	return _max


# 品质（稀有度）对应的天赋最高激活等级：白/绿 10，蓝/紫 20，橙及以上 30 .
static func QualityLevelCap(quality: int) -> int:
	if quality <= 2:
		return 10
	if quality <= 4:
		return 20
	return 30
