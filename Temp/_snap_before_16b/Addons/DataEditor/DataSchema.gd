@tool
extends RefCounted























const KIND_LIST := "list"
const KIND_DICT := "dict"
const KIND_SINGLE := "single"

const GROUPS := ["战斗与角色", "物品与养成", "掉落与地图", "场景与交互"]

const TABLES := [
	
	{
		"id": "combatRules",
		"label": "战斗规则",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/combatRules.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				],
			},
			{
				"title": "命中与闪避",
				"fields": [
					{"key": "baseHitRate", "label": "基础命中率", "type": "float"},
					{"key": "hitScale", "label": "命中差系数", "type": "float", "hint": "命中率 = 基础值 +（攻击方命中 - 防御方闪避）× 系数"},
					{"key": "minHitRate", "label": "命中率下限", "type": "float"},
					{"key": "maxHitRate", "label": "命中率上限", "type": "float"},
					{"key": "maxDodge", "label": "闪避率上限", "type": "float"},
				],
			},
			{
				"title": "格挡与防御",
				"fields": [
					{"key": "blockScale", "label": "格挡系数", "type": "float"},
					{"key": "maxBlockRate", "label": "格挡率上限", "type": "float"},
					{"key": "blockDamageMultiplier", "label": "格挡后伤害倍率", "type": "float"},
					{"key": "defenseMode", "label": "防御公式", "type": "enum", "options": [["Divide", "除法"], ["Subtract", "减法"]]},
					{"key": "defenseK", "label": "防御常数 K", "type": "float", "hint": "Divide：伤害 × K / (K + 防御)"},
				],
			},
			{
				"title": "暴击",
				"fields": [
					{"key": "baseCritMultiplier", "label": "基础暴击倍率", "type": "float"},
					{"key": "critScale", "label": "暴击率系数", "type": "float"},
					{"key": "minCritRate", "label": "暴击率下限", "type": "float"},
					{"key": "maxCritRate", "label": "暴击率上限", "type": "float"},
					{"key": "minCritMultiplier", "label": "暴击倍率下限", "type": "float"},
				],
			},
			{
				"title": "伤害与治疗",
				"fields": [
					{"key": "randomRange", "label": "伤害浮动 ±", "type": "float"},
					{"key": "healRandomRange", "label": "治疗浮动 ±", "type": "float"},
					{"key": "minDamage", "label": "最低伤害", "type": "float"},
					{"key": "minAbnormalChance", "label": "异常命中下限", "type": "float"},
					{"key": "maxAbnormalChance", "label": "异常命中上限", "type": "float"},
					{"key": "frightenedDamageBonus", "label": "恐惧伤害修正", "type": "float"},
				],
			},
			{
				"title": "每回合资源",
				"fields": [
					{"key": "mpPerRound", "label": "每回合回蓝", "type": "float"},
					{"key": "rpPerRound", "label": "每回合回怒", "type": "float"},
					{"key": "hpPerRound", "label": "每回合回血", "type": "float"},
					{"key": "maxRecoveryRate", "label": "最大恢复率", "type": "float"},
					{"key": "maxLifestealRate", "label": "最大吸血率", "type": "float"},
				],
			},
			{
				"title": "交锋链",
				"fields": [
					{"key": "maxCombo", "label": "最大连击段数", "type": "int"},
					{"key": "counterChance", "label": "反击概率", "type": "float"},
					{"key": "comboChanceBase", "label": "连击基础概率", "type": "float"},
					{"key": "comboChanceStep", "label": "连击递减步长", "type": "float"},
					{"key": "comboChanceMin", "label": "连击概率下限", "type": "float"},
					{"key": "reactChance", "label": "反应概率", "type": "float"},
					{"key": "comboMinRatio", "label": "连击最小伤害比例", "type": "float"},
				],
			},
			{
				"title": "经验",
				"fields": [
					{"key": "expEnemyBase", "label": "每敌基础经验", "type": "float", "hint": "每只敌人给的经验底值"},
					{"key": "expEnemyLevel", "label": "每级敌人经验", "type": "float", "hint": "敌人每高 1 级增加的底值"},
					{"key": "expLevelDiffStep", "label": "等级差系数", "type": "float", "hint": "敌人等级每高于英雄 1 级，经验 ×(1+该值)"},
					{"key": "expLevelDiffMin", "label": "等级差系数下限", "type": "float", "hint": "敌人等级远低于英雄时的最低倍率，保证有经验"},
					{"key": "expLevelDiffMax", "label": "等级差系数上限", "type": "float"},
					{"key": "expBaseShare", "label": "基础奖励占比", "type": "float", "hint": "0~1：先给每人一份基础经验，剩余进公共池按出力分配"},
				],
			},
			{
				"title": "掉落",
				"fields": [
					{"key": "eliteEquipDropChance", "label": "精英装备掉落率", "type": "float", "hint": "0~1：玩家击败精英时，身上每件已穿戴装备掉进玩家装备库的概率"},
				],
			},
		],
	},
	{
		"id": "heroes",
		"label": "角色",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/heroes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "heroNew",
		"newName": "新角色",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "title", "label": "称号", "type": "string"},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image"},
					{"key": "sizeW", "label": "占地宽", "type": "int", "default": 1, "hint": "横向占几格"},
					{"key": "sizeH", "label": "占地深", "type": "int", "default": 1, "hint": "纵深占几格"},
					{"key": "ai", "label": "AI 模板", "type": "aiGraph", "hint": "留空使用通用默认 AI；列表来自 Assets/Config/ai 的 JSON"},
					{"key": "role", "label": "AI 角色分类", "type": "string", "hint": "留空使用通用 AI；填写后优先查 role_<分类> 行为图"},
					{"key": "rarity", "label": "稀有度", "type": "int", "default": 1},
					{"key": "level", "label": "等级", "type": "int", "default": 1, "hint": "怪物/敌人用的等级；玩家角色可留 1"},
					{"key": "isBoss", "label": "首领", "type": "bool", "default": false},
				],
			},
			{
				"title": "掉落",
				"fields": [
					{"key": "loot", "label": "掉落列表", "type": "structList", "itemLabel": "掉落",
						"fields": [
							{"key": "id", "label": "物品", "type": "ref", "ref": "items", "allowEmpty": false},
							{"key": "weight", "label": "权重", "type": "int", "default": 10, "min": 1, "max": 9999},
						],
						"hint": "被打死后掉落什么：每条选物品 + 权重。玩家角色留空。"},
				],
			},
			{
				"title": "基础属性",
				"fields": [
					{"key": "strengthMultiplier", "label": "强度系数", "type": "float", "default": 1.0,
						"hint": "玩家英雄基础属性倍率；1.0 = 原始，1.25 = 提高 25%"},
					{"key": "stats", "label": "属性", "type": "numMap", "hint": "atk / max_hp / def / speed / crit / dodge / crit_damage / max_mp"},
				],
			},
			{
				"title": "移动",
				"fields": [
					{"key": "locomotion", "label": "移动模型", "type": "struct",
						"fields": [
							{"key": "modes", "label": "可用方式", "type": "stringList",
								"hint": "ground / water / air / underground，逗号分隔"},
							{"key": "active", "label": "当前方式", "type": "enum", "default": "ground",
								"options": [["ground", "地面"], ["water", "水面"], ["air", "空中"], ["underground", "地下"]]},
							{"key": "default", "label": "默认档", "type": "enum", "default": "walk",
								"options": [["walk", "走"], ["run", "跑"], ["sneak", "潜行"], ["swim", "游"], ["fly", "飞"], ["burrow", "钻地"]]},
							{"key": "tiers", "label": "地面档参数", "type": "tiers",
								"hint": "每档：速度（像素/秒）+ 姿态标签；留空全用缺省"},
							{"key": "water", "label": "水面参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["swim", "游"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
							{"key": "air", "label": "空中参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["fly", "飞"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
							{"key": "underground", "label": "地下参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["burrow", "钻地"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
						],
						"hint": "只写要改的部分；全空 = 地面走路 300 像素/秒（与旧行为一致）"},
				],
			},
			{
				"title": "技能",
				"fields": [
					{"key": "skills", "label": "技能列表", "type": "refList", "ref": "skills"},
					{"key": "counterSkillId", "label": "反击技能", "type": "ref", "ref": "skills",
						"hint": "受击反击时释放的技能；留空用普攻。可选任意技能（攻击/防御/治疗），反击只能作用原攻击者或自身"},
				],
			},
			{
				"title": "天赋",
				"fields": [
					{"key": "talentId", "label": "天赋", "type": "ref", "ref": "talentTrees",
						"hint": "每个角色只能选一个天赋；下拉可按 id / 名称筛选"},
				],
			},
		],
	},
	{
		"id": "talentTrees",
		"label": "天赋",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/talentTrees.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"autoId": true,
		"nameKey": "name",
		"idPrefix": "talentTreeNew",
		"newName": "新天赋",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "节点",
				"fields": [
					{"key": "nodes", "label": "天赋节点", "type": "talentGrid", "ref": "talentNodes",
						"refKey": "id",
						"levels": [1, 4, 7, 10, 13, 16, 20, 24, 28, 30],
						"hint": "每行一个激活等级，一行最多 5 个节点；点选节点后按右侧 X 删除"},
				],
			},
		],
	},
	{
		"id": "talentNodes",
		"label": "天赋节点",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/talentNodes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		"newName": "新节点",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id",
						"hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "加成",
				"fields": [
					{"key": "bonuses", "label": "加成列表", "type": "structList", "itemLabel": "加成",
						"hint": "每条选属性或技能：属性=属性下拉+数值；技能=技能下拉+技能等级",
						"fields": [
							{"key": "type", "label": "类型", "type": "enum", "default": "attr",
								"inline": true, "compact": true, "inlineMinWidth": 70,
								"options": [["attr", "属性"], ["skill", "技能"]]},
							{"key": "key", "label": "属性", "type": "enum", "default": "atk",
								"inline": true, "compact": true, "inlineMinWidth": 100,
								"visibleIf": {"key": "type", "in": ["attr"]},
								"options": [
									["atk", "攻击"], ["atkPct", "攻击%"],
									["maxHp", "生命"], ["maxHpPct", "生命%"],
									["maxMp", "法力"],
									["def", "防御"], ["defPct", "防御%"],
									["speed", "速度"], ["speedPct", "速度%"],
									["crit", "暴击"], ["dodge", "闪避"], ["critDamage", "暴伤"],
									["thorns", "反伤"], ["skillDamage", "技能伤害"],
								]},
							{"key": "value", "label": "数值", "type": "float", "default": 0.0,
								"inline": true, "compact": true, "inlineMinWidth": 60,
								"visibleIf": {"key": "type", "in": ["attr"]},
								"hint": "带 % 的属性填比例，0.12 = 12%；其余填点数"},
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills",
								"inline": true, "compact": true, "inlineMinWidth": 110,
								"allowEmpty": false, "visibleIf": {"key": "type", "in": ["skill"]}},
							{"key": "level", "label": "等级", "type": "int", "default": 1,
								"inline": true, "compact": true, "inlineMinWidth": 56,
								"visibleIf": {"key": "type", "in": ["skill"]}},
						]},
				],
			},
		],
	},
	{
		"id": "skills",
		"label": "技能",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/skills.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		"idPrefix": "skillNew",
		"newName": "新技能",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "category", "label": "类别", "type": "enum", "options": [["basic", "普攻"], ["physical", "物理"], ["magic", "法术"]], "default": "physical"},
					{"key": "tags", "label": "标签", "type": "stringList", "hint": "英文逗号或中文逗号分隔，如 attack, flame"},
					{"key": "weight", "label": "权重", "type": "int", "default": 100},
				],
			},
			{
				"title": "索敌",
				"fields": [
					{"key": "target", "label": "目标", "type": "enum", "options": [["enemy", "敌方"], ["ally", "友方"], ["self", "自身"], ["all", "全体"]], "default": "enemy"},
					{"key": "targetSide", "label": "目标阵营", "type": "enum", "options": [["enemy", "敌方"], ["ally", "友方"], ["self", "自身"], ["all", "全体"]], "default": "enemy"},
					{"key": "mode", "label": "选敌模式", "type": "enum", "default": "selectedUnit", "options": [
						["selectedUnit", "选中单位"],
						["samePosition", "同位置"],
						["enemySlot1", "敌方 1 号位"],
						["directFront", "正前方"],
						["highestAttack", "攻击最高"],
						["highestHp", "生命最高"],
						["lowestHp", "生命最低"],
						["enemySlotN", "敌方第 N 位"],
						["firstRow", "首排"],
						["secondRow", "第二排"],
						["thirdRow", "第三排"],
						["middleRow", "中间排"],
						["lastRow", "末排"],
						["firstColumn", "首列"],
						["secondColumn", "第二列"],
						["thirdColumn", "第三列"],
						["middleColumn", "中间列"],
						["lastColumn", "末列"],
						["self", "自身"],
					]},
					{"key": "targetMode", "label": "旧选敌字段", "type": "enum", "hint": "旧字段；有 mode 时以 mode 为准", "options": [["single", "单体"], ["allEnemies", "全体敌人"], ["randomEnemy", "随机敌人"], ["lowestHpEnemy", "最低血敌人"], ["lowestHpAlly", "最低血友方"]], "default": "single"},
					{"key": "shape", "label": "覆盖形状", "type": "enum", "default": "point", "options": [
						["point", "点"], ["row", "横排"], ["column", "竖列"], ["cross", "十字"], ["diagCross", "斜十字"],
						["diamond", "菱形"], ["circle", "圆形"], ["rect", "矩形"], ["random", "随机"], ["all", "全体"], ["chain", "连锁"],
					]},
					{"key": "targetSlot", "label": "攻击基点", "type": "int", "default": 0, "hint": "0 = 自动"},
					{"key": "aoeRadius", "label": "范围半径", "type": "int", "default": 0},
					{"key": "gridRange", "label": "格范围", "type": "int", "default": 1},
					{"key": "maxTargets", "label": "最大目标数", "type": "int", "default": 1},
					{"key": "minRange", "label": "最小射程", "type": "int", "default": 0},
					{"key": "maxRange", "label": "最大射程", "type": "int", "default": 9},
					{"key": "chainDecay", "label": "连锁衰减", "type": "float", "default": 1.0},
				],
			},
			{
				"title": "数值",
				"fields": [
					{"key": "power", "label": "攻击倍率", "type": "float", "default": 1.0},
					{"key": "flat", "label": "固定值", "type": "int", "default": 0},
					{"key": "cooldown", "label": "冷却回合", "type": "int", "default": 0},
				],
			},
			{
				"title": "效果与消耗",
				"fields": [
					{"key": "effects", "label": "效果列表", "type": "structList", "itemLabel": "效果",
						"fields": [
							{"key": "type", "label": "类型", "type": "enum", "default": "damage",
								"options": [["damage", "伤害"], ["trueDamage", "真实伤害"], ["heal", "治疗"], ["status", "附加状态"]]},
							{"key": "ratio", "label": "倍率", "type": "float", "default": 1.0,
								"visibleIf": {"key": "type", "in": ["damage", "trueDamage", "heal"]}},
							{"key": "flat", "label": "固定值", "type": "int", "default": 0,
								"visibleIf": {"key": "type", "in": ["damage", "trueDamage", "heal"]}},
							{"key": "status", "label": "状态名", "type": "string",
								"visibleIf": {"key": "type", "in": ["status"]}},
							{"key": "chance", "label": "触发几率", "type": "float", "default": 1.0,
								"visibleIf": {"key": "type", "in": ["status"]}},
							{"key": "duration", "label": "持续回合", "type": "int", "default": 1,
								"visibleIf": {"key": "type", "in": ["status"]}},
							{"key": "stacks", "label": "层数", "type": "int", "default": 1,
								"visibleIf": {"key": "type", "in": ["status"]}},
						],
						"hint": "伤害/真伤/治疗读倍率+固定值；附加状态读状态名+几率+回合+层数"},
					{"key": "costs", "label": "资源消耗", "type": "structList", "itemLabel": "消耗",
						"fields": [
							{"key": "resource", "label": "资源", "type": "enum", "default": "mp",
								"options": [["mp", "法力"], ["rp", "怒气"], ["hp", "生命"]]},
							{"key": "amount", "label": "数量", "type": "int", "default": 1, "min": 0},
						], "hint": "释放技能扣什么资源、扣多少"},
				],
			},
		],
	},
	{
		"id": "statuses",
		"label": "状态",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/statuses.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "statusNew",
		"newName": "新状态",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "持续与叠加",
				"fields": [
					{"key": "tick", "label": "每回合数值", "type": "float", "default": 0.0},
					{"key": "maxStacks", "label": "最大层数", "type": "int", "default": 1},
					{"key": "stackable", "label": "可叠加", "type": "bool", "default": false},
				],
			},
			{
				"title": "性质",
				"fields": [
					{"key": "harmful", "label": "负面状态", "type": "bool", "default": true},
					{"key": "speedDown", "label": "速度降低", "type": "float", "default": 0.0},
					
					{"key": "immuneAll", "label": "免疫全部效果（旧字段，未接运行时）", "type": "bool", "default": false,
						"legacy": true},
				],
			},
			{
				"title": "表现",
				"fields": [
					{"key": "visualBody", "label": "底色模式", "type": "enum", "default": "", "options": [
						["", "无"], ["petrify", "石化"], ["freeze", "冰冻"], ["frozen", "冻结"],
						["burn", "灼烧"], ["paralyze", "麻痹"], ["poison", "中毒"],
					]},
					{"key": "visualFx", "label": "动效层", "type": "stringList", "hint": "可叠加：flame / ember / arc / flash / jitter / bubble / shard"},
					{"key": "visualTint", "label": "主色", "type": "string", "hint": "#rrggbb，不填按模式默认"},
				],
			},
		],
	},
	{
		"id": "enemies",
		"label": "敌人",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/enemies.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"tagKey": "tag",
		"idPrefix": "teamNew",
		"newName": "新队伍",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "队伍",
				"fields": [
					{"key": "leader", "label": "队长", "type": "heroPick",
						"hint": "世界里显示的就是队长的立绘；队长必上阵，不占队员名额。点开下拉输入 id/tag/名称可定位"},
					{"key": "members", "label": "队员候选", "type": "heroPickList",
						"hint": "列表每行一个角色下拉；固定模式全上，随机模式按下面数量抽"},
					{"key": "memberMode", "label": "队员模式", "type": "enum",
						"options": [["fixed", "固定（候选全上）"], ["random", "随机（按数量抽）"]], "default": "fixed"},
					{"key": "memberRange", "label": "随机数量范围", "type": "intRange",
						"keys": ["memberMin", "memberMax"],
						"hint": "随机模式下每场从候选里抽的人数范围（不含队长）；只有选随机才显示"},
				],
			},
			{
				"title": "多播（暂留空）",
				"fields": [
					{"key": "waves", "label": "波次", "type": "json", "expect": "array", "minHeight": 90,
						"hidden": true,
						"hint": "打完一波立刻刷下一波，不离开战场；本轮先留空 [] 不实现（结构未定，表单暂不开放）"},
				],
			},
		],
	},
	{
		"id": "elites",
		"label": "精英",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/elites.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"tagKey": "tag",
		"idPrefix": "eliteNew",
		"newName": "新精英队",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "队伍",
				"fields": [
					{"key": "leader", "label": "队长", "type": "heroPick",
						"hint": "固定精英队的队长；世界里以队长立绘代表队伍"},
					{"key": "members", "label": "队员", "type": "heroPickList",
						"hint": "固定精英队的其他成员；每个成员都会刷到世界里"},
					{"key": "memberMode", "label": "成员模式", "type": "enum",
						"options": [["fixed", "固定（全员上阵）"], ["random", "随机（按数量抽）"]], "default": "fixed"},
					{"key": "memberRange", "label": "随机数量范围", "type": "intRange",
						"keys": ["memberMin", "memberMax"],
						"hint": "随机模式下每次刷出几人（队长必留，不含队长）"},
					{"key": "engageMode", "label": "交战", "type": "enum", "default": "passive",
						"options": [["passive", "被动（只打野怪/敌队）"], ["active", "主动（玩家或野怪，取近）"]],
						"hint": "被动不打玩家；主动会袭击靠近的玩家"},
					{"key": "respawnDays", "label": "刷新天数", "type": "int", "default": 0,
						"hint": "0 = 跟随地图模板默认；大于 0 覆盖"},
				],
			},
		],
	},
	{
		"id": "quests",
		"label": "任务",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/quests.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "string",
		"nameKey": "name",
		"idPrefix": "questNew",
		"newName": "新任务",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "description", "label": "描述", "type": "text"},
					{"key": "lootChanceMultiplier", "label": "任务物品爆率倍率", "type": "float", "default": 1.0,
						"hint": "只对 collect 目标物品的原概率相乘；1 = 不提升，2 = 2 倍，最高概率 100%"},
				],
			},
			{
				"title": "目标与奖励",
				"fields": [
					{"key": "objectives", "label": "任务目标", "type": "questObjectives",
						"hint": "目标下拉里输入 id / tag / 名称会跳到对应行，列表不过滤；↑↓ 调整，回车确认。"},
					{"key": "conditions", "label": "接取条件", "type": "questConditions",
						"hint": "等级/战斗力/声望填数值；角色、技能、心法、物品下拉可输入 id / tag / 名称跳转。"},
					{"key": "rewards", "label": "任务奖励", "type": "questRewards",
						"hint": "金币等数值奖励填数量；物品、角色、技能、天赋、心法下拉可跳转；每项可单独配爆率。"},
				],
			},
		],
	},

	
	{
		"id": "items",
		"label": "物品",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/items.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"newName": "新物品",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true, "hint": "游戏内显示的名字"},
					{"key": "category", "label": "类别", "type": "enum", "default": "character", "options": [
						["character", "角色"], ["equipment", "装备"], ["skill", "技能"],
						["artifact", "法器"], ["talent", "天赋"], ["heart", "心法"],
						["material", "材料"], ["consumable", "消耗品"], ["rune", "符文"],
						["blueprint", "图纸"],
					]},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "quality", "label": "品质", "type": "enum", "default": 1, "options": [
						[1, "白"], [2, "绿"], [3, "蓝"],
						[4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
					], "hint": "所有物品都有品质（颜色）：白绿蓝紫橙红金"},
					{"key": "price", "label": "价格", "type": "int", "default": 0,
						"hint": "基础价格（金币）；0 = 未定价，背包详情显示 —"},
					{"key": "equipType", "label": "装备类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["accessory", "饰品"], ["armor", "护甲"], ["weapon", "武器"],
					], "visibleIf": {"key": "category", "in": ["equipment"]},
						"hint": "硬规则由槽位决定：饰品=项链/戒指/手镯；主手/副手=武器系；其余=护甲。无槽位的粗胚才手动填"},
					{"key": "materialType", "label": "材料类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["ore", "矿石"], ["herb", "草药"], ["cloth", "布料"],
						["leather", "皮革"], ["wood", "木材"], ["gem", "宝石"], ["thread", "线材"],
						["powder", "粉末"], ["parts", "零件"], ["container", "容器"],
						["stone", "石料"], ["other", "其他"],
					], "visibleIf": {"key": "category", "in": ["material"]},
						"hint": "只在类别=材料时出现；合成盒按它填格"},
					{"key": "runeType", "label": "符文类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["thunder", "雷符"], ["wind", "风符"], ["poison", "毒雾符"],
						["fire", "火攻符"], ["frost", "霜寒符"], ["stun", "眩晕符"], ["other", "其他"],
					], "visibleIf": {"key": "category", "in": ["rune"]},
						"hint": "只在类别=符文时出现；合成盒按它填格"},
				],
			},
			{
				"title": "表现",
				"fields": [
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image"},
				],
			},
			{
				"title": "配置",
				"fields": [
					{"key": "stats", "label": "属性配置", "type": "numMap", "hint": "atk / max_hp / def / speed / crit / dodge / crit_damage"},
					{"key": "skills", "label": "技能配置", "type": "refLevelMap", "ref": "skills", "hint": "左边选技能，右边填等级；只显示技能数据"},
					{"key": "heartMethods", "label": "心法配置", "type": "refLevelMap", "ref": "heartMethods", "hint": "左边选心法，右边填等级"},
					{"key": "talents", "label": "天赋配置", "type": "refLevelMap", "ref": "talents", "hint": "左边选天赋，右边填等级"},
					{"key": "equipment", "label": "装备配置", "type": "refLevelMap", "ref": "items", "refFilter": {"category": "equipment"}, "hint": "只显示物品表里的装备类；右边填等级"},
				],
			},
			{
				"title": "战斗使用",
				"fields": [
					{"key": "battleItemType", "label": "战斗物品类型", "type": "enum", "default": "", "options": [
						["", "非战斗物品"], ["medicine", "药品"], ["weapon", "武器暗器"], ["rune", "符文"],
					]},
					{"key": "battleTarget", "label": "目标", "type": "enum", "default": "ally", "options": [
						["self", "自身"], ["ally", "友方"], ["enemy", "敌方"],
					], "visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleRange", "label": "释放距离", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleShape", "label": "覆盖形状", "type": "enum", "default": "point", "options": [
						["point", "点"], ["row", "横排"], ["column", "竖列"], ["cross", "十字"],
						["diagCross", "斜十字"], ["diamond", "菱形"], ["circle", "圆形"], ["rect", "矩形"],
					], "visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleRadius", "label": "范围半径", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleDamageRatio", "label": "伤害倍率", "type": "float", "default": 1.0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleDamageFlat", "label": "固定伤害", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleHeal", "label": "治疗量", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["medicine"]}},
					{"key": "battleMp", "label": "法力回复", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["medicine"]}},
					{"key": "battleStatus", "label": "附加状态", "type": "string", "default": "",
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleStatusRounds", "label": "状态回合", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleStatusStacks", "label": "状态层数", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleUse", "label": "旧战斗 JSON（兼容）", "type": "json", "expect": "object", "hidden": true,
						"hint": "仅旧存档/旧数据兼容；新物品一律用上面的结构化战斗字段，表单不再开放手写"},
				],
			},
			{
				"title": "发放",
				"fields": [
					{"key": "grant", "label": "发放内容", "type": "struct",
						"fields": [
							{"key": "type", "label": "类型", "type": "enum", "default": "",
								"options": [["", "（无）"], ["hero", "角色"], ["equipment", "装备"], ["skill", "技能"],
									["artifact", "法宝"], ["talent", "天赋"], ["heartMethod", "心法"],
									["buff", "增益"], ["reveal", "揭示"]]},
							{"key": "heroId", "label": "角色", "type": "ref", "ref": "heroes",
								"visibleIf": {"key": "type", "in": ["hero"]}},
							{"key": "slot", "label": "装备槽位", "type": "enum",
								"options": [["weapon", "主手武器"], ["weaponOff", "副手（盾/毒/符/暗器）"], ["helmet", "头盔"],
									["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
									["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
									["legs", "裤子"], ["boots", "靴子"],
									["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"]],
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							{"key": "skillIds", "label": "自带技能", "type": "stringList",
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							{"key": "affixPool", "label": "词条池", "type": "stringList",
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills",
								"visibleIf": {"key": "type", "in": ["skill"]}},
							{"key": "artifactId", "label": "法宝", "type": "ref", "ref": "artifacts",
								"visibleIf": {"key": "type", "in": ["artifact"]}},
							{"key": "talentId", "label": "天赋", "type": "ref", "ref": "talents",
								"visibleIf": {"key": "type", "in": ["talent"]}},
							{"key": "heartId", "label": "心法", "type": "ref", "ref": "heartMethods",
								"visibleIf": {"key": "type", "in": ["heartMethod"]}},
							{"key": "buffId", "label": "增益标识", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff", "reveal"]}},
							{"key": "name", "label": "增益名称", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff", "reveal"]}},
							{"key": "desc", "label": "增益描述", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff"]}},
							{"key": "icon", "label": "增益图标", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff"]}},
							{"key": "durationSeconds", "label": "持续秒数", "type": "float", "default": 60.0,
								"visibleIf": {"key": "type", "in": ["buff"]}},
							{"key": "mods", "label": "属性加成", "type": "floatMap",
								"visibleIf": {"key": "type", "in": ["buff"]}},
						],
						"hint": "按类型只显示相关项：装备=槽位+自带技能+词条池；增益=标识/名称/持续/属性加成"},
				],
			},
			{
				"title": "旧字段（隐藏）",
				"fields": [
					{"key": "displayName", "label": "旧显示名", "type": "string", "legacy": true},
					{"key": "categoryName", "label": "旧类别显示名", "type": "string", "legacy": true},
					{"key": "tier", "label": "阶", "type": "int", "default": 1, "legacy": true},
					{"key": "maxTier", "label": "最高阶", "type": "int", "default": 4, "legacy": true},
					{"key": "final", "label": "最终形态", "type": "bool", "default": false, "legacy": true},
					{"key": "mergeKey", "label": "合并键", "type": "string", "legacy": true},
					{"key": "mergeName", "label": "合并显示名", "type": "string", "legacy": true},
					{"key": "next", "label": "下一阶", "type": "ref", "ref": "items", "legacy": true},
				],
			},
		],
	},
	{
		"id": "artifacts",
		"label": "法器",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/artifacts.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "artifactNew",
		"newName": "新法器",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "rarity", "label": "稀有度", "type": "int", "default": 1},
				],
			},
			{
				"title": "效果",
				"fields": [
					{"key": "effect", "label": "效果", "type": "struct",
						"fields": [
							{"key": "type", "label": "类型", "type": "enum", "default": "skillDamage",
								"options": [["roundStartShield", "回合护盾"], ["roundStartDamage", "回合真伤"], ["skillDamage", "技能增伤"]]},
							{"key": "value", "label": "数值", "type": "float", "default": 0.0,
								"hint": "护盾/增伤是比例（0.12），真伤是点数（12）"},
						]},
				],
			},
		],
	},
	{
		"id": "talents",
		"label": "天赋词条",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/talents.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "talentNew",
		"newName": "新天赋",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "加成",
				"fields": [
					{"key": "mods", "label": "属性加成", "type": "numMap", "hint": "atk_pct / speed_pct / dodge / skill_damage"},
				],
			},
		],
	},
	{
		"id": "heartMethods",
		"label": "心法",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/heartMethods.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "heartNew",
		"newName": "新心法",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "maxNodes", "label": "节点上限", "type": "int", "default": 1},
					{"key": "skillTag", "label": "匹配技能标签", "type": "string"},
				],
			},
			{
				"title": "节点池",
				"fields": [
					{"key": "nodePool", "label": "节点池", "type": "structList", "itemLabel": "节点",
						"fields": [
							{"key": "effect", "label": "效果", "type": "enum", "default": "skillDamage",
								"options": [["skillDamage", "技能增伤"], ["crit", "暴击"], ["atkPct", "攻击%"],
									["maxHpPct", "生命%"], ["defPct", "防御%"], ["thorns", "反伤"]]},
							{"key": "tag", "label": "增伤标签", "type": "string",
								"visibleIf": {"key": "effect", "in": ["skillDamage"]},
								"hint": "如 flame / heal；只有技能增伤用"},
							{"key": "value", "label": "数值", "type": "float", "default": 0.0},
						]},
				],
			},
		],
	},
	{
		"id": "affixes",
		"label": "词条",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/affixes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "affixNew",
		"newName": "新词条",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "词条加成",
				"fields": [
					{"key": "mods", "label": "属性加成", "type": "numMap", "hint": "atk / max_hp / def / speed / crit / dodge / thorns"},
				],
			},
			{
				"title": "附魔用法（留空 = 散装词条）",
				"fields": [
					{"key": "slot", "label": "装备部位", "type": "enum", "default": "",
						"options": [["", "（无 · 散装词条）"], ["weapon", "主手武器"], ["weaponOff", "副手武器"], ["helmet", "头盔"],
							["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
							["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
							["legs", "裤子"], ["boots", "靴子"],
							["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"]]},
					{"key": "trigger", "label": "触发时机", "type": "enum", "default": "",
						"options": [["", "（无触发）"], ["attack", "攻击触发"], ["hit", "受击触发"]],
						"hint": "受击即反击；没有附加技能时不会触发，属性词条照常常驻"},
					{"key": "skills", "label": "附加技能", "type": "structList", "itemLabel": "技能", "rowLayout": true,
						"hint": "一行一条、可添加删除、按顺序释放；伤害/吸血/治疗/状态全由技能自己定义。没有技能时不触发，属性词条照常常驻。反击只能作用原攻击者或自身",
						"fields": [
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills", "allowEmpty": false},
							{"key": "chance", "label": "触发几率", "type": "float", "default": 0.3,
								"hint": "0~1，默认 0.3；每个命中目标对这条技能独立掷一次"},
						]},
				],
			},
		],
	},
	{
		"id": "equipBases",
		"label": "装备基础属性",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/equipBases.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新基础行",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true,
						"hint": "行标识，如「武器·白」"},
					{"key": "equipType", "label": "装备类型", "type": "enum", "default": "armor", "options": [
						["weapon", "武器"], ["armor", "护甲"], ["accessory", "饰品"],
					]},
					{"key": "quality", "label": "品级", "type": "enum", "default": 1, "options": [
						[1, "白"], [2, "绿"], [3, "蓝"], [4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
					]},
					{"key": "stats", "label": "基础属性", "type": "numMap",
						"hint": "自动生成装备用：atk / max_hp / def / speed / crit / dodge / thorns"},
				],
			},
		],
	},
	{
		"id": "enchantRecipes",
		"label": "附魔配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/enchantRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "recipeNew",
		"newName": "新配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "enchant"},
					{"key": "output", "label": "产出附魔（词条表）", "type": "ref", "ref": "affixes", "allowEmpty": false},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
			{
				"title": "消耗",
				"fields": [
					{"key": "cost", "label": "材料消耗", "type": "numMap", "hint": "如 enchant_dust: 3"},
				],
			},
		],
	},

	
	{
		"id": "craftDoors",
		"label": "制作门类",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/craftDoors.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "string",
		"nameKey": "name",
		"idPrefix": "doorNew",
		"newName": "新制作门类",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "稳定英文标识，配方和代码都按它认门类"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "table", "label": "配方表名", "type": "string", "default": "craftRecipes",
						"hint": "对应 data/<表名>.json；已有门类填自己的表，新门类填 craft_recipes 即可"},
					{"key": "order", "label": "排序", "type": "int", "default": 0,
						"hint": "页签顺序，小的在前"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
		],
	},
	{
		"id": "craftRecipes",
		"label": "通用配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/craftRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "recipeNew",
		"newName": "新通用配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors", "refKey": "id", "allowEmpty": false},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
					{"key": "landing", "label": "产出落点", "type": "enum", "default": "bag", "options": [
						["bag", "放进背包"], ["meta", "写进养成（心法/法宝）"],
						["capability", "开启本场能力"], ["equipment", "写进装备（附魔）"],
					]},
					{"key": "capability", "label": "本场能力", "type": "string",
						"hint": "landing=capability 时填 furnace / anvil / loom / altar / synthTable"},
				],
			},
		],
	},
	{
		"id": "alchemyRecipes",
		"label": "密炼配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/alchemyRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新密炼配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "alchemy"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		"id": "forgeRecipes",
		"label": "锻造配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/forgeRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新锻造配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "forge"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		"id": "tailorRecipes",
		"label": "裁缝配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/tailorRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新裁缝配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "tailor"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		"id": "talismanRecipes",
		"label": "符箓配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/talismanRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新符箓配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "talisman"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		"id": "synthRecipes",
		"label": "合成配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/synthRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新合成配方",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "synth"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "配方",
				"fields": [
					{"key": "outputMode", "label": "产物模式", "type": "enum", "default": "fixed", "options": [
						["fixed", "固定物品"], ["generated", "自动生成装备"],
					], "hint": "自动生成：只配名称基/槽位/词条池，品级按合成盒投入品质动态计算，属性与词条按品级自动匹配，不需要逐件配物品数据"},
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量", "visibleIf": {"key": "outputMode", "in": ["fixed"]}},
					{"key": "genName", "label": "名称基", "type": "string",
						"hint": "拼接用称呼：装备=前缀·名称基·后缀；非装备=直接用名称基",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					{"key": "genCategory", "label": "物品类型", "type": "enum", "default": "equipment", "options": [
						["equipment", "装备"], ["consumable", "消耗品"], ["material", "材料"], ["rune", "符文"],
					], "hint": "生成物的类型；只有装备需要装配位置与词条池，其余类型只用名称/图标（没有品级概念）",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					{"key": "genSlot", "label": "装备槽位", "type": "enum", "default": "armor", "options": [
						["weapon", "主手武器"], ["weaponOff", "副手（盾/毒/符/暗器）"], ["helmet", "头盔"],
						["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
						["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
						["legs", "裤子"], ["boots", "靴子"],
						["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"],
					], "hint": "装备类型由槽位硬性决定：饰品=项链/戒指/手镯；主手/副手=武器系；其余=护甲",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					{"key": "genTag", "label": "特殊标识", "type": "string",
						"hint": "特殊机制识别用（任务/对话/事件按它查数量与扣除，如 pass_exit）；非装备必填",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					{"key": "qualitySpread", "label": "品质浮动", "type": "int", "default": 2,
						"hint": "装备品级=投入品质平均值（四舍五入、封顶金）为上限，往下随机最多掉这么多档，且不低于投入物品最低品质",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					{"key": "genIcon", "label": "图标", "type": "icon",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					{"key": "genAffixPool", "label": "词条池", "type": "stringList",
						"hint": "留空=全部散装词条；词条名即属性倾向（锋锐=攻击、智慧=法伤…）；只对装备生效，带部位的附魔词条不进随机池",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "components", "label": "合成盒类型", "type": "craftComponents", "default": [],
						"hint": "每个类型格一条：类型（装备/材料/符文…）→ 子类（装备类型/材料类型/符文类型，按类型出现）+ 品质要求（0=不限，放入物品品质不得低于该档）+ 阈值。每格积分=该类型物品品质合计（白1…金7），越接近阈值单格成功率越高、超过快速衰减；总成功率=各格相加封顶100%，阈值为 0 时用下面配方级 qualityThreshold"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": true,
						"hint": "合成门图纸不需要学习，可留空"},
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功；合成盒类型配方不读这个值"},
					{"key": "failPenalty", "label": "失败惩罚额度", "type": "float", "default": 0.3,
						"hint": "合成盒合成失败时，投入物品按该比例随机删除（0.3=30%），其余退回背包；只对配了合成盒类型的配方生效"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例（合成盒类型配方改用失败惩罚额度）"},
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
					{"key": "landing", "label": "产出落点", "type": "enum", "default": "bag", "options": [
						["bag", "放进背包"], ["meta", "写进养成（心法/法宝）"],
						["capability", "开启本场能力"],
					]},
					{"key": "capability", "label": "本场能力", "type": "string",
						"hint": "landing=capability 时填 furnace / anvil / loom / altar / synthTable"},
					{"key": "qualityThreshold", "label": "品质点数阈值", "type": "int", "default": 0,
						"hint": "合成门：合成盒类型格没单独配 threshold 时的缺省阈值；旧固定材料配方按 Σ(品质×数量) 算。0=不启用，退回制作成功率"},
					{"key": "qualityBustPenalty", "label": "爆点衰减/点", "type": "float", "default": 0.35,
						"hint": "超过阈值的每 1 点扣多少成功率；0.35 表示超 1 点 65%、超 2 点 30%、超 3 点 0%"},
					{"key": "qualityMinChance", "label": "点数不足保底", "type": "float", "default": 0.05,
						"hint": "点数低于阈值时的最低成功率，随接近阈值线性升到 100%"},
					{"key": "affixPool", "label": "产物词条池", "type": "stringList", "default": [],
						"hint": "合成出的装备从该池随机抽词条（条数按品质：白0/绿蓝2/紫橙3/红4/金5）；逗号分隔；留空沿用物品定义 affix_pool"},
				],
			},
		],
	},

	
	{
		"id": "loot",
		"label": "掉落池",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/loot.json",
		"kind": KIND_DICT,
		"editor": "loot",
		"newKey": "newPool",
		"groups": [],
	},
	{
		"id": "dig",
		"label": "挖掘类型",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/digTypes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"idPrefix": "digNew",
		"newName": "新挖掘类型",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
		],
	},
	{
		"id": "digLevels",
		"label": "挖掘",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/digLevels.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"idPrefix": "digLevelNew",
		"newName": "新挖掘数据",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "type", "label": "类型", "type": "ref", "ref": "dig", "refKey": "tag",
						"allowEmpty": false,
						"hint": "引用「挖掘类型」表；下拉按该表 tag（tag 空则自动取名称）"},
					{"key": "quality", "label": "品级", "type": "enum", "default": 1,
						"options": [[1, "白"], [2, "绿"], [3, "蓝"], [4, "紫"], [5, "橙"], [6, "红"], [7, "金"]],
						"hint": "品级决定透视光晕颜色，颜色固定，不再单独选"},
					{"key": "levelRange", "label": "区域等级", "type": "intRange",
						"keys": ["levelMin", "levelMax"], "minValue": 1, "maxValue": 99,
						"hint": "下限 - 上限，按当地怪物等级匹配"},
				],
			},
			{
				"title": "产出",
				"fields": [
					{"key": "outputMode", "label": "内容模式", "type": "enum", "default": "fixed",
						"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按概率）"]]},
					{"key": "outputs", "label": "盒内内容", "type": "gatherOutputs",
						"ref": "items", "refKey": "tag", "default": [],
						"hint": "每条内容：物品下拉 + 概率 + 数量固定/随机；品级看上一条"},
					{"key": "hits", "label": "挖掘次数", "type": "int", "default": 1,
						"hint": "同一个格子要挖够几次才出货；1 = 一次就出"},
					{"key": "respawnDays", "label": "刷新天数", "type": "int", "default": 3,
						"hint": "挖空后过多少个游戏内天数重新有货；0 = 不刷新"},
					{"key": "loot", "label": "旧掉落池", "type": "ref", "ref": "loot", "allowEmpty": true, "hidden": true,
						"hint": "旧地图兼容；有内容列表时优先用内容列表"},
					{"key": "lootCountMin", "label": "旧抽取下限", "type": "int", "default": 1, "hidden": true},
					{"key": "lootCountMax", "label": "旧抽取上限", "type": "int", "default": 1, "hidden": true},
					{"key": "glowColor", "label": "旧光晕颜色", "type": "string", "hidden": true},
				],
			},
		],
	},
	{
		"id": "maps",
		"label": "地图（旧探索）",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/maps.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "mapNew",
		"newName": "新地图",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "mode", "label": "模式", "type": "enum", "default": "scan", "options": [["scan", "旧扫描"], ["route", "旧路线"], ["graph", "节点图"]]},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "bg", "label": "背景图", "type": "image"},
					{"key": "level", "label": "等级", "type": "int", "default": 1},
				],
			},
			{
				"title": "网格",
				"fields": [
					{"key": "width", "label": "宽", "type": "int", "default": 6},
					{"key": "height", "label": "高", "type": "int", "default": 7},
					{"key": "start", "label": "起点格", "type": "intList", "default": [0, 6], "hint": "格子索引，逗号分隔，如 0, 6"},
					{"key": "scanRadius", "label": "扫描半径", "type": "int", "default": 1},
					{"key": "maxEnergy", "label": "最大体力", "type": "int", "default": 10},
				],
			},
			{
				"title": "卡池",
				"fields": [
					{"key": "enemyPool", "label": "普通敌人", "type": "refList", "ref": "enemies"},
					{"key": "elitePool", "label": "精英敌人", "type": "refList", "ref": "enemies"},
					{"key": "bossPool", "label": "首领", "type": "refList", "ref": "enemies"},
					{"key": "roster", "label": "怪物点名", "type": "refList", "ref": "enemies"},
					{"key": "loot", "label": "掉落池", "type": "ref", "ref": "loot", "allowEmpty": false, "default": "battleCommon"},
				],
			},
			{
				"title": "节点",
				"fields": [
					{"key": "nodeWeights", "label": "节点权重", "type": "numMap", "hint": "battle / elite / treasure / rest / buff / abyss"},
					{"key": "nodes", "label": "节点表", "type": "structList", "itemLabel": "节点",
						"fields": [
							{"key": "id", "label": "节点ID", "type": "string"},
							{"key": "type", "label": "类型", "type": "enum", "default": "battle",
								"options": [["start", "起点"], ["end", "终点"], ["battle", "遭遇"], ["elite", "精英"],
									["boss", "首领"], ["reward", "宝藏"], ["treasure", "宝藏（旧）"], ["rest", "休整"],
									["shop", "商店"], ["upgrade", "升级"], ["dialogueTraveler", "迷路的旅人"],
									["dialogueShrine", "低语神龛"], ["teleportRandom", "随机传送"], ["teleportChoice", "选择传送"]]},
							{"key": "x", "label": "X", "type": "int", "default": 0},
							{"key": "y", "label": "Y", "type": "int", "default": 0},
							{"key": "next", "label": "后续节点", "type": "stringList", "hint": "节点ID，逗号分隔"},
						]},
				],
			},
		],
	},

	
	{
		"id": "buildings",
		"label": "建筑",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/buildings.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "buildingNew",
		"newName": "新建筑",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "variant", "label": "场景变体", "type": "string", "hint": "对应 art/world/props/<variant>.webp；城堡写 town"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按 variant 用默认图"},
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按默认高度和宽度上限自动算"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，占地/交互圈跟同一尺寸"},
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "交互",
				"fields": [
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse",
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "外圈半径；在下方交互画布用「可交互半径」刷子点格子调整"},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "内圈半径；在下方交互画布用「交互半径」刷子点格子调整"},
					{"key": "interact", "label": "交互设定", "type": "json", "expect": "object", "hidden": true},
				],
			},
			{
				"title": "进入",
				"fields": [
					{"key": "sceneMode", "label": "场景模式", "type": "enum", "default": "fixed",
						"options": [["fixed", "固定场景"], ["random", "随机场景"]]},
					{"key": "sceneId", "label": "场景 id", "type": "string",
						"hint": "默认值。随机地图面板里选固定/随机后，这一格会变成 Room 文件夹或 MapData 文件夹的下拉，按图覆盖。"},
				],
			},
		],
	},
	{
		"id": "resources",
		"label": "资源",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/resources.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "resourceNew",
		"newName": "新资源",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "kind", "label": "场景类型", "type": "enum", "default": "prop",
						"options": [["prop", "景物（树/山石等）"], ["mine", "矿洞"], ["resource", "资源点"],
							["rock", "山石"], ["mountain", "山脉"]]},
					{"key": "resource", "label": "资源键", "type": "string",
						"hint": "对应地图物件的 resource：gold/sawmill/ore/crystal/herb；留空=通用行（同类型都吃它）",
						"visibleIf": {"key": "kind", "in": ["mine", "resource"]}},
					{"key": "variant", "label": "场景变体", "type": "string",
						"hint": "对应世界物件的 variant（如 rockery）；留空=该类型的通用行"},
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按默认图"},
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按默认高度和宽度上限自动算"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，占地/交互圈跟同一尺寸"},
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "交互",
				"fields": [
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse",
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "外圈半径；在下方交互画布用「可交互半径」刷子点格子调整"},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "内圈半径；在下方交互画布用「交互半径」刷子点格子调整"},
					{"key": "interact", "label": "交互设定", "type": "json", "expect": "object", "hidden": true},
				],
			},
			{
				"title": "产出",
				"fields": [
					{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items",
						"extraCandidates": [{"key": "gold", "label": "金币（货币）"}],
						"hint": "矿洞/资源点/山石产出（草药、伐木走各自的采集表）。每条可选 固定/动态：固定=必出；动态=按产出几率随机、可能不产出；物品选「金币（货币）」则发金币",
						"visibleIf": {"key": "kind", "in": ["mine", "resource", "prop", "rock", "mountain"]}},
				],
			},
		],
	},
	{
		"id": "herbNodes",
		"label": "草药采集",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/herbNodes.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{"title": "基础", "fields": [
				{"key": "id", "label": "ID", "type": "id"},
				{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				{"key": "sprite", "label": "立绘", "type": "image"},
				{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true},
				{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true},
				{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "hidden": true},
				{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "hidden": true},
				{"key": "desc", "label": "描述", "type": "text"},
			]},
			{"title": "几率池", "fields": [
				{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
					"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按几率判定）"]],
					"hint": "草药是 WOW 式几率池：随机模式下每次采集逐条按「产出几率」判定，所有产出都可能出现；几率全部在本表设定"},
				{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items", "refKey": "tag",
					"hint": "每条：物品 + 出现几率 + 数量固定/随机与上下限；所有条目共同组成草药采集池"},
			]},
		],
	},
	{
		"id": "woodNodes",
		"label": "伐木采集",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/woodNodes.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{"title": "基础", "fields": [
				{"key": "id", "label": "ID", "type": "id"},
				{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				{"key": "sprite", "label": "立绘", "type": "image",
					"hint": "资源点（伐木场）用的立绘；森林树外观按格哈希轮换，不走这里"},
				{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true},
				{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true},
				{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "hidden": true},
				{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "hidden": true},
				{"key": "desc", "label": "描述", "type": "text"},
			]},
			{"title": "几率池", "fields": [
				{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
					"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按几率判定）"]],
					"hint": "伐木与草药同一机制：随机模式下每次采集逐条按「产出几率」判定，所有产出都可能出现；几率全部在本表设定"},
				{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items", "refKey": "tag",
					"hint": "每条：物品 + 出现几率 + 数量固定/随机与上下限；所有条目共同组成伐木采集池"},
			]},
		],
	},
	{
		"id": "sceneObjects",
		"label": "场景物体",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/sceneObjects.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "sceneNew",
		"newName": "新场景物体",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "worldKey", "label": "场景物体键", "type": "enum", "default": "mountain:big",
						"options": [
							["mountain:big", "山脉（大山）"],
							["mountain:small", "山丘（小）"],
							["rock:group", "石堆"],
							["rock:one", "单石"],
							["prop:rockery", "假山"],
							["prop:rockFormation", "石阵"],
							["prop:rocksA", "山石"],
							["prop:bushRock", "石丛"],
						],
						"hint": "决定这一行管世界里的哪一种山石；一个键只能有一行（两行同键时后一行只覆盖立绘与尺寸，红格仍归前一行）。"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按物体键用默认图"},
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按运行时默认尺寸"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，红格跟同一尺寸"},
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "占地",
				"fields": [
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse", "hidden": true,
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true},
					{"key": "interact", "label": "占地设定", "type": "json", "expect": "object", "hidden": true,
						"hint": "画布里刷的红格=不可走，蓝格=可走通道；一格都没刷=沿用运行时自动占地"},
				],
			},
		],
	},
	{
		"id": "chests",
		"label": "宝箱",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/chests.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "chestNew",
		"newName": "新宝箱",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "产出",
				"fields": [
					{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
						"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐条按几率判定）"]],
						"hint": "条目没单独设固定/动态时用它；与采集点同一口径，开箱逐条判定"},
					{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items",
						"extraCandidates": [{"key": "gold", "label": "金币（货币）"}],
						"hint": "打开时逐条按几率产出；物品选「金币（货币）」则发金币"},
				],
			},
		],
	},
	{
		"id": "npcs",
		"label": "人物",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcs.json",
		"kind": KIND_LIST,
		"idType": "string",
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "npcNew",
		"newName": "新人物",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "personality", "label": "性格", "type": "enum", "default": "default",
						"options": [["default", "默认"], ["kind", "和善"], ["grumpy", "暴躁"], ["rogue", "泼皮"], ["shrewd", "精明"]]},
				],
			},
			{
				"title": "立绘",
				"fields": [
					{"key": "portrait", "label": "立绘", "type": "image"},
					{"key": "artFace", "label": "立绘朝向", "type": "enum", "default": "left",
						"options": [["left", "向左"], ["right", "向右"]],
						"hint": "立绘原图的朝向，缺省 = 向左；往右走时按它决定是否镜像"},
				],
			},
			{
				"title": "对话与行为",
				"fields": [
					{"key": "dialogue", "label": "对话", "type": "string",
						"hint": "对话文件 id（Assets/Config/data/dialogues/<id>.json）"},
					{"key": "directTrigger", "label": "直接触发", "type": "enum",
						"options": [["", "（无）"], ["openShop", "打开商店"], ["openTeach", "打开传授"]],
						"hint": "配了就不走对话，直接执行该事件"},
					{"key": "ai", "label": "AI 模板", "type": "aiGraph", "hint": "留空使用通用默认 AI；列表来自 Assets/Config/ai 的 JSON"},
				],
			},
		],
	},
	{
		"id": "npcShops",
		"label": "NPC 商店",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcShops.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新商店",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "商店编号；事件「打开功能面板」的参数里写它"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				],
			},
			{
				"title": "商品",
				"fields": [
					{"key": "goods", "label": "商品列表", "type": "structList", "itemLabel": "商品",
						"fields": [
							{"key": "item", "label": "物品", "type": "ref", "ref": "items", "allowEmpty": false},
							{"key": "qty", "label": "数量", "type": "int", "default": 1, "min": 1},
							{"key": "price", "label": "价格", "type": "int", "default": 0, "min": 0},
							{"key": "currency", "label": "货币", "type": "enum", "default": "gold", "inline": true,
								"options": [["gold", "金币"], ["feather", "羽毛"], ["shard", "碎片"]]},
						], "hint": "一行一件商品；价格用同一行选的货币扣，每种商品各管各的（缺省金币）"},
				],
			},
		],
	},
	{
		"id": "npcTeach",
		"label": "NPC 传授",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcTeach.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新传授",
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "ID", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "Tag", "type": "string", "hint": "传授编号；事件「打开功能面板」的参数里写它"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "currency", "label": "货币", "type": "enum", "default": "gold",
						"options": [["gold", "金币"], ["feather", "羽毛"], ["shard", "碎片"]]},
				],
			},
			{
				"title": "可教配方",
				"fields": [
					{"key": "offers", "label": "传授列表", "type": "structList", "itemLabel": "配方",
						"fields": [
							{"key": "recipe", "label": "配方", "type": "recipe", "allowEmpty": false},
							{"key": "price", "label": "价格", "type": "int", "default": 0, "min": 0},
						], "hint": "下拉列出所有门类的配方；学会后直接写入已学会"},
				],
			},
		],
	},
]




const MAP_TYPE_HINTS := {
	"stats": {
		"atk": "int", "maxHp": "int", "maxMp": "int", "def": "int", "speed": "int",
		"crit": "float", "dodge": "float", "critDamage": "float",
	},
	"mods": {
		"atk": "int", "maxHp": "int", "def": "int", "speed": "int",
		"crit": "float", "dodge": "float", "thorns": "float", "skillDamage": "float",
		"atkPct": "float", "speedPct": "float", "maxHpPct": "float", "defPct": "float",
	},
}


static func TypeHint(fieldKey: String, mapKey: String) -> String:
	if fieldKey == "nodeWeights" or fieldKey == "cost":
		return "int"
	var _group: Variant = MAP_TYPE_HINTS.get(fieldKey, null)
	if _group is Dictionary and (_group as Dictionary).has(mapKey):
		return str((_group as Dictionary)[mapKey])
	return ""


static func AllTables() -> Array:
	return TABLES


static func TableIds() -> Array:
	var _result: Array = []
	for _table in TABLES:
		_result.append(str(_table.get("id", "")))
	return _result


static func GetTable(tableId: String) -> Dictionary:
	for _table in TABLES:
		if str(_table.get("id", "")) == tableId:
			return _table
	return {}


static func AllFields(table: Dictionary) -> Array:
	var _result: Array = []
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		for _field in _group.get("fields", []):
			if _field is Dictionary and not bool(_field.get("legacy", false)) and not bool(_field.get("hidden", false)):
				_result.append(_field)
	if str(table.get("kind", "")) == KIND_LIST and not HasExplicitField(table, "tag"):
		_result.append(TagField())
	return _result


static func TagField() -> Dictionary:
	return {"key": "tag", "label": "Tag", "type": "string",
		"hint": "唯一索引；留空不自动生成，按显示名称识别"}


static func HasExplicitField(table: Dictionary, key: String) -> bool:
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		for _field in _group.get("fields", []):
			if _field is Dictionary and str(_field.get("key", "")) == key:
				return true
	return false



static func FieldMap(table: Dictionary) -> Dictionary:
	var _result: Dictionary = {}
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		for _field in _group.get("fields", []):
			if _field is Dictionary:
				_result[str(_field.get("key", ""))] = _field
				if str(_field.get("type", "")) == "intRange":
					for _rangeKey in _field.get("keys", []):
						_result[str(_rangeKey)] = _field
	if str(table.get("kind", "")) == KIND_LIST and not _result.has("tag"):
		_result["tag"] = TagField()
	return _result


static func FieldLabel(field: Dictionary) -> String:
	return str(field.get("label", field.get("key", "")))


static func FieldHint(field: Dictionary) -> String:
	return str(field.get("hint", ""))


static func OptionValue(option: Variant) -> String:
	if option is Array and not option.is_empty():
		return str(option[0])
	return str(option)



static func OptionRawValue(option: Variant) -> Variant:
	if option is Array and not option.is_empty():
		return option[0]
	return option


static func OptionLabel(option: Variant) -> String:
	if option is Array and option.size() > 1:
		return str(option[1])
	return str(option)


static func OptionValues(field: Dictionary) -> Array:
	var _result: Array = []
	for _option in field.get("options", []):
		_result.append(OptionValue(_option))
	return _result


static func DefaultFor(field: Dictionary) -> Variant:
	if field.has("default"):
		return DuplicateValue(field.get("default"))
	match str(field.get("type", "")):
		"id", "string", "text", "icon", "image":
			return ""
		"int":
			return 0
		"float":
			return 0.0
		"bool":
			return false
		"enum":
			var _options: Array = field.get("options", [])
			return OptionRawValue(_options[0]) if not _options.is_empty() else ""
		"ref":
			return ""
		"refList", "stringList", "intList":
			return []
		"refLevelMap":
			return {}
		"numMap", "json":
			var _expect := str(field.get("expect", ""))
			if _expect == "array":
				return []
			return {}
		_:
			return null


static func DuplicateValue(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).duplicate(true)
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return value


static func IdText(value: Variant) -> String:
	return str(AsInt(value))


static func AsInt(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float and is_equal_approx(value, roundf(value)):
		return int(value)
	if value is String:
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return value



static func NormalizeIntData(tables: Dictionary) -> void:
	for _table in TABLES:
		if not IdIsInt(_table):
			continue
		var _data: Variant = tables.get(str(_table.get("id", "")))
		var _rows: Array = _data if _data is Array else ([_data] if _data is Dictionary else [])
		for _row in _rows:
			if _row is Dictionary:
				var _key := str(_table.get("idKey", "id"))
				if (_row as Dictionary).has(_key):
					(_row as Dictionary)[_key] = AsInt((_row as Dictionary)[_key])
	for _table in TABLES:
		var _data: Variant = tables.get(str(_table.get("id", "")))
		var _rows: Array = _data if _data is Array else []
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			for _field in FieldMap(_table).values():
				var _type := str((_field as Dictionary).get("type", ""))
				if _type != "ref" and _type != "refList" and _type != "refLevelMap":
					continue
				var _target := GetTable(str((_field as Dictionary).get("ref", "")))
				if _target.is_empty() or not IdIsInt(_target):
					continue
				var _key := str((_field as Dictionary).get("key", ""))
				if not (_row as Dictionary).has(_key):
					continue
				var _value: Variant = (_row as Dictionary)[_key]
				if _type == "ref":
					(_row as Dictionary)[_key] = AsInt(_value)
				elif _type == "refList" and _value is Array:
					var _converted: Array = []
					for _entry in (_value as Array):
						_converted.append(AsInt(_entry))
					(_row as Dictionary)[_key] = _converted
				elif _type == "refLevelMap" and _value is Dictionary:
					var _convertedMap: Dictionary = {}
					for _mapKey in (_value as Dictionary).keys():
						_convertedMap[AsInt(_mapKey)] = int((_value as Dictionary)[_mapKey])
					(_row as Dictionary)[_key] = _convertedMap



static func MakeRow(table: Dictionary) -> Dictionary:
	var _row: Dictionary = {}
	for _field in AllFields(table):
		if bool(_field.get("legacy", false)) or bool(_field.get("hidden", false)):
			continue
		var _key := str(_field.get("key", ""))
		if _key.is_empty():
			continue
		_row[_key] = DefaultFor(_field)
	var _nameKey := str(table.get("nameKey", "name"))
	if _row.has(_nameKey) and str(_row.get(_nameKey, "")).strip_edges().is_empty():
		_row[_nameKey] = str(table.get("newName", "新记录"))
	if _row.has("id"):
		_row["id"] = 0 if IdIsInt(table) else str(table.get("idPrefix", "newId"))
	return _row


static func IdIsInt(table: Dictionary) -> bool:
	
	return str(table.get("kind", "")) == KIND_LIST \
		and str(table.get("idType", "int")) != "string"



static func NextIntId(table: Dictionary, rows: Array) -> int:
	var _key := str(table.get("idKey", "id"))
	var _maxId := 0
	for _row in rows:
		if not (_row is Dictionary):
			continue
		var _value: Variant = (_row as Dictionary).get(_key, 0)
		if _value is int:
			_maxId = maxi(_maxId, _value)
		elif _value is float:
			_maxId = maxi(_maxId, int(_value))
		elif _value is String and (_value as String).is_valid_int():
			_maxId = maxi(_maxId, int(_value))
	return _maxId + 1





static func PrepareForSave(table: Dictionary, data: Variant) -> void:
	var _nameKey := str(table.get("nameKey", ""))
	var _tagKey := str(table.get("tagKey", ""))
	var _rows: Array = []
	if data is Array:
		_rows = data
	elif data is Dictionary:
		_rows = [data]
	for _row in _rows:
		if not (_row is Dictionary):
			continue
		var _item: Dictionary = _row
		if not _nameKey.is_empty() and str(_item.get(_nameKey, "")).strip_edges().is_empty() and _item.has("name"):
			_item[_nameKey] = str(_item.get("name", "")).strip_edges()
		
		if not _tagKey.is_empty() and str(_item.get(_tagKey, "")).strip_edges().is_empty():
			var _fill := str(_item.get(_nameKey, _item.get("name", ""))).strip_edges()
			if not _fill.is_empty():
				_item[_tagKey] = _fill
	
	if str(table.get("kind", "")) == KIND_LIST and IdIsInt(table) and data is Array:
		RenumberIds(table, data)



static func RenumberIds(table: Dictionary, data: Variant) -> void:
	if not (data is Array) or str(table.get("kind", "")) != KIND_LIST or not IdIsInt(table):
		return
	var _rows: Array = data
	for _index in range(_rows.size()):
		if _rows[_index] is Dictionary:
			(_rows[_index] as Dictionary)[str(table.get("idKey", "id"))] = _index + 1


static func UniqueId(base: String, existingIds: Array) -> String:
	var _used: Dictionary = {}
	for _rawId in existingIds:
		_used[str(_rawId)] = true
	var _candidate := base
	if _candidate.is_empty() or _used.has(_candidate):
		var _suffix := 2
		while _used.has("%s_%d" % [base, _suffix]):
			_suffix += 1
		_candidate = "%s_%d" % [base, _suffix]
	return _candidate


static func RowId(table: Dictionary, row: Variant) -> String:
	if table.get("kind", "") == KIND_DICT or not (row is Dictionary):
		return ""
	
	
	if str(table.get("kind", "")) == KIND_LIST:
		var _tagKey := str(table.get("tagKey", "tag"))
		var _tag := str((row as Dictionary).get(_tagKey, "")).strip_edges()
		if not _tag.is_empty():
			return _tag
		
		if str(table.get("idType", "int")) == "string":
			return str((row as Dictionary).get(table.get("idKey", "id"), "")).strip_edges()
		return RowName(table, row)
	return str((row as Dictionary).get(table.get("idKey", "id"), ""))


static func RowName(table: Dictionary, row: Variant) -> String:
	if not (row is Dictionary):
		return ""
	var _keys: Array = table.get("nameKeys", [str(table.get("nameKey", "name"))])
	for _key in _keys:
		var _value := str((row as Dictionary).get(str(_key), "")).strip_edges()
		if not _value.is_empty():
			return _value
	return ""


static func IsEditableAfterSave(field: Dictionary) -> bool:
	return str(field.get("type", "")) != "id"
