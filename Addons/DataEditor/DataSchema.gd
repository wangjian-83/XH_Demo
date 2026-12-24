@tool
extends RefCounted

# 数据表的结构定义 , 每张表配一个字段清单 , 编辑器按这份定义生成表单 .

# 表类型常量, 列表型表的数据是对象数组, 每个元素是一条记录
const KIND_LIST := "list"
# 表类型常量, 字典型表的数据是键到对象的映射
const KIND_DICT := "dict"
# 表类型常量, 单例型表整份数据只有一个对象
const KIND_SINGLE := "single"

# 编辑器分组页签的顺序, 与每张表的 group 字段对应
const GROUPS := ["战斗与角色", "物品与养成", "掉落与地图", "场景与交互", "库"]

# 属性键的中文显示名, 编辑器下拉只显示中文, 存盘仍写英文键
const STAT_KEY_LABELS := {
	"atk": "攻击", "atkPct": "攻击%",
	"maxHp": "生命上限", "maxHpPct": "生命%",
	"maxMp": "法力上限",
	"def": "防御", "defPct": "防御%",
	"speed": "速度", "speedPct": "速度%",
	"crit": "暴击", "dodge": "闪避", "critDamage": "暴伤",
	"thorns": "反伤", "skillDamage": "技能伤害",
}

# 所有数据表的结构定义, 每项声明文件路径, 表类型, 主键与字段分组
const TABLES := [
	
	{
		# 战斗规则表, 单例数据, 汇总命中, 防御, 暴击, 伤害, 资源与经验公式参数
		"id": "combatRules",
		"label": "战斗规则",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/combatRules.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{
				# 基础组字段只有主键与名称
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				],
			},
			{
				# 命中与闪避组, 基础命中率, 命中差系数与命中闪避上下限
				"title": "命中与闪避",
				"fields": [
					# 命中率等于基础值加上命中差乘系数, 并限制在上下限之间
					{"key": "baseHitRate", "label": "基础命中率", "type": "float"},
					{"key": "hitScale", "label": "命中差系数", "type": "float", "hint": "命中率 = 基础值 +（攻击方命中 - 防御方闪避）× 系数"},
					{"key": "minHitRate", "label": "命中率下限", "type": "float"},
					{"key": "maxHitRate", "label": "命中率上限", "type": "float"},
					{"key": "maxDodge", "label": "闪避率上限", "type": "float"},
				],
			},
			{
				# 格挡与防御组, 格挡系数, 格挡上限, 减伤倍率与防御公式
				"title": "格挡与防御",
				"fields": [
					{"key": "blockScale", "label": "格挡系数", "type": "float"},
					{"key": "maxBlockRate", "label": "格挡率上限", "type": "float"},
					{"key": "blockDamageMultiplier", "label": "格挡后伤害倍率", "type": "float"},
					# 防御公式枚举, 除法或减法, 除法按常数 K 折算减伤
					{"key": "defenseMode", "label": "防御公式", "type": "enum", "options": [["Divide", "除法"], ["Subtract", "减法"]]},
					{"key": "defenseK", "label": "防御常数 K", "type": "float", "hint": "Divide：伤害 × K / (K + 防御)"},
				],
			},
			{
				# 暴击组, 基础暴击倍率, 暴击率系数与暴击率, 倍率的上下限
				"title": "暴击",
				"fields": [
					# 暴击率由系数换算并受上下限约束, 暴击倍率也有下限
					{"key": "baseCritMultiplier", "label": "基础暴击倍率", "type": "float"},
					{"key": "critScale", "label": "暴击率系数", "type": "float"},
					{"key": "minCritRate", "label": "暴击率下限", "type": "float"},
					{"key": "maxCritRate", "label": "暴击率上限", "type": "float"},
					{"key": "minCritMultiplier", "label": "暴击倍率下限", "type": "float"},
				],
			},
			{
				# 伤害与治疗组, 随机浮动, 最低伤害, 异常命中上下限与恐惧修正
				"title": "伤害与治疗",
				"fields": [
					# 伤害与治疗随机浮动比例, 最低伤害与异常状态命中概率上下限
					{"key": "randomRange", "label": "伤害浮动 ±", "type": "float"},
					{"key": "healRandomRange", "label": "治疗浮动 ±", "type": "float"},
					{"key": "minDamage", "label": "最低伤害", "type": "float"},
					{"key": "skillLevelBonus", "label": "技能每级加成", "type": "float", "default": 0.1,
						"hint": "技能等级每高 1 级，伤害/治疗的倍率与固定值 ×(1+该值)；等级 1 为基准"},
					{"key": "minAbnormalChance", "label": "异常命中下限", "type": "float"},
					{"key": "maxAbnormalChance", "label": "异常命中上限", "type": "float"},
					{"key": "frightenedDamageBonus", "label": "恐惧伤害修正", "type": "float"},
				],
			},
			{
				# 每回合资源组, 回蓝, 回怒, 回血与最大恢复, 吸血比例
				"title": "每回合资源",
				"fields": [
					# 每回合自动恢复的法力, 怒气与生命数值
					{"key": "mpPerRound", "label": "每回合回蓝", "type": "float"},
					{"key": "rpPerRound", "label": "每回合回怒", "type": "float"},
					{"key": "hpPerRound", "label": "每回合回血", "type": "float"},
					{"key": "maxRecoveryRate", "label": "最大恢复率", "type": "float"},
					{"key": "maxLifestealRate", "label": "最大吸血率", "type": "float"},
				],
			},
			# 交锋链组, 最大连击段数, 反击概率与连击概率的递推参数
			{
				# 连击基础概率按步长递减至下限, 反击与反应由概率触发
				"title": "交锋链",
				"fields": [
					# 最大连击段数, 反击概率, 连击概率基数, 递减步长与下限, 反应概率
					{"key": "maxCombo", "label": "最大连击段数", "type": "int"},
					{"key": "counterChance", "label": "反击概率", "type": "float"},
					{"key": "comboChanceBase", "label": "连击基础概率", "type": "float"},
					{"key": "comboChanceStep", "label": "连击递减步长", "type": "float"},
					{"key": "comboChanceMin", "label": "连击概率下限", "type": "float"},
					{"key": "reactChance", "label": "反应概率", "type": "float"},
					# 连击伤害最小比例, 以及经验组的各项经验参数
					{"key": "comboMinRatio", "label": "连击最小伤害比例", "type": "float"},
				],
			},
			{
				# 经验组, 每敌基础经验, 每级加成, 等级差系数上下限与基础奖励占比
				"title": "经验",
				"fields": [
					# 每只敌人基础经验与每级增长值, 等级差系数按敌人等级相对英雄调整
					{"key": "expEnemyBase", "label": "每敌基础经验", "type": "float", "hint": "每只敌人给的经验底值"},
					{"key": "expEnemyLevel", "label": "每级敌人经验", "type": "float", "hint": "敌人每高 1 级增加的底值"},
					{"key": "expLevelDiffStep", "label": "等级差系数", "type": "float", "hint": "敌人等级每高于英雄 1 级，经验 ×(1+该值)"},
					# 等级差系数上下限与基础奖励占比, 基础占比先分给每人, 剩余进公共池
					{"key": "expLevelDiffMin", "label": "等级差系数下限", "type": "float", "hint": "敌人等级远低于英雄时的最低倍率，保证有经验"},
					{"key": "expLevelDiffMax", "label": "等级差系数上限", "type": "float"},
					{"key": "expBaseShare", "label": "基础奖励占比", "type": "float", "hint": "0~1：先给每人一份基础经验，剩余进公共池按出力分配"},
				],
			},
			# 掉落组, 精英装备掉落率控制击倒精英时已穿戴装备的掉落概率
			{
				"title": "掉落",
				"fields": [
					# 精英装备掉落率取值 0 到 1, 按每件已穿戴装备分别判定
					{"key": "eliteEquipDropChance", "label": "精英装备掉落率", "type": "float", "hint": "0~1：玩家击败精英时，身上每件已穿戴装备掉进玩家装备库的概率"},
				],
			},
		],
	},
	# 角色表, 定义英雄与怪物的属性, 移动, 技能, 天赋与掉落
	{
		# 角色表, 列表型数据, 配置外观, 属性, 移动模型, 技能与天赋
		"id": "heroes",
		"label": "角色",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/heroes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "heroNew",
		"newName": "新角色",
		# 分为基础, 掉落, 基础属性, 移动, 技能, 天赋六组
		"groups": [
			{
				# 基础组字段, 主键, 名称, 称号, 描述, 图标, 立绘, 占地尺寸, AI, 稀有度, 等级与首领标记
				"title": "基础",
				"fields": [
					# 主键, 名称, 称号, 描述, 图标与立绘字段
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "title", "label": "称号", "type": "string"},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image"},
					# 占地宽深, 战斗 AI, 日常 AI, 稀有度, 等级与首领标记
					{"key": "sizeW", "label": "占地宽", "type": "int", "default": 1, "hint": "横向占几格"},
					{"key": "sizeH", "label": "占地深", "type": "int", "default": 1, "hint": "纵深占几格"},
					{"key": "ai", "label": "战斗 AI", "type": "aiGraph", "hint": "棋战出招用；留空走 aiSettings 的战斗兜底 AI；列表来自 Assets/Config/ai 的 JSON"},
					{"key": "dailyAi", "label": "日常 AI", "type": "aiGraph", "hint": "大世界日常行为用；留空走 aiSettings 的怪物兜底日常 AI；列表来自 Assets/Config/ai 的 JSON"},
					{"key": "rarity", "label": "稀有度", "type": "int", "default": 1},
					# 稀有度, 等级与首领标记, 等级供怪物使用, 玩家角色可留 1
					{"key": "level", "label": "等级", "type": "int", "default": 1, "hint": "怪物/敌人用的等级；玩家角色可留 1"},
					{"key": "isBoss", "label": "首领", "type": "bool", "default": false},
				],
			},
			{
				# 掉落组, 掉落列表每条为物品引用加权重, 玩家角色留空
				"title": "掉落",
				"fields": [
					{"key": "loot", "label": "掉落列表", "type": "structList", "itemLabel": "掉落",
						"fields": [
							# 掉落项字段, 物品引用 items 与权重, 权重默认 10
							{"key": "id", "label": "物品", "type": "ref", "ref": "items", "allowEmpty": false},
							{"key": "weight", "label": "权重", "type": "int", "default": 10, "min": 1, "max": 9999},
						],
						"hint": "被打死后掉落什么：每条选物品 + 权重。玩家角色留空。"},
				],
			},
			{
				# 基础属性组, 强度系数与属性映射, 属性键含攻击, 生命, 防御, 速度, 暴击, 闪避等
				"title": "基础属性",
				"fields": [
					# 玩家英雄基础属性倍率, 1.0 为原始, 1.25 为提高 25 百分比
					{"key": "strengthMultiplier", "label": "强度系数", "type": "float", "default": 1.0,
						"hint": "玩家英雄基础属性倍率；1.0 = 原始，1.25 = 提高 25%"},
					{"key": "stats", "label": "属性", "type": "numMap",
						"keys": ["atk", "maxHp", "def", "speed", "crit", "dodge", "critDamage", "maxMp"],
						"hint": "从下拉选属性键，右边填数值"},
				],
			},
			{
				# 移动组, 移动模型只写要改的部分, 全空时使用默认地面走路 300 像素每秒
				"title": "移动",
				"fields": [
					# 移动模型结构, 可用方式, 当前方式, 默认档与各环境档参数
					{"key": "locomotion", "label": "移动模型", "type": "struct",
						"fields": [
							# 可用移动方式列表, 当前方式与默认档枚举
							{"key": "modes", "label": "可用方式", "type": "stringList",
								"options": [["ground", "地面"], ["water", "水面"], ["air", "空中"], ["underground", "地下"]]},
							# 当前方式与默认档枚举, 再往下是地面档参数与水面, 空中, 地下参数
							{"key": "active", "label": "当前方式", "type": "enum", "default": "ground",
								"options": [["ground", "地面"], ["water", "水面"], ["air", "空中"], ["underground", "地下"]]},
							{"key": "default", "label": "默认档", "type": "enum", "default": "walk",
								"options": [["walk", "走"], ["run", "跑"], ["sneak", "潜行"], ["swim", "游"], ["fly", "飞"], ["burrow", "钻地"]]},
							# 地面档参数, 每档含速度与姿态标签, 留空使用缺省值
							{"key": "tiers", "label": "地面档参数", "type": "tiers",
								"hint": "每档：速度（像素/秒）+ 姿态标签；留空全用缺省"},
							# 水面, 空中, 地下三种环境的参数结构, 各含默认档与档参数
							{"key": "water", "label": "水面参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["swim", "游"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
							# 空中参数, 默认档为飞, 档参数结构与地面一致
							{"key": "air", "label": "空中参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["fly", "飞"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
							# 地下参数, 默认档为钻地, 档参数结构与地面一致
							{"key": "underground", "label": "地下参数", "type": "struct", "fields": [
								{"key": "default", "label": "默认档", "type": "enum", "options": [["burrow", "钻地"]]},
								{"key": "tiers", "label": "档参数", "type": "tiers"},
							]},
						],
						"hint": "只写要改的部分；全空 = 地面走路 300 像素/秒（与旧行为一致）"},
				],
			},
			# 技能组, 技能配置与反击技能, 反击技能留空时使用普通攻击
			{
				"title": "技能",
				"fields": [
					# 技能配置为技能到等级的映射, 每个技能可独立设该角色的掌握等级
					{"key": "skills", "label": "技能配置", "type": "refLevelMap", "ref": "skills", "minLevel": 1,
						"hint": "左边选技能，右边填该角色掌握的技能等级（最低 1）；主动释放取掌握的最高等级"},
					{"key": "counterSkillId", "label": "反击技能", "type": "ref", "ref": "skills",
						"hint": "受击反击时释放的技能；留空用普攻。可选任意技能（攻击/防御/治疗），反击只能作用原攻击者或自身"},
				],
			},
			# 天赋组, 每个角色只能选择一个天赋树, 字段为单个天赋引用
			{
				"title": "天赋",
				"fields": [
					# 天赋引用字段, 下拉按 id 或名称筛选天赋树
					{"key": "talentId", "label": "天赋", "type": "ref", "ref": "talentTrees",
						"hint": "每个角色只能选一个天赋；下拉可按 id / 名称筛选"},
				],
			},
		],
	},
	# 天赋树表, 定义天赋树名称, 描述与各等级开放的节点网格
	{
		# 天赋树表, 列表型数据, 主键自动分配, 节点使用 talentGrid 编辑器
		"id": "talentTrees",
		"label": "天赋",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/talentTrees.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"autoId": true,
		"nameKey": "name",
		"idPrefix": "talentTreeNew",
		# 分为基础与节点两组, 节点按激活等级分行排列
		"newName": "新天赋",
		"groups": [
			{
				# 基础组字段, 主键, 名称与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id", "hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 节点组, 天赋网格按激活等级分行, 每行最多 5 个节点
				"title": "节点",
				"fields": [
					# 节点字段为 talentGrid 类型, 引用天赋节点表, 激活等级列表固定十档
					{"key": "nodes", "label": "天赋节点", "type": "talentGrid", "ref": "talentNodes",
						"refKey": "id",
						"levels": [1, 4, 7, 10, 13, 16, 20, 24, 28, 30],
						"hint": "每行一个激活等级，一行最多 5 个节点；点选节点后按右侧 X 删除"},
				],
			},
		],
	},
	# 天赋节点表, 定义节点名称, 描述与属性或技能加成列表
	{
		# 天赋节点表, 列表型数据, 整型主键自动分配, 加成按条配置
		"id": "talentNodes",
		"label": "天赋节点",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/talentNodes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		# 分为基础与加成两组, 基础组含主键与描述
		"newName": "新节点",
		"groups": [
			{
				# 基础组字段, 主键自动分配不可更改, 名称与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id",
						"hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 加成组, 加成列表每条可选属性加成或技能加成
				"title": "加成",
				"fields": [
					# 加成列表为结构体列表, 类型枚举决定后续显示属性还是技能字段
					{"key": "bonuses", "label": "加成列表", "type": "structList", "itemLabel": "加成",
						"hint": "每条选属性或技能：属性=属性下拉+数值；技能=技能下拉+技能等级",
						"fields": [
							# 加成类型枚举, attr 属性加成与 skill 技能加成
							{"key": "type", "label": "类型", "type": "enum", "default": "attr",
								"inline": true, "compact": true, "inlineMinWidth": 70,
								"options": [["attr", "属性"], ["skill", "技能"]]},
							# 属性加成字段, 属性下拉含攻击, 生命, 法力, 防御, 速度, 暴击, 闪避, 暴伤, 反伤与技能伤害
							{"key": "key", "label": "属性", "type": "enum", "default": "atk",
								"inline": true, "compact": true, "inlineMinWidth": 100,
								"visibleIf": {"key": "type", "in": ["attr"]},
								# 属性枚举列表, 覆盖攻击, 生命, 法力, 防御, 速度, 暴击, 闪避, 暴伤, 反伤与技能伤害
								"options": [
									["atk", "攻击"], ["atkPct", "攻击%"],
									["maxHp", "生命"], ["maxHpPct", "生命%"],
									["maxMp", "法力"],
									["def", "防御"], ["defPct", "防御%"],
									["speed", "速度"], ["speedPct", "速度%"],
									["crit", "暴击"], ["dodge", "闪避"], ["critDamage", "暴伤"],
									["thorns", "反伤"], ["skillDamage", "技能伤害"],
								]},
							# 属性数值字段, 百分比属性填比例, 其余填点数
							{"key": "value", "label": "数值", "type": "float", "default": 0.0,
								"inline": true, "compact": true, "inlineMinWidth": 60,
								"visibleIf": {"key": "type", "in": ["attr"]},
								"hint": "带 % 的属性填比例，0.12 = 12%；其余填点数"},
							# 技能加成字段, 技能引用为 skills 表, 等级默认 1
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills",
								"inline": true, "compact": true, "inlineMinWidth": 110,
								"allowEmpty": false, "visibleIf": {"key": "type", "in": ["skill"]}},
							# 技能等级默认 1, 最低 1, 仅在类型为技能时显示
							{"key": "level", "label": "等级", "type": "int", "default": 1, "min": 1,
								"inline": true, "compact": true, "inlineMinWidth": 56,
								"visibleIf": {"key": "type", "in": ["skill"]}},
						]},
				],
			},
		],
	},
	# 技能表, 定义技能的分类, 索敌, 数值, 效果与资源消耗
	{
		# 技能表, 列表型数据, 整型主键自动分配, 引用目标为敌人或友方单位
		"id": "skills",
		"label": "技能",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/skills.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		# 分为基础, 索敌, 数值, 效果与消耗四组
		"idPrefix": "skillNew",
		"newName": "新技能",
		# 分组与基础组, 基础字段含类别枚举, 标签列表与权重
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 技能基础字段, 主键, 名称, 描述与类别枚举
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
					# 类别枚举, 普攻, 物理, 法术, 以及标签与权重
					{"key": "category", "label": "类别", "type": "enum", "options": [["basic", "普攻"], ["physical", "物理"], ["magic", "法术"]], "default": "physical"},
					{"key": "tags", "label": "标签", "type": "stringList", "hint": "一行一个，如 attack / flame"},
					{"key": "weight", "label": "权重", "type": "int", "default": 100},
					# 技能自身等级, 缺省 1, 最低 1
					{"key": "level", "label": "技能等级", "type": "int", "default": 1, "min": 1,
						"hint": "技能自身等级（最低 1）；主动释放时有效等级不低于它，角色配置/天赋/心法掌握更高时取最高"},
				],
			},
			# 索敌组, 目标, 目标阵营, 选敌模式, 覆盖形状与射程
			{
				"title": "索敌",
				"fields": [
					# 目标与目标阵营枚举, 取值敌方, 友方, 自身或全体
					{"key": "target", "label": "目标", "type": "enum", "options": [["enemy", "敌方"], ["ally", "友方"], ["self", "自身"], ["all", "全体"]], "default": "enemy"},
					{"key": "targetSide", "label": "目标阵营", "type": "enum", "options": [["enemy", "敌方"], ["ally", "友方"], ["self", "自身"], ["all", "全体"]], "default": "enemy"},
					# 选敌模式枚举, 覆盖选中单位, 同位置, 正前方, 血量攻击最高或最低, 各排各列等
					{"key": "mode", "label": "选敌模式", "type": "enum", "default": "selectedUnit", "options": [
						["selectedUnit", "选中单位"],
						["samePosition", "同位置"],
						["enemySlot1", "敌方 1 号位"],
						["directFront", "正前方"],
						["highestAttack", "攻击最高"],
						["highestHp", "生命最高"],
						["lowestHp", "生命最低"],
						["enemySlotN", "敌方第 N 位"],
						# 选敌模式后半部分, 各排, 各列与自身
						["firstRow", "首排"],
						["secondRow", "第二排"],
						["thirdRow", "第三排"],
						["middleRow", "中间排"],
						# 排与列的选项值, 支持首排, 第二排, 第三排, 中间排, 末排及各列
						["lastRow", "末排"],
						["firstColumn", "首列"],
						["secondColumn", "第二列"],
						["thirdColumn", "第三列"],
						["middleColumn", "中间列"],
						["lastColumn", "末列"],
						["self", "自身"],
					]},
					# 旧选敌字段, 有 mode 时以 mode 为准
					{"key": "targetMode", "label": "旧选敌字段", "type": "enum", "hint": "旧字段；有 mode 时以 mode 为准", "options": [["single", "单体"], ["allEnemies", "全体敌人"], ["randomEnemy", "随机敌人"], ["lowestHpEnemy", "最低血敌人"], ["lowestHpAlly", "最低血友方"]], "default": "single"},
					# 覆盖形状枚举, 点, 横排, 竖列, 十字, 斜十字, 菱形, 圆形, 矩形, 随机, 全体与连锁
					{"key": "shape", "label": "覆盖形状", "type": "enum", "default": "point", "options": [
						["point", "点"], ["row", "横排"], ["column", "竖列"], ["cross", "十字"], ["diagCross", "斜十字"],
						["diamond", "菱形"], ["circle", "圆形"], ["rect", "矩形"], ["random", "随机"], ["all", "全体"], ["chain", "连锁"],
					]},
					# 攻击基点, 范围半径, 格范围, 最大目标数, 射程上下限与连锁衰减
					{"key": "targetSlot", "label": "攻击基点", "type": "int", "default": 0, "hint": "0 = 自动"},
					{"key": "aoeRadius", "label": "范围半径", "type": "int", "default": 0},
					{"key": "gridRange", "label": "格范围", "type": "int", "default": 1},
					{"key": "maxTargets", "label": "最大目标数", "type": "int", "default": 1},
					{"key": "minRange", "label": "最小射程", "type": "int", "default": 0},
					{"key": "maxRange", "label": "最大射程", "type": "int", "default": 9},
					{"key": "chainDecay", "label": "连锁衰减", "type": "float", "default": 1.0},
				],
			},
			# 数值组, 攻击倍率, 固定值与冷却回合
			{
				"title": "数值",
				"fields": [
					# 攻击倍率, 固定值与冷却回合三个数值字段
					{"key": "power", "label": "攻击倍率", "type": "float", "default": 1.0},
					{"key": "flat", "label": "固定值", "type": "int", "default": 0},
					{"key": "cooldown", "label": "冷却回合", "type": "int", "default": 0},
				],
			},
			{
				# 效果与消耗组, 效果列表按类型显示倍率, 固定值或状态参数
				"title": "效果与消耗",
				"fields": [
					# 效果列表为结构体列表, 类型枚举含伤害, 真实伤害, 治疗与附加状态
					{"key": "effects", "label": "效果列表", "type": "structList", "itemLabel": "效果",
						"fields": [
							# 效果类型枚举, 不同取值下只显示对应参数
							{"key": "type", "label": "类型", "type": "enum", "default": "damage",
								"options": [["damage", "伤害"], ["trueDamage", "真实伤害"], ["heal", "治疗"], ["status", "附加状态"]]},
							# 伤害与治疗的倍率和固定值, 附加状态的状态名, 几率, 回合与层数
							{"key": "ratio", "label": "倍率", "type": "float", "default": 1.0,
								"visibleIf": {"key": "type", "in": ["damage", "trueDamage", "heal"]}},
							{"key": "flat", "label": "固定值", "type": "int", "default": 0,
								"visibleIf": {"key": "type", "in": ["damage", "trueDamage", "heal"]}},
							# 附加状态字段, 状态名, 触发几率, 持续回合与层数
							{"key": "status", "label": "状态名", "type": "string",
								"visibleIf": {"key": "type", "in": ["status"]}},
							{"key": "chance", "label": "触发几率", "type": "float", "default": 1.0,
								"visibleIf": {"key": "type", "in": ["status"]}},
							# 持续回合与层数, 只对附加状态类型显示
							{"key": "duration", "label": "持续回合", "type": "int", "default": 1,
								"visibleIf": {"key": "type", "in": ["status"]}},
							{"key": "stacks", "label": "层数", "type": "int", "default": 1,
								"visibleIf": {"key": "type", "in": ["status"]}},
						],
						"hint": "伤害/真伤/治疗读倍率+固定值；附加状态读状态名+几率+回合+层数"},
					# 资源消耗列表, 每项含资源类型与数量, 资源可选法力, 怒气或生命
					{"key": "costs", "label": "资源消耗", "type": "structList", "itemLabel": "消耗",
						"fields": [
							# 资源类型枚举与扣除数量, 数量最小为 0
							{"key": "resource", "label": "资源", "type": "enum", "default": "mp",
								"options": [["mp", "法力"], ["rp", "怒气"], ["hp", "生命"]]},
							{"key": "amount", "label": "数量", "type": "int", "default": 1, "min": 0},
						], "hint": "释放技能扣什么资源，扣多少"},
				],
			},
		],
	},
	# 状态表, 定义状态名称, 每回合数值, 叠加规则, 性质与表现
	{
		"id": "statuses",
		"label": "状态",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/statuses.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "statusNew",
		# 分为基础, 持续与叠加, 性质, 表现四组
		"newName": "新状态",
		"groups": [
			{
				# 基础组字段, 主键, 名称与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 持续与叠加组, 每回合数值, 最大层数与可叠加标记
				"title": "持续与叠加",
				"fields": [
					# 每回合结算数值, 最大层数与是否可叠加
					{"key": "tick", "label": "每回合数值", "type": "float", "default": 0.0},
					{"key": "maxStacks", "label": "最大层数", "type": "int", "default": 1},
					{"key": "stackable", "label": "可叠加", "type": "bool", "default": false},
				],
			},
			{
				# 性质组, 负面状态标记与速度降低数值
				"title": "性质",
				"fields": [
					{"key": "harmful", "label": "负面状态", "type": "bool", "default": true},
					{"key": "speedDown", "label": "速度降低", "type": "float", "default": 0.0},
					
					{"key": "immuneAll", "label": "免疫全部效果（旧字段，未接运行时）", "type": "bool", "default": false,
						"legacy": true},
				],
			},
			{
				# 表现组, 底色模式, 动效层与主色, 底色模式同时决定光晕颜色
				"title": "表现",
				"fields": [
					{"key": "visualBody", "label": "底色模式", "type": "enum", "default": "", "options": [
						["", "无"], ["petrify", "石化"], ["freeze", "冰冻"], ["frozen", "冻结"],
						["burn", "灼烧"], ["paralyze", "麻痹"], ["poison", "中毒"],
					]},
					# 动效层为字符串列表, 主色为十六进制颜色, 留空按模式默认
					{"key": "visualFx", "label": "动效层", "type": "stringList",
						"options": [["flame", "火焰"], ["ember", "余烬"], ["arc", "电弧"], ["flash", "闪光"],
							["jitter", "抖动"], ["bubble", "气泡"], ["shard", "碎片"]]},
					{"key": "visualTint", "label": "主色", "type": "string", "hint": "#rrggbb，不填按模式默认"},
				],
			},
		],
	},
	{
		# 敌人表, 以队伍为单位配置队长, 队员候选与抽取模式
		"id": "enemies",
		"label": "敌人",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/enemies.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"tagKey": "tag",
		"idPrefix": "teamNew",
		# 分为基础与队伍两组, 基础组含唯一标签
		"newName": "新队伍",
		"groups": [
			{
				# 基础组字段, 主键, 唯一标签, 名称与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 队伍组, 队长, 队员候选, 队员模式与随机数量范围
				"title": "队伍",
				"fields": [
					# 队长必上阵且不占队员名额, 世界里用队长立绘代表队伍
					{"key": "leader", "label": "队长", "type": "heroPick",
						"hint": "世界里显示的就是队长的立绘；队长必上阵，不占队员名额。点开下拉输入 id/tag/名称可定位"},
					# 队员候选列表, 固定模式全员上阵, 随机模式按数量范围抽取
					{"key": "members", "label": "队员候选", "type": "heroPickList",
						"hint": "列表每行一个角色下拉；固定模式全上，随机模式按下面数量抽"},
					# 队员模式枚举与随机数量范围, 范围字段用两个子键分别存上下限
					{"key": "memberMode", "label": "队员模式", "type": "enum",
						"options": [["fixed", "固定（候选全上）"], ["random", "随机（按数量抽）"]], "default": "fixed"},
					{"key": "memberRange", "label": "随机数量范围", "type": "intRange",
						"keys": ["memberMin", "memberMax"],
						"hint": "随机模式下每场从候选里抽的人数范围（不含队长）；只有选随机才显示"},
				],
			},
			{
				# 多播组暂留空, 波次字段隐藏保留, 结构未定表单不开放
				"title": "多播（暂留空）",
				"fields": [
					# 波次字段为隐藏的 json 数组, 本轮先留空不实现
					{"key": "waves", "label": "波次", "type": "json", "expect": "array", "minHeight": 90,
						"hidden": true,
						"hint": "打完一波立刻刷下一波，不离开战场；本轮先留空 [] 不实现（结构未定，表单暂不开放）"},
				],
			},
		],
	},
	# 精英表, 定义固定或随机精英队的成员, 交战模式与刷新天数
	{
		# 精英表, 列表型数据, 配置精英队的固定成员, 主动或被动交战
		"id": "elites",
		"label": "精英",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/elites.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"tagKey": "tag",
		"idPrefix": "eliteNew",
		# 分为基础与队伍两组, 基础组含唯一标签
		"newName": "新精英队",
		"groups": [
			{
				# 基础组字段, 主键, 唯一标签, 名称与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 队伍组, 队长, 队员, 成员模式, 随机范围, 交战模式与刷新天数
				"title": "队伍",
				"fields": [
					# 固定精英队的队长, 世界里以队长立绘代表队伍
					{"key": "leader", "label": "队长", "type": "heroPick",
						"hint": "固定精英队的队长；世界里以队长立绘代表队伍"},
					# 队员为 heroPickList, 每个成员都会刷到世界里
					{"key": "members", "label": "队员", "type": "heroPickList",
						"hint": "固定精英队的其他成员；每个成员都会刷到世界里"},
					# 成员模式枚举与随机数量范围
					{"key": "memberMode", "label": "成员模式", "type": "enum",
						"options": [["fixed", "固定（全员上阵）"], ["random", "随机（按数量抽）"]], "default": "fixed"},
					{"key": "memberRange", "label": "随机数量范围", "type": "intRange",
						"keys": ["memberMin", "memberMax"],
						"hint": "随机模式下每次刷出几人（队长必留，不含队长）"},
					# 交战模式枚举, 被动只打野怪或敌队, 主动会袭击靠近的玩家
					{"key": "engageMode", "label": "交战", "type": "enum", "default": "passive",
						"options": [["passive", "被动（只打野怪/敌队）"], ["active", "主动（玩家或野怪，取近）"]],
						"hint": "被动不打玩家；主动会袭击靠近的玩家"},
					# 刷新天数, 0 表示跟随地图模板默认, 大于 0 时覆盖
					{"key": "respawnDays", "label": "刷新天数", "type": "int", "default": 0,
						"hint": "0 = 跟随地图模板默认；大于 0 覆盖"},
				],
			},
		],
	},
	# 任务表, 定义任务名称, 描述, 目标, 接取条件与奖励
	{
		# 任务表, 列表型数据, 主键为字符串, 配置任务物品爆率倍率
		"id": "quests",
		"label": "任务",
		"group": "战斗与角色",
		"path": "res://Assets/Config/data/quests.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "string",
		"nameKey": "name",
		"idPrefix": "questNew",
		# 分为基础与目标奖励两组, 基础组含任务物品爆率倍率
		"newName": "新任务",
		"groups": [
			{
				# 基础组字段, 主键, 名称, 描述与任务物品爆率倍率
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "description", "label": "描述", "type": "text"},
					# 物品爆率倍率只对收集目标的原概率相乘, 1 表示不提升
					{"key": "lootChanceMultiplier", "label": "任务物品爆率倍率", "type": "float", "default": 1.0,
						"hint": "只对 collect 目标物品的原概率相乘；1 = 不提升，2 = 2 倍，最高概率 100%"},
				],
			},
			{
				# 目标与奖励组, 任务目标, 接取条件与任务奖励三种自定义结构
				"title": "目标与奖励",
				"fields": [
					# 任务目标列表, 下拉可输入 id, tag 或名称跳转到对应行
					{"key": "objectives", "label": "任务目标", "type": "questObjectives",
						"hint": "目标下拉里输入 id / tag / 名称会跳到对应行，列表不过滤；↑↓ 调整，回车确认。"},
					# 接取条件, 等级, 战斗力, 声望填数值, 角色与物品等下拉可跳转
					{"key": "conditions", "label": "接取条件", "type": "questConditions",
						"hint": "等级/战斗力/声望填数值；角色，技能，心法，物品下拉可输入 id / tag / 名称跳转。"},
					{"key": "rewards", "label": "任务奖励", "type": "questRewards",
						"hint": "金币等数值奖励填数量；物品，角色，技能，天赋，心法下拉可跳转；每项可单独配爆率。"},
				],
			},
		],
	},

	
	{
		# 物品表, 定义物品类别, 品质, 属性技能配置, 战斗用法与发放内容
		"id": "items",
		"label": "物品",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/items.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "int",
		"autoId": true,
		"nameKey": "name",
		# 名称键候选, 标签键与新建默认名
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"newName": "新物品",
		# 分为基础, 表现, 配置, 战斗使用, 发放, 旧字段六组
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 唯一标签, 名称, 类别, 品质, 价格与分类相关类型
					{"key": "id", "label": "编号", "type": "id", "hint": "int 主键；按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true, "hint": "游戏内显示的名字"},
					# 类别枚举, 覆盖角色, 装备, 技能, 法器, 天赋, 心法, 材料, 消耗品, 符文与图纸
					{"key": "category", "label": "类别", "type": "enum", "default": "character", "options": [
						["character", "角色"], ["equipment", "装备"], ["skill", "技能"],
						["artifact", "法器"], ["talent", "天赋"], ["heart", "心法"],
						["material", "材料"], ["consumable", "消耗品"], ["rune", "符文"],
						["blueprint", "图纸"],
					]},
					# 描述, 品质枚举取 1 到 7 对应白绿蓝紫橙红金
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "quality", "label": "品质", "type": "enum", "default": 1, "options": [
						[1, "白"], [2, "绿"], [3, "蓝"],
						[4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
					], "hint": "所有物品都有品质（颜色）：白绿蓝紫橙红金"},
					# 价格与装备类型, 装备类型只在类别为装备时显示
					{"key": "price", "label": "价格", "type": "int", "default": 0,
						"hint": "基础价格（金币）；0 = 未定价，背包详情显示 —"},
					{"key": "equipType", "label": "装备类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["accessory", "饰品"], ["armor", "护甲"], ["weapon", "武器"],
					], "visibleIf": {"key": "category", "in": ["equipment"]},
						"hint": "硬规则由槽位决定：饰品=项链/戒指/手镯；主手/副手=武器系；其余=护甲。无槽位的粗胚才手动填"},
					# 材料类型枚举, 矿石草药布料皮革等, 只在类别为材料时显示
					{"key": "materialType", "label": "材料类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["ore", "矿石"], ["herb", "草药"], ["cloth", "布料"],
						["leather", "皮革"], ["wood", "木材"], ["gem", "宝石"], ["thread", "线材"],
						["powder", "粉末"], ["parts", "零件"], ["container", "容器"],
						["stone", "石料"], ["other", "其他"],
					], "visibleIf": {"key": "category", "in": ["material"]},
						"hint": "只在类别=材料时出现；合成盒按它填格"},
					# 符文类型枚举, 雷风毒雾火攻霜寒眩晕等, 只在类别为符文时显示
					{"key": "runeType", "label": "符文类型", "type": "enum", "default": "", "options": [
						["", "（未设定）"], ["thunder", "雷符"], ["wind", "风符"], ["poison", "毒雾符"],
						["fire", "火攻符"], ["frost", "霜寒符"], ["stun", "眩晕符"], ["other", "其他"],
					], "visibleIf": {"key": "category", "in": ["rune"]},
						"hint": "只在类别=符文时出现；合成盒按它填格"},
				],
			},
			{
				# 表现组, 图标与立绘图片字段
				"title": "表现",
				"fields": [
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image"},
				],
			},
			{
				# 配置组, 属性, 技能, 心法, 天赋与装备的养成配置
				"title": "配置",
				"fields": [
					# 属性用数值映射, 技能, 心法, 天赋与装备用引用到等级的映射
					{"key": "stats", "label": "属性配置", "type": "numMap",
						"keys": ["atk", "maxHp", "def", "speed", "crit", "dodge", "critDamage", "maxMp"],
						"hint": "从下拉选属性键，右边填数值"},
					{"key": "skills", "label": "技能配置", "type": "refLevelMap", "ref": "skills", "hint": "左边选技能，右边填等级；只显示技能数据"},
					{"key": "heartMethods", "label": "心法配置", "type": "refLevelMap", "ref": "heartMethods", "hint": "左边选心法，右边填等级"},
					{"key": "talents", "label": "天赋配置", "type": "refLevelMap", "ref": "talents", "hint": "左边选天赋，右边填等级"},
					{"key": "equipment", "label": "装备配置", "type": "refLevelMap", "ref": "items", "refFilter": {"category": "equipment"}, "hint": "只显示物品表里的装备类；右边填等级"},
				],
			},
			{
				# 战斗使用组, 定义战斗物品类型, 目标, 距离, 形状与效果数值
				"title": "战斗使用",
				"fields": [
					# 战斗物品类型枚举, 非战斗物品, 药品, 武器暗器与符文
					{"key": "battleItemType", "label": "战斗物品类型", "type": "enum", "default": "", "options": [
						["", "非战斗物品"], ["medicine", "药品"], ["weapon", "武器暗器"], ["rune", "符文"],
					]},
					# 战斗目标, 释放距离, 覆盖形状与范围半径
					{"key": "battleTarget", "label": "目标", "type": "enum", "default": "ally", "options": [
						["self", "自身"], ["ally", "友方"], ["enemy", "敌方"],
					], "visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleRange", "label": "释放距离", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					# 覆盖形状枚举, 点, 横排, 竖列, 十字, 斜十字, 菱形, 圆形与矩形
					{"key": "battleShape", "label": "覆盖形状", "type": "enum", "default": "point", "options": [
						["point", "点"], ["row", "横排"], ["column", "竖列"], ["cross", "十字"],
						["diagCross", "斜十字"], ["diamond", "菱形"], ["circle", "圆形"], ["rect", "矩形"],
					], "visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					# 半径, 伤害倍率, 固定伤害等武器与符文字段
					{"key": "battleRadius", "label": "范围半径", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleDamageRatio", "label": "伤害倍率", "type": "float", "default": 1.0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					{"key": "battleDamageFlat", "label": "固定伤害", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["weapon", "rune"]}},
					# 治疗量与法力回复, 只对药品显示
					{"key": "battleHeal", "label": "治疗量", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["medicine"]}},
					{"key": "battleMp", "label": "法力回复", "type": "int", "default": 0,
						"visibleIf": {"key": "battleItemType", "in": ["medicine"]}},
					# 附加状态, 状态回合与状态层数, 仅战斗物品显示
					{"key": "battleStatus", "label": "附加状态", "type": "string", "default": "",
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleStatusRounds", "label": "状态回合", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					{"key": "battleStatusStacks", "label": "状态层数", "type": "int", "default": 1,
						"visibleIf": {"key": "battleItemType", "notEmpty": true}},
					# 旧战斗 json 字段, 仅隐藏保留做旧数据兼容
					{"key": "battleUse", "label": "旧战斗 JSON（兼容）", "type": "json", "expect": "object", "hidden": true,
						"hint": "仅旧存档/旧数据兼容；新物品一律用上面的结构化战斗字段，表单不再开放手写"},
				],
			},
			{
				# 发放组, 描述物品使用或开启后发放的内容结构
				"title": "发放",
				"fields": [
					# 发放内容为结构体, 按 type 分派角色, 装备, 技能, 天赋, 心法等字段
					{"key": "grant", "label": "发放内容", "type": "struct",
						"fields": [
							# 发放类型枚举, 含角色, 装备, 技能, 法宝, 天赋, 心法, 增益与揭示
							{"key": "type", "label": "类型", "type": "enum", "default": "",
								"options": [["", "（无）"], ["hero", "角色"], ["equipment", "装备"], ["skill", "技能"],
									["artifact", "法宝"], ["talent", "天赋"], ["heartMethod", "心法"],
									["buff", "增益"], ["reveal", "揭示"]]},
							# 角色引用与装备槽位枚举, 装备槽位只对装备类型显示
							{"key": "heroId", "label": "角色", "type": "ref", "ref": "heroes",
								"visibleIf": {"key": "type", "in": ["hero"]}},
							# 角色引用与装备槽位枚举, 装备槽位只对装备类型显示
							{"key": "slot", "label": "装备槽位", "type": "enum",
								"options": [["weapon", "主手武器"], ["weaponOff", "副手（盾/毒/符/暗器）"], ["helmet", "头盔"],
									["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
									["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
									["legs", "裤子"], ["boots", "靴子"],
									["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"]],
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							# 装备附带的技能与词条池, 以及角色发放的技能引用
							{"key": "skillIds", "label": "自带技能", "type": "stringList", "ref": "skills",
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							# 词条池与各类型发放目标的引用字段
							{"key": "affixPool", "label": "词条池", "type": "stringList", "ref": "affixes",
								"visibleIf": {"key": "type", "in": ["equipment"]}},
							# 技能, 法宝, 天赋, 心法四种发放目标引用, 各自按类型显示
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills",
								"visibleIf": {"key": "type", "in": ["skill"]}},
							{"key": "artifactId", "label": "法宝", "type": "ref", "ref": "artifacts",
								"visibleIf": {"key": "type", "in": ["artifact"]}},
							# 天赋与心法引用, 按发放类型显示对应字段
							{"key": "talentId", "label": "天赋", "type": "ref", "ref": "talents",
								"visibleIf": {"key": "type", "in": ["talent"]}},
							{"key": "heartId", "label": "心法", "type": "ref", "ref": "heartMethods",
								"visibleIf": {"key": "type", "in": ["heartMethod"]}},
							# 增益标识, 名称, 描述, 图标, 持续秒数与属性加成, 只对增益或揭示显示
							{"key": "buffId", "label": "增益标识", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff", "reveal"]}},
							# 增益的标识, 名称, 描述与图标, 揭示类型只用到标识和名称
							{"key": "name", "label": "增益名称", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff", "reveal"]}},
							{"key": "desc", "label": "增益描述", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff"]}},
							{"key": "icon", "label": "增益图标", "type": "string",
								"visibleIf": {"key": "type", "in": ["buff"]}},
							# 增益持续秒数与属性加成映射
							{"key": "durationSeconds", "label": "持续秒数", "type": "float", "default": 60.0,
								"visibleIf": {"key": "type", "in": ["buff"]}},
							{"key": "mods", "label": "属性加成", "type": "floatMap",
								"keys": ["atk", "maxHp", "def", "speed", "crit", "dodge", "critDamage",
									"skillDamage", "atkPct", "maxHpPct", "defPct", "speedPct"],
								"visibleIf": {"key": "type", "in": ["buff"]}},
						],
						"hint": "按类型只显示相关项：装备=槽位+自带技能+词条池；增益=标识/名称/持续/属性加成"},
				],
			},
			# 旧字段组, 保留已废弃的显示名, 阶, 合并键等 legacy 字段
			{
				"title": "旧字段（隐藏）",
				"fields": [
					# 旧显示名, 旧类别名, 阶, 最高阶, 最终形态, 合并键名与下一阶引用
					{"key": "displayName", "label": "旧显示名", "type": "string", "legacy": true},
					{"key": "categoryName", "label": "旧类别显示名", "type": "string", "legacy": true},
					{"key": "tier", "label": "阶", "type": "int", "default": 1, "legacy": true},
					{"key": "maxTier", "label": "最高阶", "type": "int", "default": 4, "legacy": true},
					{"key": "final", "label": "最终形态", "type": "bool", "default": false, "legacy": true},
					{"key": "mergeKey", "label": "合并键", "type": "string", "legacy": true},
					{"key": "mergeName", "label": "合并显示名", "type": "string", "legacy": true},
					# 下一阶引用同样是物品表自身
					{"key": "next", "label": "下一阶", "type": "ref", "ref": "items", "legacy": true},
				],
			},
		],
	},
	# 法器表, 定义法器的稀有度与效果结构
	{
		# 法器表, 列表型数据, 保存法器名称, 图标, 稀有度与效果
		"id": "artifacts",
		"label": "法器",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/artifacts.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "artifactNew",
		"newName": "新法器",
		# 分为基础与效果两组, 效果结构按类型配置数值
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 名称, 图标, 描述与稀有度
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "rarity", "label": "稀有度", "type": "int", "default": 1},
				],
			},
			{
				# 效果组, 效果类型枚举为回合护盾, 回合真伤与技能增伤
				"title": "效果",
				"fields": [
					{"key": "effect", "label": "效果", "type": "struct",
						"fields": [
							# 效果字段, type 枚举与 value 数值, 比例类填 0.12, 真伤填点数
							{"key": "type", "label": "类型", "type": "enum", "default": "skillDamage",
								"options": [["roundStartShield", "回合护盾"], ["roundStartDamage", "回合真伤"], ["skillDamage", "技能增伤"]]},
							{"key": "value", "label": "数值", "type": "float", "default": 0.0,
								"hint": "护盾/增伤是比例（0.12），真伤是点数（12）"},
						]},
				],
			},
		],
	},
	# 天赋词条表, 定义天赋的名称, 图标与属性加成
	{
		# 天赋词条表, 列表型数据, 保存名称, 描述与属性加成映射
		"id": "talents",
		"label": "天赋词条",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/talents.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "talentNew",
		"newName": "新天赋",
		# 分为基础与加成两组, 加成组用数值映射配置属性
		"groups": [
			{
				# 基础组字段, 主键, 名称, 图标与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 加成组, 属性加成映射支持攻击百分比, 速度百分比, 闪避与技能伤害
				"title": "加成",
				"fields": [
					{"key": "mods", "label": "属性加成", "type": "numMap",
						"keys": ["atkPct", "maxHpPct", "defPct", "speedPct", "crit", "dodge", "critDamage", "skillDamage"],
						"hint": "从下拉选属性键，右边填加成值"},
				],
			},
		],
	},
	# 心法表, 定义心法的节点上限, 匹配技能标签与节点池
	{
		# 心法表, 列表型数据, 保存名称, 图标, 节点上限与节点池
		"id": "heartMethods",
		"label": "心法",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/heartMethods.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "heartNew",
		"newName": "新心法",
		# 分为基础与节点池两组, 节点池每项由效果枚举与数值组成
		"groups": [
			{
				# 基础组字段, 主键, 名称, 图标, 描述, 节点上限与技能标签
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
					# 节点上限与匹配技能标签, 标签用于限定心法适配的技能
					{"key": "maxNodes", "label": "节点上限", "type": "int", "default": 1},
					{"key": "skillTag", "label": "匹配技能标签", "type": "string"},
				],
			},
			{
				# 节点池组, 每个节点含效果枚举, 增伤标签与数值
				"title": "节点池",
				"fields": [
					# 节点池为结构体列表, 效果可选技能增伤, 暴击, 攻击百分比等
					{"key": "nodePool", "label": "节点池", "type": "structList", "itemLabel": "节点",
						"fields": [
							# 效果枚举与增伤标签, 标签只在效果为技能增伤时显示
							{"key": "effect", "label": "效果", "type": "enum", "default": "skillDamage",
								"options": [["skillDamage", "技能增伤"], ["crit", "暴击"], ["atkPct", "攻击%"],
									["maxHpPct", "生命%"], ["defPct", "防御%"], ["thorns", "反伤"]]},
							# 增伤标签与数值, 标签如 flame 或 heal
							{"key": "tag", "label": "增伤标签", "type": "string",
								"visibleIf": {"key": "effect", "in": ["skillDamage"]},
								"hint": "如 flame / heal；只有技能增伤用"},
							{"key": "value", "label": "数值", "type": "float", "default": 0.0},
						]},
				],
			},
		],
	},
	# 词条表, 定义装备词条的属性加成与附魔用法
	{
		# 词条表, 列表型数据, 保存词条名称, 属性加成及附魔触发配置
		"id": "affixes",
		"label": "词条",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/affixes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "affixNew",
		"newName": "新词条",
		# 分为基础, 词条加成, 附魔用法三组
		"groups": [
			{
				# 基础组字段, 主键, 名称, 图标与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 词条加成组, 数值映射配置属性加成
				"title": "词条加成",
				"fields": [
					{"key": "mods", "label": "属性加成", "type": "numMap",
						"keys": ["atk", "maxHp", "def", "speed", "crit", "dodge", "thorns", "skillDamage"],
						"hint": "从下拉选属性键，右边填加成值"},
				],
			},
			{
				# 附魔用法组, 装备部位, 触发时机与附加技能列表
				"title": "附魔用法（留空 = 散装词条）",
				"fields": [
					# 装备部位枚举, 留空表示不绑定部位的散装词条
					{"key": "slot", "label": "装备部位", "type": "enum", "default": "",
						"options": [["", "（无 · 散装词条）"], ["weapon", "主手武器"], ["weaponOff", "副手武器"], ["helmet", "头盔"],
							["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
							["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
							["legs", "裤子"], ["boots", "靴子"],
							["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"]]},
					# 触发时机枚举, 攻击触发或受击触发, 没有附加技能时不触发
					{"key": "trigger", "label": "触发时机", "type": "enum", "default": "",
						"options": [["", "（无触发）"], ["attack", "攻击触发"], ["hit", "受击触发"]],
						"hint": "受击即反击；没有附加技能时不会触发，属性词条照常常驻"},
					# 附加技能列表, 每行一个技能引用与触发几率
					{"key": "skills", "label": "附加技能", "type": "structList", "itemLabel": "技能", "rowLayout": true,
						"hint": "一行一条，可添加删除，按顺序释放；伤害/吸血/治疗/状态全由技能自己定义。没有技能时不触发，属性词条照常常驻。反击只能作用原攻击者或自身",
						"fields": [
							# 每行技能与触发几率, 几率默认 0.3, 对每个命中目标独立判定
							{"key": "skillId", "label": "技能", "type": "ref", "ref": "skills", "allowEmpty": false},
							{"key": "chance", "label": "触发几率", "type": "float", "default": 0.3,
								"hint": "0~1，默认 0.3；每个命中目标对这条技能独立掷一次"},
							# 触发技能等级, 缺省 1 为基准, 最低 1
							{"key": "level", "label": "技能等级", "type": "int", "default": 1, "min": 1,
								"hint": "触发时按该等级释放；1 为基准，每高 1 级按战斗规则的技能每级加成放大"},
						]},
				],
			},
		],
	},
	# 装备基础属性表, 按装备类型与品级提供自动生成装备的模板
	{
		# 装备基础属性表, 列表型数据, 保存类型, 品级与基础属性数值映射
		"id": "equipBases",
		"label": "装备基础属性",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/equipBases.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新基础行",
		"groups": [
			# 基础组字段, 主键, 名称, 装备类型与品级枚举
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					# 名称提示为行标识, 装备类型对应武器, 护甲与饰品
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true,
						"hint": "行标识，如「武器·白」"},
					# 装备类型与品级枚举, 品级 1 到 7 对应白到金
					{"key": "equipType", "label": "装备类型", "type": "enum", "default": "armor", "options": [
						["weapon", "武器"], ["armor", "护甲"], ["accessory", "饰品"],
					]},
					{"key": "quality", "label": "品级", "type": "enum", "default": 1, "options": [
						[1, "白"], [2, "绿"], [3, "蓝"], [4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
					]},
					# 基础属性映射, 自动生成装备时按它取攻击, 生命, 防御等数值
					{"key": "stats", "label": "基础属性", "type": "numMap",
						"keys": ["atk", "maxHp", "def", "speed", "crit", "dodge", "critDamage", "thorns"],
						"hint": "自动生成装备用；从下拉选属性键，右边填数值"},
				],
			},
		],
	},
	{
		# 附魔配方表, 定义附魔产物, 所需图纸, 成功率与退料比例
		"id": "enchantRecipes",
		"label": "附魔配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/enchantRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "recipeNew",
		"newName": "新配方",
		# 分为基础与消耗两组, 基础组声明制作分类与产出附魔
		"groups": [
			{
				# 基础组字段, 主键, 名称, 标签, 所属分类, 产出附魔, 图纸与耗时
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					# 所属制作分类与产出附魔引用, 产出引用词条表
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "enchant"},
					{"key": "output", "label": "产出附魔（词条表）", "type": "ref", "ref": "affixes", "allowEmpty": false},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false},
					# 耗时, 成功率与失败退料比例, 成功率与退料取值 0 到 1
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 附魔配方可选炉, 铁砧, 织机, 符案或合成台
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
			{
				# 消耗组, 材料消耗为材料名到数量的映射
				"title": "消耗",
				"fields": [
					{"key": "cost", "label": "材料消耗", "type": "numMap",
						"keys": ["enchantDust"],
						"hint": "货币消耗，如 enchantDust（附魔尘）"},
				],
			},
		],
	},

	
	{
		# 制作分类表, 列表型数据, 定义制作页签的标识, 表名与排序
		"id": "craftDoors",
		"label": "制作门类",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/craftDoors.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"idType": "string",
		"nameKey": "name",
		"idPrefix": "doorNew",
		# 分组与基础字段, 分类 id 为稳定英文标识, table 指向对应配方表
		"newName": "新制作门类",
		"groups": [
			{
				# 基础组字段, 主键, 名称, 配方表名, 排序与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id", "hint": "稳定英文标识，配方和代码都按它认门类"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 配方表名决定该分类读取哪个 json 文件, 排序值小的页签在前
					{"key": "table", "label": "配方表名", "type": "string", "default": "craftRecipes",
						"hint": "对应 data/<表名>.json；已有门类填自己的表，新门类填 craft_recipes 即可"},
					{"key": "order", "label": "排序", "type": "int", "default": 0,
						"hint": "页签顺序，小的在前"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
		],
	},
	# 通用配方表, 定义不限定工作台的通用制作配方
	{
		# 通用配方表, 列表型数据, 定义跨分类使用的通用制作配方
		"id": "craftRecipes",
		"label": "通用配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/craftRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "recipeNew",
		"newName": "新通用配方",
		# 分为基础与配方两组, 基础组声明分类, 名称与描述
		"groups": [
			{
				# 基础组字段, 主键, 标签, 名称, 所属制作分类与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# door 引用制作分类表, 决定配方归入哪个制作页签
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors", "refKey": "id", "allowEmpty": false},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 产物, 材料, 图纸, 耗时, 成功率与失败退料
				"title": "配方",
				"fields": [
					# 产物与材料均为 物品到数量的映射, 图纸是产出的前提
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					# 制作耗时, 成功率与失败退料比例的取值范围都是 0 到 1
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 产出落点与能力名, 决定产物去向
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
					# 产出落点可选背包, 写进养成, 开启本场能力或写入装备
					{"key": "landing", "label": "产出落点", "type": "enum", "default": "bag", "options": [
						["bag", "放进背包"], ["meta", "写进养成（心法/法宝）"],
						["capability", "开启本场能力"], ["equipment", "写进装备（附魔）"],
					]},
					# capability 在落点为能力时填写, 值为对应工作台标识
					{"key": "capability", "label": "本场能力", "type": "string",
						"hint": "landing=capability 时填 furnace / anvil / loom / altar / synthTable"},
				],
			},
		],
	},
	{
		# 密炼配方表, 列表型数据, 定义密炼分类的配方与材料消耗
		"id": "alchemyRecipes",
		"label": "密炼配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/alchemyRecipes.json",
		"kind": KIND_LIST,
		# 表键配置与字段分组, 分为基础与配方两组
		"idKey": "id",
		"nameKey": "name",
		"newName": "新密炼配方",
		"groups": [
			{
				# 基础组字段, 主键, 标签, 名称, 所属制作分类与描述
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 所属制作分类引用, 默认归入 alchemy 分类
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "alchemy"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 产物, 材料, 图纸, 耗时, 成功率与失败退料
				"title": "配方",
				"fields": [
					# 产物与材料均为 物品到数量的映射, 图纸是产出的前提
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					# 制作耗时, 成功率与失败退料比例, 取值 0 到 1 之间
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 密炼配方不包含落点与产物词条池字段
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		# 锻造配方表, 列表型数据, 定义锻造分类的配方
		"id": "forgeRecipes",
		"label": "锻造配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/forgeRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新锻造配方",
		"groups": [
			# 分为基础与配方两组, 结构与通用配方一致
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 标签, 名称, 分类引用与描述
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "forge"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 产物, 材料, 图纸, 耗时, 成功率与工作台
				"title": "配方",
				"fields": [
					# 产物与材料均为 物品到数量的映射, 图纸是产出的前提
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					# 制作耗时, 成功率与失败退料比例, 取值 0 到 1 之间
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 锻造配方的可选工作台
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		# 裁缝配方表, 列表型数据, 定义裁缝分类的配方
		"id": "tailorRecipes",
		"label": "裁缝配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/tailorRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新裁缝配方",
		"groups": [
			# 分为基础与配方两组, 结构与通用配方一致
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 标签, 名称, 分类引用与描述
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "tailor"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 产物, 材料, 图纸, 耗时, 成功率与工作台
				"title": "配方",
				"fields": [
					# 产物与材料均为 物品到数量的映射, 图纸是产出的前提
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					# 制作耗时, 成功率与失败退料比例, 取值 0 到 1 之间
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 裁缝配方的可选工作台
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		# 符箓配方表, 列表型数据, 定义符箓分类的配方
		"id": "talismanRecipes",
		"label": "符箓配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/talismanRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新符箓配方",
		"groups": [
			# 分为基础与配方两组, 结构与通用配方一致
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 标签, 名称, 分类引用与描述
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "talisman"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 产物, 材料, 图纸, 耗时, 成功率与工作台
				"title": "配方",
				"fields": [
					# 产物与材料均为 物品到数量的映射, 图纸是产出的前提
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": false,
						"hint": "图纸是产出的唯一前提"},
					# 制作耗时, 成功率与失败退料比例, 取值 0 到 1 之间
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例"},
					# 工作台枚举, 符箓配方的可选工作台
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
				],
			},
		],
	},
	{
		# 合成配方表, 定义固定产物与自动生成装备两类合成配方
		"id": "synthRecipes",
		"label": "合成配方",
		"group": "物品与养成",
		"path": "res://Assets/Config/data/synthRecipes.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新合成配方",
		"groups": [
			# 分为基础与配方两组, 合成配方字段较多, 产出模式决定显示项
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 标签, 名称, 分类引用与描述
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 所属制作分类引用, 默认归入 synth 分类
					{"key": "door", "label": "门类", "type": "ref", "ref": "craftDoors",
						"refKey": "id", "allowEmpty": false, "default": "synth"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 配方组, 先声明产物模式, 再按模式显示固定产物或生成参数
				"title": "配方",
				"fields": [
					# 产物模式枚举, fixed 固定物品, generated 自动生成装备
					{"key": "outputMode", "label": "产物模式", "type": "enum", "default": "fixed", "options": [
						["fixed", "固定物品"], ["generated", "自动生成装备"],
					], "hint": "自动生成：只配名称基/槽位/词条池，品级按合成盒投入品质动态计算，属性与词条按品级自动匹配，不需要逐件配物品数据"},
					# 固定产物字段, 仅在固定物品模式下显示
					{"key": "output", "label": "产物", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量", "visibleIf": {"key": "outputMode", "in": ["fixed"]}},
					# 生成模式的名称基, 物品类型与装备槽位等参数
					{"key": "genName", "label": "名称基", "type": "string",
						"hint": "拼接用称呼：装备=前缀·名称基·后缀；非装备=直接用名称基",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					# 物品类型枚举, 只有装备需要槽位与词条池
					{"key": "genCategory", "label": "物品类型", "type": "enum", "default": "equipment", "options": [
						["equipment", "装备"], ["consumable", "消耗品"], ["material", "材料"], ["rune", "符文"],
					], "hint": "生成物的类型；只有装备需要装配位置与词条池，其余类型只用名称/图标（没有品级概念）",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					# 装备槽位枚举, 装备类型由槽位硬性决定
					{"key": "genSlot", "label": "装备槽位", "type": "enum", "default": "armor", "options": [
						["weapon", "主手武器"], ["weaponOff", "副手（盾/毒/符/暗器）"], ["helmet", "头盔"],
						["shoulderL", "左肩甲"], ["shoulderR", "右肩甲"], ["armor", "胸甲"],
						["gloveL", "左手套"], ["gloveR", "右手套"], ["belt", "腰带"],
						["legs", "裤子"], ["boots", "靴子"],
						["necklace", "项链"], ["ring", "戒指"], ["bracelet", "手镯"],
					], "hint": "装备类型由槽位硬性决定：饰品=项链/戒指/手镯；主手/副手=武器系；其余=护甲",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					# 特殊标识供任务或事件按 tag 识别, 非装备类型必填
					{"key": "genTag", "label": "特殊标识", "type": "string",
						"hint": "特殊机制识别用（任务/对话/事件按它查数量与扣除，如 pass_exit）；非装备必填",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					# 品质浮动与图标, 装备品级以投入品质均值为上限向下浮动
					{"key": "qualitySpread", "label": "品质浮动", "type": "int", "default": 2,
						"hint": "装备品级=投入品质平均值（四舍五入，封顶金）为上限，往下随机最多掉这么多档，且不低于投入物品最低品质",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					{"key": "genIcon", "label": "图标", "type": "icon",
						"visibleIf": {"key": "outputMode", "in": ["generated"]}},
					# 生成装备的词条池, 留空则使用全部散装词条
					{"key": "genAffixPool", "label": "词条池", "type": "stringList", "ref": "affixes",
						"hint": "留空=全部散装词条；只对装备生效，带部位的附魔词条不进随机池",
						"visibleIf": [{"key": "outputMode", "in": ["generated"]},
							{"key": "genCategory", "in": ["equipment"]}]},
					# 固定材料与合成盒类型配置, 合成盒类型决定格位规则
					{"key": "materials", "label": "材料", "type": "refLevelMap", "ref": "items", "refKey": "tag",
						"hint": "选物品，右边填数量"},
					# 合成盒类型列表, 每格定义类型, 子类, 品质要求与阈值
					{"key": "components", "label": "合成盒类型", "type": "craftComponents", "default": [],
						"hint": "每个类型格一条：类型（装备/材料/符文…）→ 子类（装备类型/材料类型/符文类型，按类型出现）+ 品质要求（0=不限，放入物品品质不得低于该档）+ 阈值。每格积分=该类型物品品质合计（白1…金7），越接近阈值单格成功率越高，超过快速衰减；总成功率=各格相加封顶100%，阈值为 0 时用下面配方级 qualityThreshold"},
					{"key": "blueprint", "label": "所需图纸", "type": "ref", "ref": "items", "refKey": "tag",
						"refFilter": {"category": "blueprint"}, "allowEmpty": true,
						"hint": "合成门图纸不需要学习，可留空"},
					# 合成耗时, 成功率, 失败惩罚额度与退料比例
					{"key": "durationSeconds", "label": "耗时（秒）", "type": "float", "default": 1.0},
					{"key": "successChance", "label": "制作成功率", "type": "float", "default": 1.0,
						"hint": "0~1；0 必失败，1 必成功；合成盒类型配方不读这个值"},
					# 失败惩罚额度按比例随机删除投入物品, 其余退回背包
					{"key": "failPenalty", "label": "失败惩罚额度", "type": "float", "default": 0.3,
						"hint": "合成盒合成失败时，投入物品按该比例随机删除（0.3=30%），其余退回背包；只对配了合成盒类型的配方生效"},
					{"key": "refundRatio", "label": "失败退料比例", "type": "float", "default": 1.0,
						"hint": "0~1；失败时退还的材料比例（合成盒类型配方改用失败惩罚额度）"},
					# 工作台枚举与产出落点, 合成产物可放进背包或开启能力
					{"key": "workbench", "label": "工作台", "type": "enum", "default": "none", "options": [
						["none", "无"], ["furnace", "炉"], ["anvil", "铁砧"],
						["loom", "织机"], ["altar", "符案"], ["synthTable", "合成台"],
					]},
					# 产出落点枚举与能力名, 落点为能力时填工作台标识
					{"key": "landing", "label": "产出落点", "type": "enum", "default": "bag", "options": [
						["bag", "放进背包"], ["meta", "写进养成（心法/法宝）"],
						["capability", "开启本场能力"],
					]},
					{"key": "capability", "label": "本场能力", "type": "string",
						"hint": "landing=capability 时填 furnace / anvil / loom / altar / synthTable"},
					# 品质点数阈值与爆点衰减, 超过阈值每点扣成功率
					{"key": "qualityThreshold", "label": "品质点数阈值", "type": "int", "default": 0,
						"hint": "合成门：合成盒类型格没单独配 threshold 时的缺省阈值；旧固定材料配方按 Σ(品质×数量) 算。0=不启用，退回制作成功率"},
					{"key": "qualityBustPenalty", "label": "爆点衰减/点", "type": "float", "default": 0.35,
						"hint": "超过阈值的每 1 点扣多少成功率；0.35 表示超 1 点 65%，超 2 点 30%，超 3 点 0%"},
					# 点数不足时的保底成功率, 以及产物词条池配置
					{"key": "qualityMinChance", "label": "点数不足保底", "type": "float", "default": 0.05,
						"hint": "点数低于阈值时的最低成功率，随接近阈值线性升到 100%"},
					{"key": "affixPool", "label": "产物词条池", "type": "stringList", "default": [], "ref": "affixes",
						"hint": "合成出的装备从该池随机抽词条（条数按品质：白0/绿蓝2/紫橙3/红4/金5）；留空沿用物品定义 affix_pool"},
				],
			},
		],
	},

	
	{
		# 掉落池表, 字典型表, 数据由专用掉落编辑器维护
		"id": "loot",
		"label": "掉落池",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/loot.json",
		"kind": KIND_DICT,
		"editor": "loot",
		"newKey": "newPool",
		"groups": [],
	},
	# 挖掘类型表, 定义挖掘物的类型标识与图标
	{
		# 挖掘类型表, 列表型数据, 定义挖掘物的分类标识, 图标与描述
		"id": "dig",
		"label": "挖掘类型",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/digTypes.json",
		"kind": KIND_LIST,
		# 主键与名称键配置, 名称候选取 name 或 tag
		"idKey": "id",
		"nameKey": "name",
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"idPrefix": "digNew",
		"newName": "新挖掘类型",
		"groups": [
			{
				"title": "基础",
				# 基础组字段, 主键, 名称, 唯一 tag, 图标与描述
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "tag", "label": "标识", "type": "string", "hint": "唯一索引；留空不自动生成，按显示名称识别"},
					{"key": "icon", "label": "图标", "type": "icon"},
					# 描述文本, 挖掘类型只保存身份与展示信息
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
		],
	},
	{
		# 挖掘表, 定义可挖物的品级, 区域等级, 产出与刷新天数
		"id": "digLevels",
		"label": "挖掘",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/digLevels.json",
		"kind": KIND_LIST,
		# 名称键候选为 name 与 tag, tagKey 指定标签字段
		"idKey": "id",
		"nameKey": "name",
		"nameKeys": ["name", "tag"],
		"tagKey": "tag",
		"idPrefix": "digLevelNew",
		"newName": "新挖掘数据",
		"groups": [
			{
				# 基础组字段, 主键, 名称, 类型引用, 品级与区域等级范围
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 类型引用挖掘类型表的 tag, 留空时按名称识别
					{"key": "type", "label": "类型", "type": "ref", "ref": "dig", "refKey": "tag",
						"allowEmpty": false,
						"hint": "引用「挖掘类型」表；下拉按该表 tag（tag 空则自动取名称）"},
					{"key": "quality", "label": "品级", "type": "enum", "default": 1,
						"options": [[1, "白"], [2, "绿"], [3, "蓝"], [4, "紫"], [5, "橙"], [6, "红"], [7, "金"]],
						"hint": "品级决定透视光晕颜色，颜色固定，不再单独选"},
					# 区域等级范围, 按当地怪物等级匹配可挖物的等级下限与上限
					{"key": "levelRange", "label": "区域等级", "type": "intRange",
						"keys": ["levelMin", "levelMax"], "minValue": 1, "maxValue": 99,
						"hint": "下限 - 上限，按当地怪物等级匹配"},
				],
			},
			{
				# 产出组, 定义内容模式, 盒内内容, 挖掘次数与刷新天数
				"title": "产出",
				"fields": [
					{"key": "outputMode", "label": "内容模式", "type": "enum", "default": "fixed",
						"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按概率）"]]},
					{"key": "outputs", "label": "盒内内容", "type": "gatherOutputs",
						"ref": "items", "refKey": "tag", "default": [],
						"hint": "每条内容：物品下拉 + 概率 + 数量固定/随机；品级看上一条"},
					{"key": "hits", "label": "挖掘次数", "type": "int", "default": 1,
						"hint": "同一个格子要挖够几次才出货；1 = 一次就出"},
					# 刷新天数, 0 表示挖空后不再刷新
					{"key": "respawnDays", "label": "刷新天数", "type": "int", "default": 3,
						"hint": "挖空后过多少个游戏内天数重新有货；0 = 不刷新"},
					# 旧版掉落池与抽取上下限字段, 仅隐藏保留做旧地图兼容
					{"key": "loot", "label": "旧掉落池", "type": "ref", "ref": "loot", "allowEmpty": true, "hidden": true,
						"hint": "旧地图兼容；有内容列表时优先用内容列表"},
					# 旧版抽取数量范围与光晕颜色, 隐藏字段不再开放编辑
					{"key": "lootCountMin", "label": "旧抽取下限", "type": "int", "default": 1, "hidden": true},
					{"key": "lootCountMax", "label": "旧抽取上限", "type": "int", "default": 1, "hidden": true},
					{"key": "glowColor", "label": "旧光晕颜色", "type": "string", "hidden": true},
				],
			},
		],
	},
	{
		# 地图表, 定义旧探索地图的模式, 网格, 卡池与节点
		"id": "maps",
		"label": "地图（旧探索）",
		"group": "掉落与地图",
		"path": "res://Assets/Config/data/maps.json",
		"kind": KIND_LIST,
		# 地图分为基础, 网格, 卡池, 节点四组
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "mapNew",
		"newName": "新地图",
		"groups": [
			{
				# 基础组字段, 主键, 名称, 模式枚举, 描述, 背景与等级
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 模式枚举支持旧扫描, 旧路线与节点图三种
					{"key": "mode", "label": "模式", "type": "enum", "default": "scan", "options": [["scan", "旧扫描"], ["route", "旧路线"], ["graph", "节点图"]]},
					{"key": "desc", "label": "描述", "type": "text"},
					{"key": "bg", "label": "背景图", "type": "image"},
					{"key": "level", "label": "等级", "type": "int", "default": 1},
				],
			},
			{
				# 网格组, 宽高, 起点格索引, 扫描半径与最大体力
				"title": "网格",
				"fields": [
					{"key": "width", "label": "宽", "type": "int", "default": 6},
					{"key": "height", "label": "高", "type": "int", "default": 7},
					{"key": "start", "label": "起点格", "type": "intList", "default": [0, 6], "min": 0, "max": 999, "hint": "格子索引，一行一个数字"},
					{"key": "scanRadius", "label": "扫描半径", "type": "int", "default": 1},
					{"key": "maxEnergy", "label": "最大体力", "type": "int", "default": 10},
				],
			},
			# 卡池组, 普通, 精英, 首领敌人池与怪物点名列表
			{
				"title": "卡池",
				"fields": [
					# 各类敌人池引用 enemies 表, 掉落池引用 loot 表
					{"key": "enemyPool", "label": "普通敌人", "type": "refList", "ref": "enemies"},
					{"key": "elitePool", "label": "精英敌人", "type": "refList", "ref": "enemies"},
					{"key": "bossPool", "label": "首领", "type": "refList", "ref": "enemies"},
					{"key": "roster", "label": "怪物点名", "type": "refList", "ref": "enemies"},
					{"key": "loot", "label": "掉落池", "type": "ref", "ref": "loot", "allowEmpty": false, "default": "battleCommon"},
				],
			},
			{
				# 节点组, 节点权重映射与节点表, 节点表描述图结构的坐标与后继
				"title": "节点",
				"fields": [
					{"key": "nodeWeights", "label": "节点权重", "type": "numMap",
						"keys": ["battle", "elite", "treasure", "rest", "buff", "abyss"],
						"hint": "从下拉选节点类型，右边填权重"},
					{"key": "nodes", "label": "节点表", "type": "structList", "itemLabel": "节点",
						"fields": [
							# 节点字段, 节点 id, 类型枚举, 坐标与后续节点列表
							{"key": "id", "label": "节点ID", "type": "string"},
							{"key": "type", "label": "类型", "type": "enum", "default": "battle",
								"options": [["start", "起点"], ["end", "终点"], ["battle", "遭遇"], ["elite", "精英"],
									["boss", "首领"], ["reward", "宝藏"], ["treasure", "宝藏（旧）"], ["rest", "休整"],
									["shop", "商店"], ["upgrade", "升级"], ["dialogueTraveler", "迷路的旅人"],
									["dialogueShrine", "低语神龛"], ["teleportRandom", "随机传送"], ["teleportChoice", "选择传送"]]},
							# 节点坐标与后继节点 id 列表, 坐标决定节点图上的位置
							{"key": "x", "label": "X", "type": "int", "default": 0},
							{"key": "y", "label": "Y", "type": "int", "default": 0},
							{"key": "next", "label": "后续节点", "type": "stringList", "hint": "一行一个节点ID"},
						]},
				],
			},
		],
	},

	
	{
		# 建筑表, 定义场景建筑的外观, 交互触发与进入的场景
		"id": "buildings",
		"label": "建筑",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/buildings.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "buildingNew",
		"newName": "新建筑",
		# 分基础, 交互, 进入三组, 逐组定义建筑字段
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 基础字段, 主键, 名称, 场景变体名, 图标与立绘
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "variant", "label": "场景变体", "type": "string", "hint": "对应 art/world/props/<variant>.webp；城堡写 town"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按 variant 用默认图"},
					# 立绘尺寸与偏移四个隐藏字段, 由交互画布写回
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按默认高度和宽度上限自动算"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，占地/交互圈跟同一尺寸"},
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					# 描述文本, 以及交互组的触发方式与半径设定
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "交互",
				"fields": [
					# 触发方式枚举, 支持进入, 按键与鼠标点击
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse",
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "外圈半径；在下方交互画布用「可交互半径」刷子点格子调整"},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "内圈半径；在下方交互画布用「交互半径」刷子点格子调整"},
					# 交互半径与点选半径, 交互设定为画布写入的隐藏 json
					{"key": "interact", "label": "交互设定", "type": "json", "expect": "object", "hidden": true},
				],
			},
			{
				"title": "进入",
				"fields": [
					# 进入组的场景模式与场景 id, 决定建筑交互后进入哪个场景
					{"key": "sceneMode", "label": "场景模式", "type": "enum", "default": "fixed",
						"options": [["fixed", "固定场景"], ["random", "随机场景"]]},
					{"key": "sceneId", "label": "场景 id", "type": "string",
						"hint": "默认值。随机地图面板里选固定/随机后，这一格会变成 Room 文件夹或 MapData 文件夹的下拉，按图覆盖。"},
				],
			},
			{
				"title": "住户",
				"fields": [
					# 建筑模型 NPC 列表: 引用人物表, 名单内的 NPC 才能进这栋建筑
					{"key": "npcs", "label": "NPC 列表", "type": "refList", "ref": "npcs",
						"hint": "建筑模型绑定的 NPC（引用人物表）；名单内的 NPC 可进这栋建筑，进屋后在屋名单 +1；随机地图里给建筑元素选的「附加NPC」会写进这一实例的 npcs。"},
				],
			},
		],
	},
	{
		# 副本表, 随机地图「洞」模块的元素数据源: 任意外观的副本入口, 字段仿建筑表
		"id": "caves",
		"label": "副本",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/caves.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "caveNew",
		"newName": "新副本",
		# 分基础, 交互, 进入三组, 逐组定义副本周字段
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "variant", "label": "场景变体", "type": "string",
						"hint": "用作世界键 cave:<variant>；空时退回 ID"},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "sprite", "label": "立绘", "type": "image",
						"hint": "洞/副本入口的外观，可选任意图；空=按 variant 用默认图"},
					# 立绘尺寸与偏移四个隐藏字段, 由交互画布写回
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
					# 副本入口进入的目标场景, 与建筑表同口径
					{"key": "sceneMode", "label": "场景模式", "type": "enum", "default": "fixed",
						"options": [["fixed", "固定场景"], ["random", "随机场景"]]},
					{"key": "sceneId", "label": "场景 id", "type": "string",
						"hint": "副本入口进入的场景或地图 id"},
				],
			},
		],
	},
	{
		# 资源表, 定义矿洞, 资源点与景物类场景物件的产出
		"id": "resources",
		"label": "资源",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/resources.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "resourceNew",
		"newName": "新资源",
		# 分为基础, 交互, 产出三组, 基础组声明场景类型与立绘
		"groups": [
			{
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					# 场景类型枚举, 区分景物, 矿洞, 资源点, 山石与山脉
					{"key": "kind", "label": "场景类型", "type": "enum", "default": "prop",
						"options": [["prop", "景物（树/山石等）"], ["mine", "矿洞"], ["resource", "资源点"],
							["rock", "山石"], ["mountain", "山脉"]]},
					{"key": "resource", "label": "资源键", "type": "string",
						"hint": "对应地图物件的 resource：gold/sawmill/ore/crystal/herb；留空=通用行（同类型都吃它）",
						"visibleIf": {"key": "kind", "in": ["mine", "resource"]}},
					# 资源键与场景变体用于匹配世界物件, 留空表示通用行
					{"key": "variant", "label": "场景变体", "type": "string",
						"hint": "对应世界物件的 variant（如 rockery）；留空=该类型的通用行"},
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按默认图"},
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按默认高度和宽度上限自动算"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，占地/交互圈跟同一尺寸"},
					# 立绘尺寸与偏移隐藏字段, 以及描述文本
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				# 交互组, 触发方式与交互半径等隐藏设定
				"title": "交互",
				"fields": [
					# 交互触发方式三分支, 半径与交互设定由画布写入
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse",
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "外圈半径；在下方交互画布用「可交互半径」刷子点格子调整"},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true,
						"hint": "内圈半径；在下方交互画布用「交互半径」刷子点格子调整"},
					{"key": "interact", "label": "交互设定", "type": "json", "expect": "object", "hidden": true},
				],
			},
			# 产出组, 用采集产出列表配置矿洞与资源点的掉落
			{
				"title": "产出",
				"fields": [
					{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items",
						"extraCandidates": [{"key": "gold", "label": "金币（货币）"}],
						"hint": "矿洞/资源点/山石产出（草药，伐木走各自的采集表）。每条可选 固定/动态：固定=必出；动态=按产出几率随机，可能不产出；物品选「金币（货币）」则发金币",
						# 产出项可选固定或按几率, 支持金币作为额外候选
						"visibleIf": {"key": "kind", "in": ["mine", "resource", "prop", "rock", "mountain"]}},
				],
			},
		],
	},
	{
		# 草药采集表, 单例数据, 定义草药采集的立绘与几率产出池
		"id": "herbNodes",
		"label": "草药采集",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/herbNodes.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{"title": "基础", "fields": [
				# 基础组字段, 主键, 名称, 立绘与四个隐藏尺寸字段
				{"key": "id", "label": "编号", "type": "id"},
				{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				{"key": "sprite", "label": "立绘", "type": "image"},
				{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true},
				{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true},
				{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "hidden": true},
				{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "hidden": true},
				# 描述文本, 下面几率池组定义固定的或逐项判定的产出
				{"key": "desc", "label": "描述", "type": "text"},
			]},
			# 几率池组, 产出模式可选固定必出或随机逐项判定
			{"title": "几率池", "fields": [
				{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
					"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按几率判定）"]],
					"hint": "草药是 WOW 式几率池：随机模式下每次采集逐条按「产出几率」判定，所有产出都可能出现；几率全部在本表设定"},
				# 产出列表, 每条含物品, 出现几率, 数量固定或随机上下限
				{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items", "refKey": "tag",
					"hint": "每条：物品 + 出现几率 + 数量固定/随机与上下限；所有条目共同组成草药采集池"},
			]},
		],
	},
	{
		# 伐木采集表, 单例数据, 结构与草药采集表一致
		"id": "woodNodes",
		"label": "伐木采集",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/woodNodes.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "name",
		"groups": [
			{"title": "基础", "fields": [
				# 基础组字段, 主键, 名称, 资源点立绘与隐藏尺寸字段
				{"key": "id", "label": "编号", "type": "id"},
				{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				{"key": "sprite", "label": "立绘", "type": "image",
					"hint": "资源点（伐木场）用的立绘；森林树外观按格哈希轮换，不走这里"},
				{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true},
				{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true},
				{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "hidden": true},
				{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "hidden": true},
				# 描述文本, 以及几率池组的产出模式与产出列表
				{"key": "desc", "label": "描述", "type": "text"},
			]},
			{"title": "几率池", "fields": [
				# 产出模式枚举, 固定必出或随机逐项按几率判定
				{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
					"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐项按几率判定）"]],
					"hint": "伐木与草药同一机制：随机模式下每次采集逐条按「产出几率」判定，所有产出都可能出现；几率全部在本表设定"},
				{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items", "refKey": "tag",
					"hint": "每条：物品 + 出现几率 + 数量固定/随机与上下限；所有条目共同组成伐木采集池"},
			]},
		],
	},
	{
		# 场景物体表, 定义山石等世界物件的默认外观与占地方格
		"id": "sceneObjects",
		"label": "场景物体",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/sceneObjects.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "sceneNew",
		"newName": "新场景物体",
		# 分为基础与占地两组, 基础组列出可管理的物体键
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 基础字段, 主键, 名称, 场景物体键, 图标, 立绘与描述
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "worldKey", "label": "场景物体键", "type": "enum", "default": "mountain:big",
						# 场景物体键枚举, 每种山石或石阵对应一个键
						"options": [
							["mountain:big", "山脉（大山）"],
							["mountain:small", "山丘（小）"],
							["rock:group", "石堆"],
							["rock:one", "单石"],
							["prop:rockery", "假山"],
							["prop:rockFormation", "石阵"],
							["prop:rocksA", "山石"],
							["prop:bushRock", "石丛"],
						# 同一个键只允许一行, 重复时后一行只覆盖外观与尺寸
						],
						"hint": "决定这一行管世界里的哪一种山石；一个键只能有一行（两行同键时后一行只覆盖立绘与尺寸，红格仍归前一行）。"},
					{"key": "icon", "label": "图标", "type": "icon"},
					# 图标与立绘, 留空时按物体键使用运行时默认图
					{"key": "sprite", "label": "立绘", "type": "image", "hint": "场景里用的图；空=按物体键用默认图"},
					{"key": "artWidth", "label": "立绘宽", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；0/空=按运行时默认尺寸"},
					{"key": "artHeight", "label": "立绘高", "type": "float", "hidden": true,
						"hint": "画布「立绘尺寸」写回；运行时按这个尺寸画，红格跟同一尺寸"},
					{"key": "artOffsetX", "label": "立绘偏移 X", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 X」写回：整张立绘横向偏移的像素（正=往右），只影响这一行"},
					{"key": "artOffsetY", "label": "立绘偏移 Y", "type": "float", "step": 1, "hidden": true,
						"hint": "画布底部「立绘偏移 Y」写回：整张立绘纵向偏移的像素（正=往下），只影响这一行"},
					# 描述文本, 占地组存放触发布尔格与可走通道设定
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "占地",
				"fields": [
					# 占地组隐藏字段, 触发方式, 交互半径与占地设定 json
					{"key": "trigger", "label": "触发方式", "type": "enum", "default": "mouse", "hidden": true,
						"options": [["enter", "进入触发"], ["key", "按键触发"], ["mouse", "鼠标点击触发"]]},
					{"key": "interactRange", "label": "可交互半径", "type": "float", "step": 1, "hidden": true},
					{"key": "clickRange", "label": "交互半径", "type": "float", "step": 1, "hidden": true},
					# 占地设定为画布写入的 json, 红格不可走, 蓝格为可走通道
					{"key": "interact", "label": "占地设定", "type": "json", "expect": "object", "hidden": true,
						"hint": "画布里刷的红格=不可走，蓝格=可走通道；一格都没刷=沿用运行时自动占地"},
				],
			},
		],
	},
	{
		# 宝箱表, 定义宝箱外观图标与打开时的产出列表
		"id": "chests",
		"label": "宝箱",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/chests.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"idPrefix": "chestNew",
		"newName": "新宝箱",
		# 分为基础与产出两组, 基础组只有标识与外观描述
		"groups": [
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 名称, 图标与描述文本
					{"key": "id", "label": "编号", "type": "id"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "icon", "label": "图标", "type": "icon"},
					{"key": "desc", "label": "描述", "type": "text"},
				],
			},
			{
				"title": "产出",
				"fields": [
					# 产出模式默认随机逐条判定, 条目未设模式时采用它
					{"key": "mode", "label": "产出模式", "type": "enum", "default": "random",
						"options": [["fixed", "固定（列表必出）"], ["random", "随机（逐条按几率判定）"]],
						"hint": "条目没单独设固定/动态时用它；与采集点同一口径，开箱逐条判定"},
					# 产出列表, 开启时按几率产出, 可加入金币候选
					{"key": "outputs", "label": "产出列表", "type": "gatherOutputs", "ref": "items",
						"extraCandidates": [{"key": "gold", "label": "金币（货币）"}],
						"hint": "打开时逐条按几率产出；物品选「金币（货币）」则发金币"},
				],
			},
		],
	},
	{
		# 人物表, 定义 NPC 的性格, 立绘朝向, 对话与直接触发事件
		"id": "npcs",
		"label": "人物",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcs.json",
		# 字段分为基础, 立绘, 对话与行为三组
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新人物",
		"groups": [
			{
				# 基础组字段, 主键, 标识, 名称, 描述与性格枚举
				"title": "基础",
				"fields": [
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "旧字符串标记（只作标识保留，不参与索引；人物身份按编号 id）"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "desc", "label": "描述", "type": "text"},
					# 性格枚举, 影响对话文本与行为表现
					{"key": "personality", "label": "性格", "type": "enum", "default": "default",
						"options": [["default", "默认"], ["kind", "和善"], ["grumpy", "暴躁"], ["rogue", "泼皮"], ["shrewd", "精明"]]},
				],
			},
			{
				# 立绘组, 立绘图片与朝向枚举, 决定行走时是否镜像
				"title": "立绘",
				"fields": [
					{"key": "portrait", "label": "立绘", "type": "image"},
					{"key": "artFace", "label": "立绘朝向", "type": "enum", "default": "left",
						"options": [["left", "向左"], ["right", "向右"]],
						"hint": "立绘原图的朝向，缺省 = 向左；往右走时按它决定是否镜像"},
				],
			},
			{
				# 对话与行为组, 指定对话文件 id 或直接触发商店与传授
				"title": "对话与行为",
				"fields": [
					# 对话文件 id 对应 data/dialogues 下同名 json
					{"key": "dialogue", "label": "对话", "type": "string",
						"hint": "对话文件 id（Assets/Config/data/dialogues/<id>.json）"},
					# 直接触发枚举, 配置后跳过对话直接打开商店或传授
					{"key": "directTrigger", "label": "直接触发", "type": "enum",
						"options": [["", "（无）"], ["openShop", "打开商店"], ["openTeach", "打开传授"]],
						"hint": "配了就不走对话，直接执行该事件"},
					{"key": "ai", "label": "AI 模板", "type": "aiGraph", "hint": "留空使用通用默认 AI；列表来自 Assets/Config/ai 的 JSON"},
				],
			},
		],
	},
	{
		# NPC 商店表, 定义商店编号与商品列表
		"id": "npcShops",
		"label": "NPC 商店",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcShops.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新商店",
		"groups": [
			# 分为基础与商品两组, 商品组每行一件商品及价格货币
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 商店编号 tag 与名称
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "商店编号；事件「打开功能面板」的参数里写它"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
				],
			},
			{
				# 商品组, 商品列表每行含物品, 数量, 价格与货币
				"title": "商品",
				"fields": [
					{"key": "goods", "label": "商品列表", "type": "structList", "itemLabel": "商品",
						"fields": [
							# 商品字段, 物品引用, 数量下限 1, 价格与货币枚举
							{"key": "item", "label": "物品", "type": "ref", "ref": "items", "allowEmpty": false},
							{"key": "qty", "label": "数量", "type": "int", "default": 1, "min": 1},
							{"key": "price", "label": "价格", "type": "int", "default": 0, "min": 0},
							# 价格使用同一行所选货币扣除, 缺省为金币
							{"key": "currency", "label": "货币", "type": "enum", "default": "gold", "inline": true,
								"options": [["gold", "金币"], ["feather", "羽毛"], ["shard", "碎片"]]},
						], "hint": "一行一件商品；价格用同一行选的货币扣，每种商品各管各的（缺省金币）"},
				],
			},
		],
	},
	{
		# NPC 传授表, 定义传授编号, 货币与可教配方列表
		"id": "npcTeach",
		"label": "NPC 传授",
		"group": "场景与交互",
		"path": "res://Assets/Config/data/npcTeach.json",
		"kind": KIND_LIST,
		"idKey": "id",
		"nameKey": "name",
		"newName": "新传授",
		"groups": [
			# 分为基础与可教配方两组, 可教配方每行一个配方与价格
			{
				"title": "基础",
				"fields": [
					# 基础组字段, 主键, 传授编号 tag, 名称与货币枚举
					{"key": "id", "label": "编号", "type": "id", "hint": "按添加顺序自动分配，不可更改"},
					{"key": "tag", "label": "标识", "type": "string", "hint": "传授编号；事件「打开功能面板」的参数里写它"},
					{"key": "name", "label": "名称", "type": "string", "warnEmpty": true},
					{"key": "currency", "label": "货币", "type": "enum", "default": "gold",
						"options": [["gold", "金币"], ["feather", "羽毛"], ["shard", "碎片"]]},
				],
			},
			{
				# 可教配方组, 传授列表每行含配方引用与价格
				"title": "可教配方",
				"fields": [
					{"key": "offers", "label": "传授列表", "type": "structList", "itemLabel": "配方",
						"fields": [
							# 配方引用所有制作分类的配方, 学会后直接写入已学会列表
							{"key": "recipe", "label": "配方", "type": "recipe", "allowEmpty": false},
							{"key": "price", "label": "价格", "type": "int", "default": 0, "min": 0},
						], "hint": "下拉列出所有门类的配方；学会后直接写入已学会"},
				],
			},
		],
	},
	{
		# 关系库规则表, 单例: 轴定义 + 事件增量, 由值轴专用表单维护
		"id": "valueAxes",
		"label": "关系库规则",
		"group": "库",
		"path": "res://Assets/Config/data/valueAxes.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "desc",
		"editor": "axis",
		"groups": [],
	},
	{
		# 知识库规则表, 单例: 公共知识类别 / 条目 + 每个 NPC 的类别→候选条目索引
		"id": "knowledge",
		"label": "知识库规则",
		"group": "库",
		"path": "res://Assets/Config/data/knowledge.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "desc",
		"editor": "knowledge",
		"groups": [],
	},
	{
		# 性格库规则表, 单例: 性格维度定义 + 每个 NPC 的维度分
		"id": "personality",
		"label": "性格库规则",
		"group": "库",
		"path": "res://Assets/Config/data/personality.json",
		"kind": KIND_SINGLE,
		"idKey": "id",
		"nameKey": "desc",
		"editor": "personality",
		"groups": [],
	},
]




# 复合映射字段各键的期望类型, 外层键为字段 key, 内层键为映射内键名
const MAP_TYPE_HINTS := {
	"stats": {
		"atk": "int", "maxHp": "int", "maxMp": "int", "def": "int", "speed": "int",
		"crit": "float", "dodge": "float", "critDamage": "float",
	},
	# mods 映射里 atk 等为整数点数, 带 Pct 后缀和暴击闪避等为小数
	"mods": {
		"atk": "int", "maxHp": "int", "def": "int", "speed": "int",
		"crit": "float", "dodge": "float", "thorns": "float", "skillDamage": "float",
		"atkPct": "float", "speedPct": "float", "maxHpPct": "float", "defPct": "float",
	},
}


# 返回指定字段的复合映射中某个键期望的类型名
static func TypeHint(fieldKey: String, mapKey: String) -> String:
	if fieldKey == "nodeWeights" or fieldKey == "cost":
		return "int"
	# 取出该字段对应的类型分组字典, 没有配置时为 null
	var _group: Variant = MAP_TYPE_HINTS.get(fieldKey, null)
	if _group is Dictionary and (_group as Dictionary).has(mapKey):
		return str((_group as Dictionary)[mapKey])
	return ""


# 返回全部数据表的结构定义数组
static func AllTables() -> Array:
	return TABLES


# 返回全部数据表的 id 列表
static func TableIds() -> Array:
	# 收集表 id 的结果数组
	var _result: Array = []
	# 逐个表定义追加其 id 字符串
	for _table in TABLES:
		_result.append(str(_table.get("id", "")))
	return _result


# 按 id 查找数据表定义, 找不到时返回空字典
static func GetTable(tableId: String) -> Dictionary:
	# 遍历全部表定义匹配 id
	for _table in TABLES:
		if str(_table.get("id", "")) == tableId:
			return _table
	return {}


# 返回表的全部有效字段, 跳过 legacy 与 hidden 标记的字段
static func AllFields(table: Dictionary) -> Array:
	# 汇总有效字段的结果数组
	var _result: Array = []
	# 遍历表内各字段分组
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 遍历分组内字段并收集可见字段
		for _field in _group.get("fields", []):
			if _field is Dictionary and not bool(_field.get("legacy", false)) and not bool(_field.get("hidden", false)):
				_result.append(_field)
	if str(table.get("kind", "")) == KIND_LIST and not HasExplicitField(table, "tag"):
		_result.append(TagField())
	return _result


# 构造列表型表自动补上的 tag 字段定义
static func TagField() -> Dictionary:
	return {"key": "tag", "label": "标识", "type": "string",
		"hint": "唯一索引；留空不自动生成，按显示名称识别"}


# 判断表的分组里是否显式声明了指定 key 的字段
static func HasExplicitField(table: Dictionary, key: String) -> bool:
	# 遍历各分组查找字段
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 遍历分组内字段比对 key
		for _field in _group.get("fields", []):
			if _field is Dictionary and str(_field.get("key", "")) == key:
				return true
	return false



# 构建字段 key 到字段定义的映射, intRange 字段额外注册其子键
static func FieldMap(table: Dictionary) -> Dictionary:
	# 字段 key 到字段定义的映射结果
	var _result: Dictionary = {}
	# 遍历分组收集字段定义
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 登记字段自身 key 及 intRange 的子键
		for _field in _group.get("fields", []):
			if _field is Dictionary:
				_result[str(_field.get("key", ""))] = _field
				if str(_field.get("type", "")) == "intRange":
					# intRange 字段的每个子键都指向同一字段定义
					for _rangeKey in _field.get("keys", []):
						_result[str(_rangeKey)] = _field
	if str(table.get("kind", "")) == KIND_LIST and not _result.has("tag"):
		_result["tag"] = TagField()
	return _result


# 返回字段显示名, 缺省退回字段 key
static func FieldLabel(field: Dictionary) -> String:
	return str(field.get("label", field.get("key", "")))


# 返回字段提示文本, 未配置时为空串
static func FieldHint(field: Dictionary) -> String:
	return str(field.get("hint", ""))


# 返回选项的值部分, 选项为数组时取首元素
static func OptionValue(option: Variant) -> String:
	if option is Array and not option.is_empty():
		return str(option[0])
	return str(option)



# 返回选项的原始值, 保留数组首项的原类型
static func OptionRawValue(option: Variant) -> Variant:
	if option is Array and not option.is_empty():
		return option[0]
	return option


# 返回选项的显示文本, 选项为数组时取第二项
static func OptionLabel(option: Variant) -> String:
	if option is Array and option.size() > 1:
		return str(option[1])
	return str(option)


# 返回属性键的中文显示名, 未知键原样返回
static func StatKeyLabel(key: String) -> String:
	return str(STAT_KEY_LABELS.get(key, key))


# 返回字段全部选项的值字符串列表
static func OptionValues(field: Dictionary) -> Array:
	# 收集选项值的结果数组
	var _result: Array = []
	# 逐项提取选项值
	for _option in field.get("options", []):
		_result.append(OptionValue(_option))
	return _result


# 按字段定义生成新记录的默认值
static func DefaultFor(field: Dictionary) -> Variant:
	if field.has("default"):
		return DuplicateValue(field.get("default"))
	# 未显式配置 default 时, 按字段 type 分派空值
	match str(field.get("type", "")):
		"id", "string", "text", "icon", "image":
			return ""
		"int":
			return 0
		# 浮点与布尔给出零值, 枚举取首个选项原始值
		"float":
			return 0.0
		"bool":
			return false
		"enum":
			# 枚举字段的选项数组
			var _options: Array = field.get("options", [])
			return OptionRawValue(_options[0]) if not _options.is_empty() else ""
		"ref":
			return ""
		"refList", "stringList", "intList":
			return []
		"refLevelMap":
			return {}
		"numMap", "json":
			# numMap 与 json 的 expect 标记, 为 array 时默认空数组
			var _expect := str(field.get("expect", ""))
			if _expect == "array":
				return []
			return {}
		_:
			return null


# 深拷贝数组或字典, 其他值原样返回
static func DuplicateValue(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).duplicate(true)
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return value


# 把主键值经 AsInt 转换后转成字符串文本
static func IdText(value: Variant) -> String:
	return str(AsInt(value))


# 尝试把值转成 int, 无法无损转换时原样返回
static func AsInt(value: Variant) -> Variant:
	if value is int:
		return value
	if value is float and is_equal_approx(value, roundf(value)):
		return int(value)
	if value is String:
		# 去掉字符串首尾空白后再尝试解析整数
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return value



# 把整型主键表及其引用字段的数据统一转成 int
static func NormalizeIntData(tables: Dictionary) -> void:
	# 第一轮遍历, 把整型主键表的 id 字段转成 int
	for _table in TABLES:
		if not IdIsInt(_table):
			continue
		# 取出该表在存档字典里的原始数据
		var _data: Variant = tables.get(str(_table.get("id", "")))
		# 统一成行数组, 单对象包装成单元素数组
		var _rows: Array = _data if _data is Array else ([_data] if _data is Dictionary else [])
		# 逐行处理主键字段
		for _row in _rows:
			if _row is Dictionary:
				# 该表的主键字段名
				var _key := str(_table.get("idKey", "id"))
				if (_row as Dictionary).has(_key):
					(_row as Dictionary)[_key] = AsInt((_row as Dictionary)[_key])
	# 第二轮遍历, 处理引用整型主键表的 ref 字段
	for _table in TABLES:
		# 取出该表的原始数据
		var _data: Variant = tables.get(str(_table.get("id", "")))
		# 只处理数组形式的行集合
		var _rows: Array = _data if _data is Array else []
		# 逐行处理引用字段
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			# 遍历该表所有字段定义
			for _field in FieldMap(_table).values():
				# 当前字段的类型名
				var _type := str((_field as Dictionary).get("type", ""))
				if _type != "ref" and _type != "refList" and _type != "refLevelMap":
					continue
				# 字段引用的目标表定义
				var _target := GetTable(str((_field as Dictionary).get("ref", "")))
				if _target.is_empty() or not IdIsInt(_target):
					continue
				# 当前字段的键名
				var _key := str((_field as Dictionary).get("key", ""))
				if not (_row as Dictionary).has(_key):
					continue
				# 字段当前的值
				var _value: Variant = (_row as Dictionary)[_key]
				if _type == "ref":
					(_row as Dictionary)[_key] = AsInt(_value)
				elif _type == "refList" and _value is Array:
					# refList 转换后的整数数组
					var _converted: Array = []
					# 逐个把列表元素转成 int
					for _entry in (_value as Array):
						_converted.append(AsInt(_entry))
					(_row as Dictionary)[_key] = _converted
				elif _type == "refLevelMap" and _value is Dictionary:
					# refLevelMap 转换后的整数键字典
					var _convertedMap: Dictionary = {}
					# 把等级映射的键转成 int, 值保持 int
					for _mapKey in (_value as Dictionary).keys():
						_convertedMap[AsInt(_mapKey)] = int((_value as Dictionary)[_mapKey])
					(_row as Dictionary)[_key] = _convertedMap



# 按表定义生成一条带默认值的新记录
static func MakeRow(table: Dictionary) -> Dictionary:
	# 新记录的字段字典
	var _row: Dictionary = {}
	# 遍历有效字段填入默认值
	for _field in AllFields(table):
		if bool(_field.get("legacy", false)) or bool(_field.get("hidden", false)):
			continue
		# 当前字段的键名
		var _key := str(_field.get("key", ""))
		if _key.is_empty():
			continue
		_row[_key] = DefaultFor(_field)
	# 表的名称字段名
	var _nameKey := str(table.get("nameKey", "name"))
	if _row.has(_nameKey) and str(_row.get(_nameKey, "")).strip_edges().is_empty():
		_row[_nameKey] = str(table.get("newName", "新记录"))
	if _row.has("id"):
		_row["id"] = 0 if IdIsInt(table) else str(table.get("idPrefix", "newId"))
	return _row


# 判断表的列表型记录是否使用整型主键
static func IdIsInt(table: Dictionary) -> bool:
	
	return str(table.get("kind", "")) == KIND_LIST \
		and str(table.get("idType", "int")) != "string"



# 返回表中现有最大整型 id 加一的值
static func NextIntId(table: Dictionary, rows: Array) -> int:
	# 该表的主键字段名
	var _key := str(table.get("idKey", "id"))
	# 已扫描到的最大 id
	var _maxId := 0
	# 遍历所有行取最大 id
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前行的主键原始值
		var _value: Variant = (_row as Dictionary).get(_key, 0)
		if _value is int:
			_maxId = maxi(_maxId, _value)
		elif _value is float:
			_maxId = maxi(_maxId, int(_value))
		elif _value is String and (_value as String).is_valid_int():
			_maxId = maxi(_maxId, int(_value))
	return _maxId + 1





# 保存前补齐名称与标签字段, 并按需重排整型 id
static func PrepareForSave(table: Dictionary, data: Variant) -> void:
	# 表的名称字段名
	var _nameKey := str(table.get("nameKey", ""))
	# 表的标签字段名
	var _tagKey := str(table.get("tagKey", ""))
	# 统一成待处理的行数组
	var _rows: Array = []
	if data is Array:
		_rows = data
	elif data is Dictionary:
		_rows = [data]
	# 逐行补齐名称与标签
	for _row in _rows:
		if not (_row is Dictionary):
			continue
		# 当前行对象引用
		var _item: Dictionary = _row
		if not _nameKey.is_empty() and str(_item.get(_nameKey, "")).strip_edges().is_empty() and _item.has("name"):
			_item[_nameKey] = str(_item.get("name", "")).strip_edges()
		
		if not _tagKey.is_empty() and str(_item.get(_tagKey, "")).strip_edges().is_empty():
			# 用名称或 id 回退填充标签的文本
			var _fill := str(_item.get(_nameKey, _item.get("name", ""))).strip_edges()
			if not _fill.is_empty():
				_item[_tagKey] = _fill
	
	if str(table.get("kind", "")) == KIND_LIST and IdIsInt(table) and data is Array:
		RenumberIds(table, data)



# 把整型主键列表表的 id 按行顺序重排为 1 开始
static func RenumberIds(table: Dictionary, data: Variant) -> void:
	if not (data is Array) or str(table.get("kind", "")) != KIND_LIST or not IdIsInt(table):
		return
	# 待重排的行数组
	var _rows: Array = data
	# 按顺序把每行 id 写成序号加一
	for _index in range(_rows.size()):
		if _rows[_index] is Dictionary:
			(_rows[_index] as Dictionary)[str(table.get("idKey", "id"))] = _index + 1


# 在已有 id 中为新记录生成不重复的字符串 id
static func UniqueId(base: String, existingIds: Array) -> String:
	# 已有 id 的集合字典
	var _used: Dictionary = {}
	# 收集已有 id 的字符串形式
	for _rawId in existingIds:
		_used[str(_rawId)] = true
	# 候选 id, 初始用基础前缀
	var _candidate := base
	if _candidate.is_empty() or _used.has(_candidate):
		# 冲突时递增的数字后缀
		var _suffix := 2
		while _used.has("%s_%d" % [base, _suffix]):
			_suffix += 1
		_candidate = "%s_%d" % [base, _suffix]
	return _candidate


# 取出记录用于识别的主键文本
static func RowId(table: Dictionary, row: Variant) -> String:
	if table.get("kind", "") == KIND_DICT or not (row is Dictionary):
		return ""
	
	
	if str(table.get("kind", "")) == KIND_LIST:
		# 表的标签字段名
		var _tagKey := str(table.get("tagKey", "tag"))
		# 记录的标签文本
		var _tag := str((row as Dictionary).get(_tagKey, "")).strip_edges()
		if not _tag.is_empty():
			return _tag
		
		if str(table.get("idType", "int")) == "string":
			return str((row as Dictionary).get(table.get("idKey", "id"), "")).strip_edges()
		return RowName(table, row)
	return str((row as Dictionary).get(table.get("idKey", "id"), ""))


# 取出记录的显示名称文本
static func RowName(table: Dictionary, row: Variant) -> String:
	if not (row is Dictionary):
		return ""
	# 依次尝试的名称字段列表
	var _keys: Array = table.get("nameKeys", [str(table.get("nameKey", "name"))])
	# 遍历名称字段取第一个非空值
	for _key in _keys:
		# 当前名称字段的文本值
		var _value := str((row as Dictionary).get(str(_key), "")).strip_edges()
		if not _value.is_empty():
			return _value
	return ""


# 判断字段在保存后是否仍可编辑, id 字段不可编辑
static func IsEditableAfterSave(field: Dictionary) -> bool:
	return str(field.get("type", "")) != "id"
