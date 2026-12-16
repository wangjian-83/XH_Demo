extends RefCounted

# 钓鱼规则 , 纯计算 , 不操作节点也不发放物品 , 负责收线判定和鱼种抽取 .

# 上钩窗口内收线成功钓到鱼的概率 .
const CATCH_CHANCE := 0.7

# 鱼种与权重 , 权重越大越常见 .
const SPECIES := [
	{"name": "鲫鱼", "weight": 40},
	{"name": "草鱼", "weight": 25},
	{"name": "鲤鱼", "weight": 20},
	{"name": "青鱼", "weight": 10},
	{"name": "金鲤", "weight": 5},
]


# 掷一次收线结果 , 空字符串表示脱钩 .
static func RollCatch() -> String:
	if randf() > CATCH_CHANCE:
		return ""
	# 鱼种权重总和 .
	var _total := 0
	# 累加全部鱼种权重 .
	for _entry in SPECIES:
		_total += int(_entry["weight"])
	# 随机抽取的权重落点 .
	var _roll := randi_range(0, _total - 1)
	# 按顺序扣除权重定位鱼种 .
	for _entry in SPECIES:
		_roll -= int(_entry["weight"])
		if _roll < 0:
			return String(_entry["name"])
	return String(SPECIES[0]["name"])
