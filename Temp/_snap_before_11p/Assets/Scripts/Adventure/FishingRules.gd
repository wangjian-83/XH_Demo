extends RefCounted

# 钓鱼规则（纯计算，不碰节点,不发放物品）,咬钩后收线的判定与鱼种抽取 .

# 上钩（咬钩窗口内）收线能真正钓上来的概率 .
const CATCH_CHANCE := 0.7

# 鱼种与权重,权重越大越常见 .
const SPECIES := [
	{"name": "鲫鱼", "weight": 40},
	{"name": "草鱼", "weight": 25},
	{"name": "鲤鱼", "weight": 20},
	{"name": "青鱼", "weight": 10},
	{"name": "金鲤", "weight": 5},
]


# 掷一次收线结果,返回空串 = 脱钩 .
static func RollCatch() -> String:
	if randf() > CATCH_CHANCE:
		return ""
	var _total := 0
	for _entry in SPECIES:
		_total += int(_entry["weight"])
	var _roll := randi_range(0, _total - 1)
	for _entry in SPECIES:
		_roll -= int(_entry["weight"])
		if _roll < 0:
			return String(_entry["name"])
	return String(SPECIES[0]["name"])
