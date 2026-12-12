extends RefCounted

## 钓鱼规则（纯计算，不碰节点、不发放物品）：咬钩后收线的判定与鱼种抽取。
## 面板只负责展示与交互；后续接物品/鱼篓系统时，调用方拿 roll_catch 的结果去发放。
## 概率口径（2026-12-02 首版）：上钩状态收线 70% 钓上，没过 = 脱钩；鱼种按权重抽。

## 上钩（咬钩窗口内）收线能真正钓上来的概率。
const CATCH_CHANCE := 0.7

## 鱼种与权重：权重越大越常见。名字即展示名，先做面板内会话鱼篓，后续再映射物品表。
const SPECIES := [
	{"name": "鲫鱼", "weight": 40},
	{"name": "草鱼", "weight": 25},
	{"name": "鲤鱼", "weight": 20},
	{"name": "青鱼", "weight": 10},
	{"name": "金鲤", "weight": 5},
]


## 掷一次收线结果：返回空串 = 脱钩；否则返回鱼名（放哪由调用方决定）。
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
