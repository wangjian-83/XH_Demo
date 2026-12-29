# 数据服务 , 管内容表读取与索引，背包与合成盒，掉落发放，货币和统计 .
class_name DataService
extends RefCounted





@warning_ignore("shadowed_global_identifier")

# 纯数据规则 , 负责槽位换算，堆叠合并与配方匹配 .
const DATA_LOGIC := preload("res://Assets/Scripts/Data/DataLogic.gd")

# 本地数据权威 .
const LOCAL_AUTHORITY := preload("res://Assets/Scripts/Core/authority/LocalDataAuthority.gd")

# 远端数据权威 .
const REMOTE_AUTHORITY := preload("res://Assets/Scripts/Core/authority/RemoteDataAuthority.gd")

# 权威模式定义 .
const AUTHORITY_MODEL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 任务掉落加成装饰器 .
const TASK_LOOT_DECORATOR := preload("res://Assets/Scripts/Data/TaskLootDecorator.gd")


# 存档仓库 .
var Saves: SaveStore

# 配置资源网关 .
var Assets: AssetGateway

# 所属模块节点 , 用于取事件总线与模块服务 .
var ModuleRef: Node

# 数据权威实现 , 决定发物与货币走本地还是远端 .
var authority: RefCounted = null

# 表名到原始内容表 .
var tables: Dictionary = {}

# 物品键到物品定义 .
var items: Dictionary = {}

# 数字 id 文本到物品定义 .
var itemsById: Dictionary = {}

# 各表按 id 建好的索引 .
var indexes: Dictionary = {}

# 物品实例 uid 的自增序号 .
var uidCounter := 0

# 事务请求序号 .
var txSeq := 0
# 会话级随机 nonce（Crypto 8 字节 hex），避免跨进程启动 requestId 碰撞 .
var sessionNonce := ""

# 任务掉落加成装饰器实例 .
var taskLoot = TASK_LOOT_DECORATOR.new()

# 新获得物品的 uid 列表 , 供界面红点提示 .
var newItemUids: Array = []

# 溢出栏自动回填防重入标记 .
var drainingOverflow := false



# 统一内容 id 文本 .
static func IdText(value: Variant) -> String:
	return DATA_LOGIC.IdText(value)



# 注入模块依赖 , 读满必需内容表并建索引 .
func Setup(module: Node) -> bool:
	ModuleRef = module
	Saves = module.Saves()
	Assets = module.Assets()
	authority = MakeAuthority()
	# 逐个读取必需内容表 .
	for _tableName in DataModelDefine.REQUIRED_TABLES:
		# 读取到的表数据 .
		var _data: Variant = Assets.LoadJson("data/%s.json" % _tableName, null)
		if _data == null:
			push_error("缺少内容表: data/%s.json" % _tableName)
			return false
		tables[_tableName] = _data
	BuildIndexes()
	return true




# 制作测试与调试发档用的固定发放表 , 由 craftTestSeed 开关驱动 .
const CRAFT_TEST_GRANTS := {
	"人参": 12, "白术": 12, "茯苓": 12, "甘草": 12,
	"当归": 12, "川芎": 12, "白芍": 12, "熟地黄": 12,
	"山茱萸": 12, "山药": 12, "泽泻": 12, "牡丹皮": 12,
	"桂枝": 12, "生姜": 12, "大枣": 12, "柴胡": 12,
	"黄芩": 12, "半夏": 12,
}

# 制作测试图纸发放表 .
const CRAFT_TEST_BLUEPRINTS := {
	"四君子汤·图纸": 1, "四物汤·图纸": 1, "六味地黄丸·图纸": 1,
	"桂枝汤·图纸": 1, "小柴胡汤·图纸": 1,
}

# 附魔测试图纸发放表 .
const CRAFT_TEST_ENCHANT_BLUEPRINTS := {
	"主手武器·触发效果图纸": 1, "副手武器·触发效果图纸": 1,
	"头盔·触发效果图纸": 1, "左肩甲·触发效果图纸": 1,
}

# 后四张附魔测试图纸发放表 .
const CRAFT_TEST_ENCHANT_BLUEPRINTS_V2 := {
	"左手套·属性附魔图纸": 1, "胸甲·触发效果图纸": 1,
	"靴子·触发效果图纸": 1, "腰带·属性附魔图纸": 1,
}

# 符箓测试物品发放表 .
const CRAFT_TEST_TALISMAN_GRANTS := {
	"透视符·图纸": 1, "神行符·图纸": 1,
	"透视符": 2, "神行符": 2, "隐秘水晶": 10,
}

# 合成盒整备物资发放表 .
const CRAFT_TEST_RUNE_CUBE_GRANTS := {
	"学徒战靴": 8, "学徒皮甲": 8, "学徒宽斧": 8,
	"铁矿石": 20, "皮革": 20, "宁神花": 20, "空瓶": 10,
	"雷符": 10, "风符": 10,
}

# 透视符首次发放表 .
const DIG_REVEAL_GRANT := {"透视符": 5}

# 透视符追加发放表 .
const DIG_REVEAL_GRANT_EXTRA := {"透视符": 99}

# 需撤销直写学会状态的配方标签 .
const CRAFT_TEST_UNLEARN := [
	"四君子汤·图纸", "四物汤·图纸", "六味地黄丸·图纸",
	"桂枝汤·图纸", "小柴胡汤·图纸",
]



# debug.craftTestSeed 开启时 , 按各个一次性标记补发制作与调试物资（正式包代码层物理锁死）.
func SeedCraftTestIfNeeded() -> void:
	if not OS.is_debug_build():
		return
	# 底座节点 .
	var _kernel: Variant = ModuleRef.KernelRef if ModuleRef != null else null
	if _kernel == null or _kernel.Config == null:
		return
	# 调试配置 .
	var _debugCfg: Variant = _kernel.Config.Config().get("debug", {})
	if not (_debugCfg is Dictionary) or not bool((_debugCfg as Dictionary).get("craftTestSeed", false)):
		return
	# 存档标记表 .
	var _flags: Dictionary = Saves.Data.get("flags", {})
	var sharedFlags: Dictionary = Kernel.Roster.accountFlags()
	# 是否有标记变动 .
	var _changed := false
	if not bool(_flags.get("craftTestUnlearnV1", false)):
		# 已学会配方列表 .
		var _learned: Array = CraftLearned()
		# 撤销条数 .
		var _removed := 0
		# 逐条撤销直写学会状态 .
		for _tag in CRAFT_TEST_UNLEARN:
			if _learned.has(str(_tag)):
				_learned.erase(str(_tag))
				_removed += 1
		_flags["craftTestUnlearnV1"] = true
		_changed = true
		if _removed > 0:
			print("[CRAFT_TEST] 撤销直写已学会 %d 条" % _removed)
	if not bool(_flags.get("craftTestSeedV1", false)):
		# 发放失败标签 .
		var _failed: Array = []
		# 逐项发制作材料 .
		for _tag in CRAFT_TEST_GRANTS:
			# 发放结果 .
			var _result: Dictionary = AddItem(str(_tag), int(CRAFT_TEST_GRANTS[_tag]))
			if not bool(_result.get("ok", false)):
				_failed.append(str(_tag))
		# 记录该批物资已经发放过 .
		_flags["craftTestSeedV1"] = true
		_changed = true
		if _failed.is_empty():
			print("[CRAFT_TEST] 已发放制作测试物资")
		else:
			push_warning("[CRAFT_TEST] 发放失败: %s" % " / ".join(_failed))
	if not bool(_flags.get("debugGrantXrayFeatherV1", false)):
		# 发放失败物品 .
		var _failedGrant: Array = []
		# 逐项发调试物品 .
		for _pair in [["透视符", 100]]:
			# 发放结果 .
			var _grant: Dictionary = AddItem(str(_pair[0]), int(_pair[1]))
			if not bool(_grant.get("ok", false)):
				_failedGrant.append(str(_pair[0]))
		# 记录调试物品已经发放过 .
		_flags["debugGrantXrayFeatherV1"] = true
		_changed = true
		if _failedGrant.is_empty():
			print("[DEBUG_GRANT] 已发放透视符")
		else:
			push_warning("[DEBUG_GRANT] 发放失败: %s" % " / ".join(_failedGrant))
	if not bool(_flags.get("craftTestBpV1", false)):
		# 已发图纸数 .
		var _granted := 0
		# 逐张补发测试图纸 .
		for _tag in CRAFT_TEST_BLUEPRINTS:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_BLUEPRINTS[_tag]))
			_granted += 1
		# 记录图纸已经发放过 .
		_flags["craftTestBpV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放测试图纸 %d 张" % _granted)
	if not IsFeatherRemote() and not bool(sharedFlags.get("debugGrantFeatherV1", false)):
		AddItem("羽毛", 1000)
		sharedFlags["debugGrantFeatherV1"] = true
		_changed = true
	if not bool(sharedFlags.get("craftTestGoldV1", false)):
		AddCurrency("gold", 500)
		sharedFlags["craftTestGoldV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放测试金币 500")
	if not bool(_flags.get("craftTestEnchantV1", false)):
		# 已发附魔图纸数 .
		var _grantedBp := 0
		# 逐张补发附魔图纸 .
		for _tag in CRAFT_TEST_ENCHANT_BLUEPRINTS:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_ENCHANT_BLUEPRINTS[_tag]))
			_grantedBp += 1
		# 另外补发附魔尘并记录已发放 .
		AddCurrency("enchantDust", 30)
		_flags["craftTestEnchantV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放附魔图纸 %d 张 + 附魔尘 30" % _grantedBp)
	if not bool(_flags.get("craftTestEnchantV2", false)):
		# 已发后四张图纸数 .
		var _grantedBp2 := 0
		# 逐张补发后四张图纸 .
		for _tag in CRAFT_TEST_ENCHANT_BLUEPRINTS_V2:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_ENCHANT_BLUEPRINTS_V2[_tag]))
			_grantedBp2 += 1
		_flags["craftTestEnchantV2"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放后四张附魔图纸 %d 张" % _grantedBp2)
	if not bool(_flags.get("craftTestTalismanV1", false)):
		# 已发符箓物品项数 .
		var _grantedTalisman := 0
		# 逐项发符箓测试物品 .
		for _tag in CRAFT_TEST_TALISMAN_GRANTS:
			# 发放数量 .
			var _qty := int(CRAFT_TEST_TALISMAN_GRANTS[_tag])
			AddItem(str(_tag), _qty)
			_grantedTalisman += 1
		_flags["craftTestTalismanV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放符箓测试内容 %d 项" % _grantedTalisman)
	if not bool(_flags.get("craftTestRuneCubeV1", false)):
		# 已发整备物资项数 .
		var _grantedRuneCube := 0
		# 逐项发合成盒整备物资 .
		for _tag in CRAFT_TEST_RUNE_CUBE_GRANTS:
			# 发放数量 .
			var _qty := int(CRAFT_TEST_RUNE_CUBE_GRANTS[_tag])
			if str(_tag).ends_with("图纸") and (CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag))):
				continue
			if not str(_tag).ends_with("图纸") and CountItem(str(_tag)) > 0:
				continue
			AddItem(str(_tag), _qty)
			_grantedRuneCube += 1
		# 记录该批物资已经发放过 .
		_flags["craftTestRuneCubeV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放合成盒整备物资 %d 项" % _grantedRuneCube)
	
	if not bool(_flags.get("craftTestRuneCubeV2", false)):
		# 已作废图纸名列表 .
		var _staleNames := [
			"合成·雷纹皮甲·图纸", "合成·风纹战靴·图纸",
			"合成·灵纹长剑·图纸", "合成·金创药·图纸",
		]
		# 清理件数 .
		var _cleaned := 0
		# 待清理堆叠列表 .
		var _staleStacks: Array = []
		# 找作废图纸堆叠 .
		for _raw in Board():
			if _raw is Dictionary and _staleNames.has(str((_raw as Dictionary).get("defId", ""))):
				_staleStacks.append({
					"uid": str((_raw as Dictionary).get("uid", "")),
					"qty": int((_raw as Dictionary).get("qty", 1)),
				})
		# 逐件清掉作废图纸 .
		for _stale in _staleStacks:
			if RemoveUid(str(_stale.get("uid", "")), int(_stale.get("qty", 1))):
				_cleaned += 1
		_flags["craftTestRuneCubeV2"] = true
		_changed = true
		if _cleaned > 0:
			print("[CRAFT_TEST] 已清理作废的合成图纸 %d 件" % _cleaned)
	
	if not bool(_flags.get("digRevealSeedV1", false)):
		# 逐项发首次透视符 .
		for _tag in DIG_REVEAL_GRANT:
			AddItem(str(_tag), int(DIG_REVEAL_GRANT[_tag]))
		_flags["digRevealSeedV1"] = true
		_changed = true
		print("[DIG_TEST] 已发放透视符 %d 张" % int(DIG_REVEAL_GRANT["透视符"]))
	if not bool(_flags.get("digRevealSeedV2", false)):
		# 逐项发追加透视符 .
		for _tag in DIG_REVEAL_GRANT_EXTRA:
			AddItem(str(_tag), int(DIG_REVEAL_GRANT_EXTRA[_tag]))
		_flags["digRevealSeedV2"] = true
		_changed = true
		print("[DIG_TEST] 追加发放透视符 %d 张" % int(DIG_REVEAL_GRANT_EXTRA["透视符"]))
	if _changed:
		Saves.Data["flags"] = _flags
		Saves.MarkDirty()



# 按数据特性开关选本地或远端数据权威 .
func MakeAuthority() -> RefCounted:
	# 特性表原始数据 .
	var _raw: Variant = {}
	if Assets != null:
		_raw = Assets.LoadJson("data/featureFlags.json", {})
	# 特性表字典 .
	var _flags: Dictionary = _raw if _raw is Dictionary else {}
	# 权威模式值 .
	var _mode := AUTHORITY_MODEL.ModeFromFlags(_flags, "economyAuthority")
	if _mode == AUTHORITY_MODEL.AUTH_REMOTE:
		return REMOTE_AUTHORITY.new()
	return LOCAL_AUTHORITY.new()



# 当前数据权威模式 .
func AuthorityMode() -> String:
	if authority == null:
		return AUTHORITY_MODEL.AUTH_LOCAL
	return str(authority.call("AuthorityMode"))



# 首次拉档后按 starter 掉落表发新手物资 .
func SeedStarterIfNeeded() -> void:
	if bool(Saves.Data.get("flags", {}).get("starterGranted", false)):
		return
	# 新手掉落表 .
	var _starter: Array = GetLootTable("starter")
	# 逐项发新手物资 .
	for _entry in _starter:
		if _entry is String:
			AddItem(str(_entry), 1)
		elif _entry is Dictionary:
			AddItem(str(_entry.get("id", "")), int(_entry.get("qty", 1)))
	Saves.SetValue("flags/starterGranted", true)
	Saves.MarkDirty()



# 拉档后整理背包与合成盒 , 补新手物资和测试发档 .
func OnPlayerLoaded() -> void:
	NormalizeBoard()
	NormalizeCube()
	SeedStarterIfNeeded()
	SeedCraftTestIfNeeded()



# 重建各表索引与物品双键表 .
func BuildIndexes() -> void:
	indexes = DATA_LOGIC.BuildIndexes(tables)
	items = indexes["items"]
	
	itemsById = {}
	# 遍历物品索引 .
	for _key in items.keys():
		# 物品定义行 .
		var _row: Dictionary = items[_key]
		# 数字 id 文本 .
		var _numeric := IdText(_row.get("id", ""))
		if not _numeric.is_empty():
			itemsById[_numeric] = _row



# 按表名取原始内容表 .
func Table(tableName: String) -> Variant:
	return tables.get(tableName, null)



# 取制作副表 , 缺失时按需读文件并缓存 .
func CraftTable(tableName: String) -> Variant:
	# 去空白后的表名 .
	var _key := tableName.strip_edges()
	if _key.is_empty():
		return []
	if tables.has(_key):
		return tables[_key]
	# 按需加载的表数据 .
	var _loaded: Variant = Assets.LoadJson("data/%s.json" % _key, null)
	if _loaded is Array:
		tables[_key] = _loaded
		return _loaded
	return []



# 按 id 或文本键取物品定义 .
func Item(defId: String) -> Dictionary:
	# 物品定义 .
	var _row: Dictionary = items.get(IdText(defId), {}) as Dictionary
	if _row.is_empty():
		return itemsById.get(IdText(defId), {}) as Dictionary
	return _row



# 取角色定义 .
func Hero(heroId: String) -> Dictionary:
	return indexes["heroes"].get(IdText(heroId), {}) as Dictionary



# 取技能定义 .
func Skill(skillId: String) -> Dictionary:
	return indexes["skills"].get(IdText(skillId), {}) as Dictionary



# 取状态定义 .
func Status(statusId: String) -> Dictionary:
	return indexes["statuses"].get(IdText(statusId), {}) as Dictionary




# 取敌人定义 , 先查角色表再查敌人表 .
func Enemy(enemyId: String) -> Dictionary:
	# 敌人定义 , 先查角色表 .
	var _row: Dictionary = indexes["heroes"].get(IdText(enemyId), {}) as Dictionary
	if _row.is_empty():
		_row = indexes["enemies"].get(IdText(enemyId), {}) as Dictionary
	return _row



# 取法宝定义 .
func Artifact(artifactId: String) -> Dictionary:
	return indexes["artifacts"].get(IdText(artifactId), {}) as Dictionary



# 取天赋定义 .
func Talent(talentId: String) -> Dictionary:
	return indexes["talents"].get(IdText(talentId), {}) as Dictionary



# 取天赋树定义 .
func TalentTree(talentTreeId: String) -> Dictionary:
	return indexes["talentTrees"].get(IdText(talentTreeId), {}) as Dictionary



# 取天赋节点定义 .
func TalentNode(talentNodeId: String) -> Dictionary:
	return indexes["talentNodes"].get(IdText(talentNodeId), {}) as Dictionary



# 取心法定义 .
func HeartMethod(heartId: String) -> Dictionary:
	return indexes["heartMethods"].get(IdText(heartId), {}) as Dictionary



# 取词条定义 .
func Affix(affixId: String) -> Dictionary:
	return indexes["affixes"].get(IdText(affixId), {}) as Dictionary



# 取附魔配方定义 .
func EnchantRecipe(recipeId: String) -> Dictionary:
	return indexes["enchantRecipes"].get(IdText(recipeId), {}) as Dictionary



# 取 NPC 商店定义 .
func NpcShop(shopTag: String) -> Dictionary:
	return indexes.get("npcShops", {}).get(IdText(shopTag), {}) as Dictionary



# 取 NPC 传授定义 .
func NpcTeach(teachTag: String) -> Dictionary:
	return indexes.get("npcTeach", {}).get(IdText(teachTag), {}) as Dictionary





# 取已学会的配方标签列表 .
func CraftLearned() -> Array:
	# 养成存档段 .
	var _meta: Dictionary = Saves.Data.get("meta", {})
	if not (_meta.get("craftLearned") is Array):
		_meta["craftLearned"] = []
		Saves.Data["meta"] = _meta
	return _meta["craftLearned"]



# 是否已学会该配方 .
func IsRecipeLearned(blueprintTag: String) -> bool:
	# 归一后的蓝图标签 .
	var _key := IdText(blueprintTag)
	if _key.is_empty():
		return false
	return CraftLearned().has(_key)



# 学会配方 , 已会或空标签时返回 false .
func LearnRecipe(blueprintTag: String) -> bool:
	# 归一后的蓝图标签 .
	var _key := IdText(blueprintTag)
	if _key.is_empty() or IsRecipeLearned(_key):
		return false
	CraftLearned().append(_key)
	Saves.MarkDirty()
	return true



# 取地图定义 .
func MapDef(mapId: String) -> Dictionary:
	return indexes["maps"].get(IdText(mapId), {}) as Dictionary



# 取全部地图表 .
func AllMaps() -> Array:
	return tables.get("maps", [])



# 取路线图地图表 .
func GraphMaps() -> Array:
	return tables.get("graphMaps", [])



# 取路线图地图定义 .
func GraphMapDef(mapId: String) -> Dictionary:
	return indexes["graphMaps"].get(IdText(mapId), {}) as Dictionary



# 取节点类型表 .
func NodeTypes() -> Array:
	return tables.get("nodeTypes", [])



# 取节点类型定义 .
func NodeType(typeId: String) -> Dictionary:
	return indexes["nodeTypes"].get(IdText(typeId), {}) as Dictionary



# 取某分类下的全部物品定义 .
func ItemsInCategory(category: String) -> Array:
	return DATA_LOGIC.ItemsInCategory(items, category)



# 按池键取掉落表 .
func GetLootTable(poolKey: String) -> Array:
	# 掉落池字典 .
	var _loot := tables.get("loot", {}) as Dictionary
	return _loot.get(poolKey, [])




# 取背包棋盘数组 , 缺失时补空数组 .
func Board() -> Array:
	if not (Saves.Data.get("board") is Array):
		Saves.Data["board"] = []
	return Saves.Data["board"]



# 由槽位算所属背包号 , 越界返回负一 .
func BagOf(slot: int) -> int:
	if slot < 0 or slot >= DataModelDefine.BAG_TOTAL:
		return -1
	return floori(float(slot) / float(DataModelDefine.BAG_SIZE))



# 取某背包的槽位映射表 .
func BagSlots(bag: int) -> Array:
	return DATA_LOGIC.SlotMapRange(Board(), bag * DataModelDefine.BAG_SIZE, DataModelDefine.BAG_SIZE)



# 取某背包里的全部堆叠 .
func BagStacks(bag: int) -> Array:
	# 某背包的堆叠列表 .
	var _result: Array = []
	# 筛选属于该背包的堆叠 .
	for _stack in Board():
		if BagOf(int(_stack.get("slot", -1))) == bag:
			_result.append(_stack)
	return _result



# 找某背包里的第一个空槽 .
func FreeSlotInBag(bag: int) -> int:
	return DATA_LOGIC.FindFreeSlotInRange(
		Board(), bag * DataModelDefine.BAG_SIZE, DataModelDefine.BAG_SIZE
	)



# 取指定槽位的堆叠 .
func StackAt(slot: int) -> Dictionary:
	return DATA_LOGIC.StackAt(Board(), slot)



# 统计剩余空槽数 .
func FreeBagSlotCount() -> int:
	# 已占用槽位表 .
	var _used := {}
	# 记录已占用槽位 .
	for _stack in Board():
		_used[int(_stack.get("slot", -1))] = true
	# 空槽计数 .
	var _count := 0
	# 统计全部背包空槽 .
	for _slot in range(DataModelDefine.BAG_TOTAL):
		if not _used.has(_slot):
			_count += 1
	return _count



# 判断背包能否放下指定数量物品 , 先看已有堆叠余量 .
func CanAcceptItem(defId: String, qty: int = 1) -> bool:
	if qty <= 0 or Item(defId).is_empty():
		return false
	# 物品归一键 .
	var _key := ItemStackKey(defId)
	# 剩余待放数量 .
	var _remaining := qty
	# 先看已有堆叠余量 .
	for _stack in Board():
		if str(_stack.get("defId", "")) != _key:
			continue
		_remaining -= maxi(0, DataModelDefine.MAX_STACK - int(_stack.get("qty", 0)))
		if _remaining <= 0:
			return true
	# 需要的新槽数 .
	var _needed := int(ceil(float(_remaining) / float(DataModelDefine.MAX_STACK)))
	return FreeBagSlotCount() >= _needed


# 判断背包加溢出栏能否放下指定数量物品（远端扣羽毛前预检，防扣币后本地满包吞物）.
func CanAcceptItemIncludingOverflow(defId: String, qty: int = 1) -> bool:
	if qty <= 0 or Item(defId).is_empty():
		return false
	if CanAcceptItem(defId, qty):
		return true
	var _key := ItemStackKey(defId)
	var _remaining := qty
	for _stack in Board():
		if _stack.has("equip") or str(_stack.get("defId", "")) != _key:
			continue
		_remaining -= maxi(0, DataModelDefine.MAX_STACK - int(_stack.get("qty", 0)))
		if _remaining <= 0:
			return true
	_remaining -= FreeBagSlotCount() * DataModelDefine.MAX_STACK
	if _remaining <= 0:
		return true
	var _overflow: Array = Saves.Data.get("inventory", []) if Saves.Data.get("inventory", []) is Array else []
	var _ovAvailable := 0
	for _rawCheck in _overflow:
		if not (_rawCheck is Dictionary):
			continue
		var _chk := _rawCheck as Dictionary
		if _chk.has("equip"):
			continue
		if str(_chk.get("defId", "")) == _key and int(_chk.get("qty", 0)) < DataModelDefine.MAX_STACK:
			_ovAvailable += DataModelDefine.MAX_STACK - int(_chk.get("qty", 0))
	_ovAvailable += maxi(0, DataModelDefine.OVERFLOW_MAX_STACKS - _overflow.size()) * DataModelDefine.MAX_STACK
	return _remaining <= _ovAvailable



# 按 uid 找堆叠 , 含溢出背包 .
func StackByUid(uid: String) -> Dictionary:
	return DATA_LOGIC.StackByUid(Board(), Saves.Data.get("inventory", []), uid)



# 取棋盘与溢出背包的全部堆叠 .
func AllStacks() -> Array:
	return DATA_LOGIC.AllStacks(Board(), Saves.Data.get("inventory", []))



# 棋盘上的堆叠数 .
func BoardCount() -> int:
	return Board().size()



# 棋盘与溢出背包的物品总数 .
func TotalItemCount() -> int:
	return DATA_LOGIC.TotalQty(Board()) + DATA_LOGIC.TotalQty(Saves.Data.get("inventory", []))




# 取合成盒数组 , 缺失时补空数组 .
func Cube() -> Array:
	if not (Saves.Data.get("cube") is Array):
		Saves.Data["cube"] = []
	return Saves.Data["cube"]



# 取合成盒槽位映射表 .
func CubeSlots() -> Array:
	return DATA_LOGIC.SlotMap(Cube(), DataModelDefine.CUBE_SIZE)



# 取合成盒指定槽位的堆叠 .
func CubeStackAt(slot: int) -> Dictionary:
	return DATA_LOGIC.StackAt(Cube(), slot)



# 找合成盒的第一个空槽 .
func FindFreeCubeSlot() -> int:
	return DATA_LOGIC.FindFreeSlot(Cube(), DataModelDefine.CUBE_SIZE)



# 把背包槽的堆叠移进合成盒空槽 .
func MoveBoardToCube(fromSlot: int, toCubeSlot: int) -> Dictionary:
	if fromSlot < 0 or fromSlot >= DataModelDefine.BAG_TOTAL or toCubeSlot < 0 or toCubeSlot >= DataModelDefine.CUBE_SIZE:
		return {"ok": false, "error": "badSlot"}
	# 源堆叠 .
	var _source := StackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	if not CubeStackAt(toCubeSlot).is_empty():
		return {"ok": false, "error": "cubeSlotFull"}
	# 把堆叠从背包移到合成盒并记录变化 .
	Board().erase(_source)
	_source["slot"] = toCubeSlot
	Cube().append(_source)
	DrainOverflowToBoard()
	AfterChange("cubeIn", {"from": fromSlot, "to": toCubeSlot})
	return {"ok": true, "stack": _source}



# 把合成盒槽的堆叠移回背包空槽 .
func MoveCubeToBoard(cubeSlot: int, toBoardSlot: int) -> Dictionary:
	if cubeSlot < 0 or cubeSlot >= DataModelDefine.CUBE_SIZE or toBoardSlot < 0 or toBoardSlot >= DataModelDefine.BAG_TOTAL:
		return {"ok": false, "error": "badSlot"}
	# 合成盒源堆叠 .
	var _source := CubeStackAt(cubeSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	if not StackAt(toBoardSlot).is_empty():
		return {"ok": false, "error": "slotFull"}
	# 把堆叠从合成盒移回背包并记录变化 .
	Cube().erase(_source)
	_source["slot"] = toBoardSlot
	Board().append(_source)
	AfterChange("cubeOut", {"from": cubeSlot, "to": toBoardSlot})
	return {"ok": true, "stack": _source}



# 把合成盒里的东西全部倒回背包 , 空位不够时整体不动 .
func EmptyCubeToBag() -> Dictionary:
	# 合成盒待倒出堆叠 .
	var _pending: Array = Cube()
	if _pending.is_empty():
		return {"ok": true, "moved": 0}
	# 背包空槽数 .
	var _freeCount := 0
	# 统计背包空槽 .
	for _i in range(DataModelDefine.BAG_TOTAL):
		if StackAt(_i).is_empty():
			_freeCount += 1
	if _freeCount < _pending.size():
		return {"ok": false, "error": "bagFull"}
	# 待倒出堆叠副本 .
	var _stacks: Array = _pending.duplicate()
	# 逐个倒回背包 .
	for _stack in _stacks:
		# 背包空槽 .
		var _freeSlot := FindFreeSlot()
		if _freeSlot < 0:
			return {"ok": false, "error": "bagFull"}
		Cube().erase(_stack)
		_stack["slot"] = _freeSlot
		Board().append(_stack)
	AfterChange("cubeClear", {"moved": _stacks.size()})
	return {"ok": true, "moved": _stacks.size()}



# 合成盒内移动 , 目标有物件时互换 .
func MoveCubeSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": true}
	if fromSlot < 0 or fromSlot >= DataModelDefine.CUBE_SIZE or toSlot < 0 or toSlot >= DataModelDefine.CUBE_SIZE:
		return {"ok": false, "error": "badSlot"}
	# 合成盒源堆叠 .
	var _source := CubeStackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	# 合成盒目标堆叠 .
	var _target := CubeStackAt(toSlot)
	if _target.is_empty():
		_source["slot"] = toSlot
	else:
		_source["slot"] = toSlot
		_target["slot"] = fromSlot
	AfterChange("cubeMove", {"from": fromSlot, "to": toSlot})
	return {"ok": true}



# 背包槽之间整理 , 按规则移动，叠堆或互换 .
func RearrangeBoardSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": true}
	if fromSlot < 0 or fromSlot >= DataModelDefine.BAG_TOTAL or toSlot < 0 or toSlot >= DataModelDefine.BAG_TOTAL:
		return {"ok": false, "error": "badSlot"}
	# 源堆叠 .
	var _source := StackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	# 目标堆叠 .
	var _target := StackAt(toSlot)
	# 整理方案 .
	var _plan: Dictionary = DATA_LOGIC.PlanRearrange(_source, _target, Item(str(_source.get("defId", ""))), DataModelDefine.MAX_STACK)
	match str(_plan.get("action", "")):
		"move":
			_source["slot"] = toSlot
			AfterChange("move", _source)
			return {"ok": true, "action": "move"}
		"stack":
			# 本次叠加数量 .
			var _addCount := int(_plan.get("add", 0))
			_target["qty"] = int(_target.get("qty", 0)) + _addCount
			DecreaseStack(_source, _addCount)
			AfterChange("stack", _target)
			return {"ok": true, "action": "stack"}
	
	# 源槽位原值 .
	var _fromValue := int(_source.get("slot", fromSlot))
	_source["slot"] = int(_target.get("slot", toSlot))
	_target["slot"] = _fromValue
	AfterChange("swap", {"from": fromSlot, "to": toSlot})
	return {"ok": true, "action": "swap"}



# 整理某背包 , 按分类，阶位，名称排序 .
func SortBag(bag: int) -> Dictionary:
	if bag < 0 or bag >= DataModelDefine.BAG_COUNT:
		return {"ok": false, "error": "badBag", "message": "背包号不对"}
	# 当前背包堆叠列表 .
	var _stacks := BagStacks(bag)
	if _stacks.is_empty():
		return {"ok": true, "count": 0}
	# 分类排序权重表 .
	var _categoryRank := {}
	# 建分类排序权重 .
	for _i in range(DataModelDefine.CATEGORIES.size()):
		_categoryRank[str(DataModelDefine.CATEGORIES[_i])] = _i
	_stacks.sort_custom(func(a: Variant, b: Variant) -> bool:
		# 左项物品定义 .
		var _defA := Item(str((a as Dictionary).get("defId", "")))
		# 右项物品定义 .
		var _defB := Item(str((b as Dictionary).get("defId", "")))
		# 左项分类权重 .
		var _catA := int(_categoryRank.get(str(_defA.get("category", "")), 99))
		# 右项分类权重 .
		var _catB := int(_categoryRank.get(str(_defB.get("category", "")), 99))
		if _catA != _catB:
			return _catA < _catB
		# 左项阶位 .
		var _tierA := int(_defA.get("tier", 0))
		# 右项阶位 .
		var _tierB := int(_defB.get("tier", 0))
		if _tierA != _tierB:
			return _tierA > _tierB
		# 左项名称 .
		var _nameA := str(_defA.get("name", ""))
		# 右项名称 .
		var _nameB := str(_defB.get("name", ""))
		if _nameA != _nameB:
			return _nameA < _nameB
		return str((a as Dictionary).get("uid", "")) < str((b as Dictionary).get("uid", "")))
	# 当前背包起始槽号 .
	var _base := bag * DataModelDefine.BAG_SIZE
	# 依次重排槽号 .
	for _i in range(_stacks.size()):
		_stacks[_i]["slot"] = _base + _i
	AfterChange("sortBag", {"bag": bag, "count": _stacks.size()})
	return {"ok": true, "count": _stacks.size()}



# 合成盒内物品总件数 .
func CubeTotalQty() -> int:
	return DATA_LOGIC.TotalQty(Cube(), true)



# 生成合成盒当前状态提示文案 .
func CubeHint() -> String:
	# 合成盒总件数 .
	var _total := CubeTotalQty()
	if _total == 0:
		return "把背包里 3 件材料拖进方块"
	if _total != 3:
		return "方块里需要正好 3 件材料，现在是 %d 件" % _total
	# 配方匹配结果 .
	var _recipeMatch := DATA_LOGIC.MatchCubeRecipe(Cube(), items)
	if not bool(_recipeMatch.get("ok", false)):
		return "这 3 件没有可用配方"
	# 配方产物定义 .
	var _output: Dictionary = _recipeMatch.get("output", {})
	# 配方类型文案 .
	var _label := "3 件同名同阶" if str(_recipeMatch.get("recipe", "")) == "same" else "3 件同类同阶"
	return "可转换：%s -> %s" % [_label, str(_output.get("name", _recipeMatch.get("outputId", "")))]



# 按配方把合成盒里的三件材料合成目标物品 .
func CubeTransmute() -> Dictionary:
	# 配方匹配结果 .
	var _recipeMatch := DATA_LOGIC.MatchCubeRecipe(Cube(), items)
	if not bool(_recipeMatch.get("ok", false)):
		return _recipeMatch
	
	Cube().clear()
	# 产物物品 id .
	var _outputId := str(_recipeMatch.get("outputId", ""))
	# 产物槽位 .
	var _outputSlot := 0
	# 产物堆叠 .
	var _outputStack := MakeStack(_outputId, 1, _outputSlot)
	Cube().append(_outputStack)
	# 统计数据 .
	var _stats: Dictionary = Saves.Data.get("statistics", {})
	_stats["merges"] = int(_stats.get("merges", 0)) + 1
	Saves.Data["statistics"] = _stats
	AfterChange("cubeTransmute", {"output": _outputId, "slot": _outputSlot})
	# 返回产物编号，产物定义和配方类型 .
	return {
		"ok": true,
		"action": "transmute",
		"outputId": _outputId,
		"output": _recipeMatch.get("output", {}),
		"outputSlot": _outputSlot,
		"recipe": _recipeMatch.get("recipe", ""),
	}



# 生成全局唯一幂等事务请求 id：<prefix>_<uid>_<8字节随机nonce hex>_<seq>（不再依赖 ticks） .
func NextRequestId(prefix: String = "tx") -> String:
	if sessionNonce.is_empty():
		var _crypto := Crypto.new()
		sessionNonce = _crypto.generate_random_bytes(8).hex_encode()
	var _uid := "0"
	if is_instance_valid(Kernel) and Kernel.Account != null and Kernel.Account.has_method("AuthUid"):
		_uid = str(Kernel.Account.AuthUid())
	txSeq += 1
	return "%s_%s_%s_%d" % [prefix, _uid, sessionNonce, txSeq]


# 经数据权威执行意图购买事务（扣 → 发 → 失败回滚） .
func PurchaseAsync(offer: Dictionary, requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("purchase")
	return await authority.call("PurchaseAsync", self, offer, _reqId)


# 经数据权威执行意图领奖事务 .
func ClaimRewardAsync(sourceType: String, sourceId: String, grants: Array, requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("claim")
	return await authority.call("ClaimRewardAsync", self, sourceType, sourceId, grants, _reqId)


# 经数据权威执行意图合成事务 .
func CraftAsync(recipe: Dictionary, requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("craft")
	return await authority.call("CraftAsync", self, recipe, _reqId)


# 经数据权威按冻结结算包发奖 .
func SettleBattleAsync(packet: Dictionary, requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("battleSettle")
	return await authority.call("SettleBattleAsync", self, packet, _reqId)


# 当前是否启用账号级服务端羽毛钱包权威（不直连 Kernel，经 Saves 桥接）.
func IsFeatherRemote() -> bool:
	if Saves != null and Saves.has_method("IsFeatherRemote"):
		return bool(Saves.IsFeatherRemote())
	if Assets != null:
		var _raw: Variant = Assets.LoadJson("data/featureFlags.json", {})
		if _raw is Dictionary:
			return str((_raw as Dictionary).get("featherAuthority", "local")) == "remote"
	return false


# 消费羽毛（远端模式下强制走服务端意图事务；本地模式下走 SpendCurrencyAsync 供离线探针使用）.
func SpendFeatherAsync(action: String, requestId: String = "", goodsId: String = "", fallbackCost: int = 1) -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("feather_" + action)
	if IsFeatherRemote():
		if Saves == null or not Saves.has_method("SpendFeatherRemote"):
			await DataAuthority.YieldAsync()
			return {"ok": false, "error": "notAuthed", "requestId": _reqId}
		return await Saves.SpendFeatherRemote(action, _reqId, goodsId)
	if authority == null:
		await DataAuthority.YieldAsync()
		return {"ok": false, "error": "authorityMissing", "requestId": _reqId}
	var _safeCost := maxi(0, fallbackCost)
	var _res: Dictionary = await SpendCurrencyAsync("feather", _safeCost, _reqId)
	_res["spent"] = _safeCost if bool(_res.get("ok", false)) else 0
	_res["balance"] = GetCurrency("feather")
	return _res


# 领取激励视频羽毛奖励（远端模式下经服务端幂等/日限/冷却校验入账）.
func ClaimFeatherAdRewardAsync(requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("adReward")
	if IsFeatherRemote():
		if Saves == null or not Saves.has_method("ClaimFeatherAdRewardRemote"):
			await DataAuthority.YieldAsync()
			return {"ok": false, "error": "notAuthed", "requestId": _reqId}
		return await Saves.ClaimFeatherAdRewardRemote(_reqId)
	if authority == null:
		await DataAuthority.YieldAsync()
		return {"ok": false, "error": "authorityMissing", "requestId": _reqId}
	var _amount := 1
	if Assets != null:
		var _flags: Variant = Assets.LoadJson("data/featureFlags.json", {})
		if _flags is Dictionary:
			_amount = maxi(1, int((_flags as Dictionary).get("adRewardAmount", 1)))
	var _res: Dictionary = await AddCurrencyAsync("feather", _amount, _reqId)
	_res["granted"] = _amount if bool(_res.get("ok", false)) else 0
	_res["balance"] = GetCurrency("feather")
	return _res


# 羽毛商城购买（远端模式下价格/物品/数量全由服务端决定，扣款成功才按服务端回包发货）.
func PurchaseFeatherGoodsAsync(offer: Dictionary, requestId: String = "") -> Dictionary:
	var _reqId: String = requestId if not requestId.is_empty() else NextRequestId("shopBuy")
	if not IsFeatherRemote():
		return await PurchaseAsync(offer, _reqId)
	var _previewItem := str(offer.get("itemId", offer.get("item", "")))
	var _previewQty := maxi(1, int(offer.get("qty", 1)))
	if not _previewItem.is_empty() and not Item(_previewItem).is_empty() and not CanAcceptItemIncludingOverflow(_previewItem, _previewQty):
		await DataAuthority.YieldAsync()
		return {"ok": false, "error": "overflowFull", "requestId": _reqId}
	if Saves == null or not Saves.has_method("SpendFeatherRemote"):
		await DataAuthority.YieldAsync()
		return {"ok": false, "error": "notAuthed", "requestId": _reqId}
	var _spendRes: Dictionary = await Saves.SpendFeatherRemote("shopBuy", _reqId, str(offer.get("goodsId", "")))
	if not bool(_spendRes.get("ok", false)):
		return _spendRes
	var _grantedItem := str(_spendRes.get("item", ""))
	var _grantedQty := maxi(1, int(_spendRes.get("qty", 1)))
	var _granted: Dictionary = ApplyGrantItem(_grantedItem, _grantedQty, -1)
	if not bool(_granted.get("ok", false)):
		return {
			"ok": false,
			"error": str(_granted.get("error", "grantFailed")),
			"charged": true,
			"balance": int(_spendRes.get("balance", GetCurrency("feather"))),
			"requestId": _reqId,
		}
	var _out := _spendRes.duplicate(true)
	_out["granted"] = _granted.duplicate(true)
	return _out



# 经数据权威发普通物品 .
func AddItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:
	if ItemStackKey(defId) == "羽毛":
		if qty <= 0:
			return {"ok": false, "error": "qty"}
		AddCurrency("feather", qty)
		return {"ok": true, "currency": "feather", "qty": qty}
	return authority.call("GrantItem", self, defId, qty, targetSlot)



# 经数据权威异步发普通物品（真协程） .
func AddItemAsync(defId: String, qty: int = 1, targetSlot: int = -1, requestId: String = "") -> Dictionary:
	# 请求 id , 为空时自动生成 .
	var _reqId: String = requestId
	if _reqId.is_empty():
		_reqId = NextRequestId("grantItem")
	if ItemStackKey(defId) == "羽毛":
		if qty <= 0:
			await DataAuthority.YieldAsync()
			return {"ok": false, "error": "qty", "requestId": _reqId, "delta": {}, "state": {}}
		# 货币发放结果 .
		var _result: Dictionary = await AddCurrencyAsync("feather", qty, _reqId)
		_result["currency"] = "feather"
		_result["qty"] = qty
		return _result
	return await authority.call("GrantItemAsync", self, defId, qty, targetSlot, _reqId)



# 经数据权威发带实例数据的物品 .
func AddInstanceItem(instance: Dictionary, targetSlot: int = -1) -> Dictionary:
	return authority.call("GrantInstance", self, instance, targetSlot)



# 经数据权威异步发带实例数据的物品（真协程） .
func AddInstanceItemAsync(instance: Dictionary, targetSlot: int = -1, requestId: String = "") -> Dictionary:
	# 请求 id , 为空时自动生成 .
	var _reqId: String = requestId
	if _reqId.is_empty():
		_reqId = NextRequestId("grantInst")
	return await authority.call("GrantInstanceAsync", self, instance, targetSlot, _reqId)



# 标记一批新获得物品的 uid .
func MarkNewItems(uids: Array) -> void:
	# 逐个标记新物品 .
	for _raw in uids:
		# 新物品 uid .
		var _uid := str(_raw)
		if _uid.is_empty() or newItemUids.has(_uid):
			continue
		newItemUids.append(_uid)



# 是否是新获得物品 .
func IsNewItem(uid: String) -> bool:
	return not uid.is_empty() and newItemUids.has(uid)



# 清掉一个物品的新标记 .
func ClearNewItem(uid: String) -> void:
	if uid.is_empty():
		return
	newItemUids.erase(uid)



# 取新物品标记副本 .
func NewItemUids() -> Array:
	return newItemUids.duplicate()



# 本地发普通物品 , 优先补目标槽与已有堆叠 , 放不下进溢出背包 .
func ApplyGrantItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:
	if ItemStackKey(defId) == "羽毛":
		return AddItem(defId, qty, targetSlot)
	if qty <= 0:
		return {"ok": false, "error": "qty"}
	# 物品定义 .
	var _def := Item(defId)
	if _def.is_empty():
		return {"ok": false, "error": "unknownItem:" + defId}
	
	defId = ItemStackKey(defId)
	# 背包堆叠列表 .
	var _stacks: Array = Board()
	# 本次改动到的堆叠 .
	var _touched: Array = []
	# 本次实际增量明细（供意图事务精确回滚）.
	var _added: Array = []
	if targetSlot >= 0 and targetSlot < DataModelDefine.BAG_TOTAL:
		# 目标槽已有堆叠 .
		var _existing := StackAt(targetSlot)
		if _existing.is_empty():
			# 目标空槽单格不得超过堆叠上限，剩余数量继续走后续分堆/溢出栏逻辑 .
			var _slotQty := mini(qty, DataModelDefine.MAX_STACK)
			var _newStack := MakeStack(defId, _slotQty, targetSlot)
			_stacks.append(_newStack)
			_touched.append(_newStack)
			_added.append({"uid": str(_newStack.get("uid", "")), "qty": _slotQty})
			qty -= _slotQty
			if qty <= 0:
				AfterChange("add", _newStack)
				return {"ok": true, "stack": _newStack, "stacks": [_newStack], "added": _added, "overflow": false}
		if str(_existing.get("defId", "")) == defId and not _existing.has("equip"):
			# 目标槽可叠加数量 .
			var _addCount := mini(qty, DataModelDefine.MAX_STACK - int(_existing.get("qty", 1)))
			if _addCount > 0:
				_existing["qty"] = int(_existing.get("qty", 1)) + _addCount
				qty -= _addCount
				_touched.append(_existing)
				_added.append({"uid": str(_existing.get("uid", "")), "qty": _addCount})
				if qty <= 0:
					AfterChange("stack", _existing)
					return {"ok": true, "stack": _existing, "stacks": _touched, "added": _added, "overflow": false}
	# 先补已有同物堆叠 .
	for _stack in _stacks:
		if _stack.has("equip"):
			continue
		if str(_stack.get("defId", "")) == defId and int(_stack.get("qty", 0)) < DataModelDefine.MAX_STACK:
			# 当前堆叠可加数量 .
			var _canAdd := mini(qty, DataModelDefine.MAX_STACK - int(_stack.get("qty", 0)))
			_stack["qty"] = int(_stack.get("qty", 0)) + _canAdd
			qty -= _canAdd
			_touched.append(_stack)
			_added.append({"uid": str(_stack.get("uid", "")), "qty": _canAdd})
			if qty <= 0:
				AfterChange("stack", _stack)
				return {"ok": true, "stack": _stack, "stacks": _touched, "added": _added, "overflow": false}
	while qty > 0:
		# 找到的空槽 .
		var _free := FindFreeSlot()
		if _free < 0:
			# 溢出背包列表 , 非数组时重建 .
			var _overflow: Array = Saves.Data.get("inventory", []) if Saves.Data.get("inventory", []) is Array else []
			# 写入溢出栏前先预检总可用容量，避免半途写入溢出栏后失败未回滚 .
			var _ovAvailable := 0
			for _rawCheck in _overflow:
				if not (_rawCheck is Dictionary):
					continue
				var _chk: Dictionary = _rawCheck
				if _chk.has("equip"):
					continue
				if str(_chk.get("defId", "")) == defId and int(_chk.get("qty", 0)) < DataModelDefine.MAX_STACK:
					_ovAvailable += DataModelDefine.MAX_STACK - int(_chk.get("qty", 0))
			_ovAvailable += maxi(0, DataModelDefine.OVERFLOW_MAX_STACKS - _overflow.size()) * DataModelDefine.MAX_STACK
			if qty > _ovAvailable:
				# 精确回滚本次已写入背包的增量 .
				for _entry in _added:
					var _rb := _entry as Dictionary
					ApplyRemoveItem(str(_rb.get("uid", "")), int(_rb.get("qty", 0)))
				AfterChange("overflowFull", {"defId": defId, "droppedQty": qty})
				if ModuleRef != null and ModuleRef.Events() != null:
					ModuleRef.Events().Dispatch(Topics.UI_TOAST, {"text": "背包溢出栏已满，请先清理背包", "kind": "warn"})
				return {"ok": false, "error": "overflowFull", "stacks": [], "added": [], "overflow": true, "overflowFull": true, "droppedQty": qty}
			# 本次计划放进溢出栏的总数量 .
			var _overflowAdded := qty
			# 先合并进溢出栏里同 defId 且未满的非装备堆叠 .
			for _rawOverflow in _overflow:
				if qty <= 0:
					break
				if not (_rawOverflow is Dictionary):
					continue
				var _ovStack: Dictionary = _rawOverflow
				if _ovStack.has("equip"):
					continue
				if str(_ovStack.get("defId", "")) != defId or int(_ovStack.get("qty", 0)) >= DataModelDefine.MAX_STACK:
					continue
				var _ovCanAdd := mini(qty, DataModelDefine.MAX_STACK - int(_ovStack.get("qty", 0)))
				_ovStack["qty"] = int(_ovStack.get("qty", 0)) + _ovCanAdd
				qty -= _ovCanAdd
				_added.append({"uid": str(_ovStack.get("uid", "")), "qty": _ovCanAdd})
			# 合并后仍有剩余时按堆叠上限追加新条 .
			while qty > 0:
				var _ovChunk := mini(qty, DataModelDefine.MAX_STACK)
				var _ovNew := MakeStack(defId, _ovChunk, -1)
				_overflow.append(_ovNew)
				_added.append({"uid": str(_ovNew.get("uid", "")), "qty": _ovChunk})
				qty -= _ovChunk
			Saves.Data["inventory"] = _overflow
			AfterChange("overflow", {"defId": defId, "qty": _overflowAdded})
			return {"ok": true, "stacks": _touched, "added": _added, "overflow": true}
		# 本次新堆叠数量 .
		var _chunk := mini(qty, DataModelDefine.MAX_STACK)
		# 新建堆叠 .
		var _newStack := MakeStack(defId, _chunk, _free)
		_stacks.append(_newStack)
		_touched.append(_newStack)
		_added.append({"uid": str(_newStack.get("uid", "")), "qty": _chunk})
		qty -= _chunk
	AfterChange("add", {})
	return {"ok": true, "stacks": _touched, "added": _added, "overflow": false}



# 本地发带装备实例的物品 , 占一个独立槽位 .
func ApplyGrantInstance(instance: Dictionary, targetSlot: int = -1) -> Dictionary:
	if not (instance is Dictionary) or (instance as Dictionary).is_empty():
		return {"ok": false, "error": "badInstance"}
	# 定义 id .
	var _defId := str((instance as Dictionary).get("defId", ""))
	# 是否自动生成物 .
	var _generated := bool((instance as Dictionary).get("generated", false))
	
	if _defId.is_empty() and not _generated:
		return {"ok": false, "error": "badInstance"}
	if not _defId.is_empty() and Item(_defId).is_empty():
		return {"ok": false, "error": "unknownItem:" + _defId}
	if str((instance as Dictionary).get("name", "")).strip_edges().is_empty():
		return {"ok": false, "error": "badInstance"}
	# 最终落点槽位（棋盘满格时改落溢出栏，防合成失败退装或发装静默丢失） .
	var _slot := targetSlot
	if _slot < 0 or _slot >= DataModelDefine.BAG_TOTAL or not StackAt(_slot).is_empty():
		_slot = FindFreeSlot()
	if _slot < 0:
		var _overflow: Array = Saves.Data.get("inventory", []) if Saves.Data.get("inventory", []) is Array else []
		if _overflow.size() >= DataModelDefine.OVERFLOW_MAX_STACKS:
			if ModuleRef != null and ModuleRef.Events() != null:
				ModuleRef.Events().Dispatch(Topics.UI_TOAST, {"text": "背包溢出栏已满，请先清理背包", "kind": "warn"})
			return {"ok": false, "error": "overflowFull", "overflow": true, "overflowFull": true}
		var _ovStack := MakeStack(_defId, 1, -1)
		_ovStack["equip"] = (instance as Dictionary).duplicate(true)
		_overflow.append(_ovStack)
		Saves.Data["inventory"] = _overflow
		AfterChange("addInstanceOverflow", _ovStack)
		return {"ok": true, "stack": _ovStack, "overflow": true}
	# 新实例堆叠 .
	var _stack := MakeStack(_defId, 1, _slot)
	_stack["equip"] = (instance as Dictionary).duplicate(true)
	Board().append(_stack)
	AfterChange("addInstance", _stack)
	return {"ok": true, "stack": _stack, "overflow": false}



# 经数据权威按 uid 删物品 .
func RemoveUid(uid: String, qty: int = 1) -> bool:
	return bool(authority.call("RemoveItem", self, uid, qty))



# 经数据权威异步按 uid 删物品（真协程） .
func RemoveUidAsync(uid: Variant, qty: int = 1, requestId: String = "") -> Dictionary:
	# 统一转成字符串的 uid .
	var _uidStr: String = str(uid)
	# 请求 id , 为空时自动生成 .
	var _reqId: String = requestId
	if _reqId.is_empty():
		_reqId = NextRequestId("removeItem")
	return await authority.call("RemoveItemAsync", self, _uidStr, qty, _reqId)



# 本地按 uid 扣物品 , 棋盘与溢出背包都认 .
func ApplyRemoveItem(uid: String, qty: int = 1) -> bool:
	# 找到的堆叠 .
	var _stack := StackByUid(uid)
	if _stack.is_empty():
		return false
	if Board().has(_stack):
		return DecreaseStack(_stack, qty)
	# 溢出背包列表 .
	var _overflow: Array = Saves.Data.get("inventory", [])
	# 当前堆叠数量 .
	var _current := int(_stack.get("qty", 0))
	if _current < qty:
		return false
	# 按数量扣减溢出背包里的堆叠 .
	if _current == qty:
		_overflow.erase(_stack)
	else:
		_stack["qty"] = _current - qty
	Saves.Data["inventory"] = _overflow
	AfterChange("remove", _stack)
	return true



# 按槽位扣物品 .
func RemoveSlot(slot: int, qty: int = 1) -> bool:
	# 指定槽位堆叠 .
	var _stack := StackAt(slot)
	if _stack.is_empty():
		return false
	return DecreaseStack(_stack, qty)



# 统计某物品或特殊标签的总数量 .
func CountItem(defId: String) -> int:
	if ItemStackKey(defId) == "羽毛":
		return GetCurrency("feather")
	# 物品归一键 .
	var _key := ItemStackKey(defId)
	if _key.is_empty():
		return 0
	# 数量合计 .
	var _total := 0
	# 遍历全部堆叠 .
	for _stack in AllStacks():
		if IdText(str((_stack as Dictionary).get("defId", ""))) == _key:
			_total += int((_stack as Dictionary).get("qty", 0))
			continue
		
		if StackSpecialTag(_stack) == _key:
			_total += int((_stack as Dictionary).get("qty", 0))
	return _total



# 取堆叠上装备实例的特殊标签 .
func StackSpecialTag(stack: Dictionary) -> String:
	# 堆叠上的装备实例数据 .
	var _payload: Variant = stack.get("equip", null)
	if _payload is Dictionary and not (_payload as Dictionary).is_empty():
		return IdText(str((_payload as Dictionary).get("specialTag", "")))
	return ""



# 按物品键从棋盘与溢出背包扣足数量 .
func TakeItem(defId: String, qty: int) -> bool:
	if ItemStackKey(defId) == "羽毛":
		return SpendCurrency("feather", qty)
	if qty <= 0:
		return true
	if CountItem(defId) < qty:
		return false
	# 物品归一键 .
	var _key := ItemStackKey(defId)
	# 遍历全部堆叠扣取 .
	for _stack in AllStacks():
		if qty <= 0:
			break
		if IdText(str((_stack as Dictionary).get("defId", ""))) != _key 				and StackSpecialTag(_stack) != _key:
			continue
		# 本次扣取数量 .
		var _take := mini(qty, int((_stack as Dictionary).get("qty", 0)))
		if int((_stack as Dictionary).get("slot", -1)) >= 0:
			RemoveSlot(int((_stack as Dictionary).get("slot", -1)), _take)
		else:
			RemoveUid(str((_stack as Dictionary).get("uid", "")), _take)
		qty -= _take
	return qty <= 0




# 取堆叠归一键 , 优先 tag , 再名称 , 最后 id .
func ItemStackKey(defId: String) -> String:
	# 物品定义 .
	var _def := Item(defId)
	if _def.is_empty():
		return IdText(defId)
	# 物品标签 .
	var _tag := IdText(str(_def.get("tag", "")))
	if _tag.is_empty():
		_tag = IdText(str(_def.get("name", "")))
	return _tag if not _tag.is_empty() else IdText(str(_def.get("id", defId)))



# 扣减堆叠数量 , 扣空时移除该堆叠 .
func DecreaseStack(stack: Dictionary, qty: int) -> bool:
	if qty <= 0:
		return false
	# 当前堆叠数量 .
	var _current := int(stack.get("qty", 0))
	if _current < qty:
		return false
	if _current == qty:
		Board().erase(stack)
		DrainOverflowToBoard()
	else:
		stack["qty"] = _current - qty
	AfterChange("remove", stack)
	return true



# 把堆叠分出一份放到指定背包或任意空槽 .
func SplitStack(uid: String, qty: int, bag: int = -1) -> Dictionary:
	# 找到的堆叠 .
	var _stack := StackByUid(uid)
	if _stack.is_empty():
		return {"ok": false, "error": "missingStack", "message": "物件不存在"}
	# 原堆叠数量 .
	var _total := int(_stack.get("qty", 0))
	if qty <= 0 or _total <= 1 or qty >= _total:
		return {"ok": false, "error": "badQty", "message": "分离数量必须在 1 到 %d 之间" % maxi(0, _total - 1)}
	# 目标空槽 .
	var _targetSlot := -1
	if bag >= 0 and bag < DataModelDefine.BAG_COUNT:
		_targetSlot = FreeSlotInBag(bag)
	else:
		_targetSlot = FindFreeSlot()
	if _targetSlot < 0:
		return {"ok": false, "error": "bagFull", "message": "背包已满，无法分离"}
	# 物品定义 id .
	var _defId := str(_stack.get("defId", ""))
	_stack["qty"] = _total - qty
	# 分离出的新堆叠 .
	var _newStack := MakeStack(_defId, qty, _targetSlot)
	Board().append(_newStack)
	AfterChange("split", {"uid": uid, "qty": qty, "slot": _targetSlot})
	return {"ok": true, "uid": _newStack.get("uid", ""), "slot": _targetSlot, "stack": _newStack}



# 背包槽之间拖放 , 处理移动，叠堆，进阶合成与互换 .
func CombineSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": false, "error": "sameSlot"}
	# 源槽位堆叠 .
	var _source := StackAt(fromSlot)
	# 目标槽位堆叠 .
	var _target := StackAt(toSlot)
	# 源物品定义 .
	var _sourceDef := Item(str(_source.get("defId", "")))
	# 目标物品定义 .
	var _targetDef := Item(str(_target.get("defId", "")))
	# 拖放合并方案 .
	var _plan: Dictionary = DATA_LOGIC.PlanCombine(_source, _target, _sourceDef, _targetDef, DataModelDefine.MAX_STACK)
	# 方案动作 .
	var _action := str(_plan.get("action", "none"))
	if _action == "none":
		return {"ok": false, "error": str(_plan.get("error", ""))}
	if _action == "move":
		_source["slot"] = toSlot
		AfterChange("move", _source)
		return {"ok": true, "action": "move", "stack": _source}
	if _action == "stack":
		# 叠加数量 .
		var _addCount := int(_plan.get("add", 0))
		_target["qty"] = int(_target.get("qty", 0)) + _addCount
		DecreaseStack(_source, _addCount)
		AfterChange("stack", _target)
		return {"ok": true, "action": "stack", "stack": _target}
	if _action == "merge":
		# 进阶产物 id .
		var _nextId := str(_sourceDef.get("next", ""))
		# 进阶产物定义 .
		var _nextDef := Item(_nextId)
		if _nextDef.is_empty():
			return {"ok": false, "error": "missingNext"}
		DecreaseStack(_source, 1)
		DecreaseStack(_target, 1)
		# 产物槽位 .
		var _resultSlot := toSlot if StackAt(toSlot).is_empty() else FindFreeSlot()
		if _resultSlot < 0:
			AddItem(_nextId, 1)
		else:
			Board().append(MakeStack(_nextId, 1, _resultSlot))
		# 统计数据 .
		var _stats: Dictionary = Saves.Data.get("statistics", {})
		_stats["merges"] = int(_stats.get("merges", 0)) + 1
		Saves.Data["statistics"] = _stats
		AfterChange("merge", {"from": fromSlot, "to": toSlot, "output": _nextId})
		return {"ok": true, "action": "merge", "outputId": _nextId, "output": _nextDef}
	
	# 源槽位原值 .
	var _sourceSlot := int(_source.get("slot", fromSlot))
	_source["slot"] = int(_target.get("slot", toSlot))
	_target["slot"] = _sourceSlot
	AfterChange("swap", {"from": fromSlot, "to": toSlot})
	return {"ok": true, "action": "swap"}



# 判断两个槽位能否进阶合成 .
func CanMergeSlots(fromSlot: int, toSlot: int) -> bool:
	# 源槽位堆叠 .
	var _source := StackAt(fromSlot)
	# 目标槽位堆叠 .
	var _target := StackAt(toSlot)
	if _source.is_empty() or _target.is_empty():
		return false
	return DATA_LOGIC.CanMerge(Item(str(_source.get("defId", ""))), Item(str(_target.get("defId", ""))))



# 生成进阶合成提示文案 .
func MergeHint(slot: int) -> String:
	# 指定槽位堆叠 .
	var _stack := StackAt(slot)
	if _stack.is_empty():
		return ""
	# 物品定义 .
	var _def := Item(str(_stack.get("defId", "")))
	# 进阶产物 id .
	var _nextId := str(_def.get("next", ""))
	if _nextId.is_empty():
		return ""
	# 进阶产物定义 .
	var _nextDef := Item(_nextId)
	return "2 × %s => %s" % [_def.get("name", ""), _nextDef.get("name", "")]



# 按掉落池键抽奖并发放 .
func GrantLoot(poolKey: String, count: int = 1, rng: RandomNumberGenerator = null) -> Array:
	return GrantLootEntries(GetLootTable(poolKey), count, rng)



# 设置任务掉落倍率 , 归一物品键并过滤无效倍率 .
func SetLootBonus(bonus: Dictionary) -> void:
	# 归一后的倍率表 .
	var _normalized: Dictionary = {}
	# 遍历传入倍率项 .
	for _rawKey in bonus.keys():
		# 归一物品键 .
		var _key := ItemStackKey(str(_rawKey))
		# 倍率值 .
		var _multiplier := maxf(float(bonus[_rawKey]), 1.0)
		if _key.is_empty() or is_equal_approx(_multiplier, 1.0):
			continue
		_normalized[_key] = maxf(_multiplier, float(_normalized.get(_key, 1.0)))
	taskLoot.SetTaskMultipliers(_normalized)



# 清空任务掉落加成 .
func ClearLootBonus() -> void:
	taskLoot.Clear()



# 取某物品的任务掉落倍率 .
func LootBonusFor(defId: String) -> float:
	return taskLoot.MultiplierFor(ItemStackKey(defId))



# 取当前任务掉落倍率表 .
func LootBonusMap() -> Dictionary:
	return taskLoot.Multipliers()



# 按任务掉落加成放大掉率 .
func TaskLootChance(itemId: String, baseChance: float) -> float:
	return taskLoot.BoostChance(ItemStackKey(itemId), baseChance)



# 按权重从掉落条目抽 count 次并发放 , 额外发任务加成奖励 .
func GrantLootEntries(entries: Array, count: int = 1, rng: RandomNumberGenerator = null) -> Array:
	# 本次发放记录 .
	var _granted: Array = []
	if entries.is_empty():
		return _granted
	# 本次使用的随机数发生器 .
	var _localRng := rng
	if _localRng == null:
		_localRng = RandomNumberGenerator.new()
		_localRng.randomize()
	# 按次数抽奖 .
	for _i in range(count):
		# 抽中的条目 .
		var _picked := DATA_LOGIC.PickWeighted(entries, _localRng)
		if _picked.is_empty():
			continue
		# 抽中物品 id .
		var _defId := str(_picked.get("id", ""))
		# 抽中数量 .
		var _qty := int(_picked.get("qty", 1))
		if _defId.is_empty():
			continue
		AddItem(_defId, _qty)
		_granted.append({"id": _defId, "qty": _qty})
	# 发放任务加成奖励 .
	for _bonus in taskLoot.BonusEntries(entries, _granted, _localRng):
		# 加成物品 id .
		var _bonusId := str((_bonus as Dictionary).get("id", ""))
		# 加成数量 .
		var _bonusQty := int((_bonus as Dictionary).get("qty", 1))
		if _bonusId.is_empty() or _bonusQty <= 0:
			continue
		AddItem(_bonusId, _bonusQty)
		_granted.append({"id": _bonusId, "qty": _bonusQty})
	return _granted



# 按字符串或字典条目批量发物品 .
func GrantItems(entries: Array) -> Array:
	# 本次发放记录 .
	var _granted: Array = []
	# 遍历待发条目 .
	for _entry in entries:
		if _entry is String:
			AddItem(str(_entry), 1)
			_granted.append({"id": str(_entry), "qty": 1})
		elif _entry is Dictionary:
			# 条目物品 id .
			var _defId := str(_entry.get("id", ""))
			# 条目数量 .
			var _qty := int(_entry.get("qty", 1))
			if not _defId.is_empty():
				AddItem(_defId, _qty)
				_granted.append({"id": _defId, "qty": _qty})
	return _granted



# 生成带来源命名空间的客户端物品 uid（Crypto 会话 nonce + 自增序号，禁用进程时钟）.
func NextItemUid() -> String:
	if sessionNonce.is_empty():
		var _crypto := Crypto.new()
		sessionNonce = _crypto.generate_random_bytes(8).hex_encode()
	uidCounter += 1
	return "c:%s:%d" % [sessionNonce, uidCounter]


# 生成一个新堆叠 , 分配唯一 uid .
func MakeStack(defId: String, qty: int, slot: int) -> Dictionary:
	return {
		"uid": NextItemUid(),
		"defId": defId,
		"qty": qty,
		"slot": slot,
	}



# 找背包棋盘第一个空槽 .
func FindFreeSlot() -> int:
	return DATA_LOGIC.FindFreeSlot(Board(), DataModelDefine.BAG_TOTAL)



# 清理棋盘脏数据 , 丢弃未知物品与非法槽位 , 补 uid 并钳数量 .
func NormalizeBoard() -> void:
	# 清理后的堆叠列表 .
	var _clean: Array = []
	# 已见槽位表 .
	var _seenSlots: Dictionary = {}
	# 遍历棋盘堆叠 .
	for _stack in Board():
		if not (_stack is Dictionary):
			continue
		# 物品定义 id .
		var _defId := str(_stack.get("defId", ""))
		if Item(_defId).is_empty():
			continue
		# 槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= DataModelDefine.BAG_TOTAL or _seenSlots.has(_slot):
			continue
		# 记录槽位并修正数量和 uid .
		_seenSlots[_slot] = true
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, DataModelDefine.MAX_STACK)
		if str(_stack.get("uid", "")).is_empty():
			_stack["uid"] = NextItemUid()
		_clean.append(_stack)
	Saves.Data["board"] = _clean
	DrainOverflowToBoard()
	Saves.MarkDirty()


# 将溢出栏（inventory）中的物品自动回填至背包空位或同 defId 未满堆叠，防止“只进不出”变成隐形物品 .
func DrainOverflowToBoard() -> int:
	if drainingOverflow or Saves == null:
		return 0
	var _rawOv: Variant = Saves.Data.get("inventory", null)
	if not (_rawOv is Array) or (_rawOv as Array).is_empty():
		return 0
	drainingOverflow = true
	var _overflow: Array = _rawOv
	var _board: Array = Board()
	var _moved := 0
	var _idx := 0
	while _idx < _overflow.size():
		var _rawEntry: Variant = _overflow[_idx]
		if not (_rawEntry is Dictionary):
			_overflow.remove_at(_idx)
			continue
		var _entry: Dictionary = _rawEntry
		var _defId := str(_entry.get("defId", ""))
		var _isEquip := _entry.has("equip") and (_entry.get("equip") is Dictionary) and not (_entry.get("equip") as Dictionary).is_empty()
		if _isEquip:
			var _freeEq := FindFreeSlot()
			if _freeEq < 0:
				_idx += 1
				continue
			_entry["slot"] = _freeEq
			_board.append(_entry)
			_overflow.remove_at(_idx)
			_moved += 1
			continue
		var _qty := int(_entry.get("qty", 0))
		if _qty <= 0:
			_overflow.remove_at(_idx)
			continue
		# 先合并进背包已有的同 defId 未满非装备堆叠 .
		for _bRaw in _board:
			if _qty <= 0:
				break
			if not (_bRaw is Dictionary):
				continue
			var _bStack: Dictionary = _bRaw
			if _bStack.has("equip"):
				continue
			if str(_bStack.get("defId", "")) != _defId:
				continue
			var _room := DataModelDefine.MAX_STACK - int(_bStack.get("qty", 0))
			if _room <= 0:
				continue
			var _take := mini(_qty, _room)
			_bStack["qty"] = int(_bStack.get("qty", 0)) + _take
			_qty -= _take
			_moved += _take
		# 仍有剩余时尝试放进背包空槽 .
		var _removed := false
		while _qty > 0:
			var _freeSlot := FindFreeSlot()
			if _freeSlot < 0:
				break
			var _chunk := mini(_qty, DataModelDefine.MAX_STACK)
			if _chunk == _qty and _idx < _overflow.size() and _overflow[_idx] == _entry:
				_entry["slot"] = _freeSlot
				_entry["qty"] = _chunk
				_board.append(_entry)
				_qty = 0
				_moved += _chunk
				_overflow.remove_at(_idx)
				_removed = true
				break
			var _newStack := MakeStack(_defId, _chunk, _freeSlot)
			_board.append(_newStack)
			_qty -= _chunk
			_moved += _chunk
		if _qty <= 0:
			if not _removed and _idx < _overflow.size() and _overflow[_idx] == _entry:
				_overflow.remove_at(_idx)
		else:
			_entry["qty"] = _qty
			_idx += 1
	Saves.Data["inventory"] = _overflow
	drainingOverflow = false
	if _moved > 0:
		Saves.MarkDirty()
	return _moved



# 清理合成盒脏数据 , 规则同背包整理 .
func NormalizeCube() -> void:
	# 清理后的堆叠列表 .
	var _clean: Array = []
	# 已见槽位表 .
	var _seenSlots: Dictionary = {}
	# 遍历合成盒堆叠 .
	for _stack in Cube():
		if not (_stack is Dictionary):
			continue
		# 物品定义 id .
		var _defId := str(_stack.get("defId", ""))
		if Item(_defId).is_empty():
			continue
		# 槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= DataModelDefine.CUBE_SIZE or _seenSlots.has(_slot):
			continue
		# 记录槽位并修正数量和 uid .
		_seenSlots[_slot] = true
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, DataModelDefine.MAX_STACK)
		if str(_stack.get("uid", "")).is_empty():
			_stack["uid"] = NextItemUid()
		_clean.append(_stack)
	Saves.Data["cube"] = _clean
	Saves.MarkDirty()



# 背包或合成盒变更后的统一收尾 , 当前只标脏 .
func AfterChange(_action: String, _payload: Variant) -> void:
	Saves.MarkDirty()




# 取某货币余额 .
func GetCurrency(key: String) -> int:
	if key in ["gold", "feather"] and Kernel.Roster != null:
		return int(Kernel.Roster.sharedCurrencies().get(key, 0))
	# 货币字典 .
	var _currencies: Dictionary = Saves.Data.get("profile", {}).get("currencies", {})
	return int(_currencies.get(key, 0))



# 经数据权威加货币 .
func AddCurrency(key: String, amount: int) -> void:
	authority.call("GrantCurrency", self, key, amount)



# 经数据权威异步加货币（真协程） .
func AddCurrencyAsync(key: String, amount: int, requestId: String = "") -> Dictionary:
	# 请求 id , 为空时自动生成 .
	var _reqId: String = requestId
	if _reqId.is_empty():
		_reqId = NextRequestId("grantCur")
	return await authority.call("GrantCurrencyAsync", self, key, amount, _reqId)



# 本地改货币余额 , 不低于 0 , 标脏并广播货币变化 .
func ApplyCurrencyDelta(key: String, amount: int) -> void:
	if amount == 0:
		return
	# 角色档案段 .
	var _profile: Dictionary = Saves.Data.get("profile", {})
	# 货币字典 .
	var _currencies: Dictionary = _profile.get("currencies", {})
	if key in ["gold", "feather"] and Kernel.Roster != null:
		var shared := Kernel.Roster.sharedCurrencies()
		shared[key] = maxi(0, int(shared.get(key, 0)) + amount)
		_currencies[key] = shared[key]
	else:
		_currencies[key] = maxi(0, int(_currencies.get(key, 0)) + amount)
	_profile["currencies"] = _currencies
	Saves.Data["profile"] = _profile
	Saves.MarkDirty()
	ModuleRef.Events().Dispatch(Topics.CURRENCY_CHANGED, {"key": key, "value": _currencies[key]})



# 经数据权威扣货币 .
func SpendCurrency(key: String, amount: int) -> bool:
	return bool(authority.call("SpendCurrency", self, key, amount))



# 经数据权威异步扣货币（真协程） .
func SpendCurrencyAsync(key: String, amount: int, requestId: String = "") -> Dictionary:
	# 请求 id , 为空时自动生成 .
	var _reqId: String = requestId
	if _reqId.is_empty():
		_reqId = NextRequestId("spendCur")
	return await authority.call("SpendCurrencyAsync", self, key, amount, _reqId)



# 累加一项统计值 .
func AddStat(key: String, amount: int = 1) -> void:
	# 统计数据 .
	var _stats: Dictionary = Saves.Data.get("statistics", {})
	_stats[key] = int(_stats.get(key, 0)) + amount
	Saves.Data["statistics"] = _stats
	Saves.MarkDirty()



# 取统计数据字典 .
func Statistics() -> Dictionary:
	return Saves.Data.get("statistics", {}) as Dictionary



# 取角色档案字典 .
func Profile() -> Dictionary:
	return Saves.Data.get("profile", {}) as Dictionary
