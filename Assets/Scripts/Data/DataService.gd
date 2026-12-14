class_name DataService
extends RefCounted





@warning_ignore("shadowed_global_identifier")

const DATA_LOGIC := preload("res://Assets/Scripts/Data/DataLogic.gd")

const LOCAL_AUTHORITY := preload("res://Assets/Scripts/Core/authority/LocalDataAuthority.gd")

const REMOTE_AUTHORITY := preload("res://Assets/Scripts/Core/authority/RemoteDataAuthority.gd")

const AUTHORITY_MODEL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

const TASK_LOOT_DECORATOR := preload("res://Assets/Scripts/Data/TaskLootDecorator.gd")


var Saves: SaveStore

var Assets: AssetGateway

var ModuleRef: Node

var authority: RefCounted = null

var tables: Dictionary = {}

var items: Dictionary = {}

var itemsById: Dictionary = {}

var indexes: Dictionary = {}

var uidCounter := 0

var taskLoot = TASK_LOOT_DECORATOR.new()

var newItemUids: Array = []



static func IdText(value: Variant) -> String:
	return DATA_LOGIC.IdText(value)



func Setup(module: Node) -> bool:
	ModuleRef = module
	Saves = module.Saves()
	Assets = module.Assets()
	authority = MakeAuthority()
	for _tableName in DataModelDefine.REQUIRED_TABLES:
		var _data: Variant = Assets.LoadJson("data/%s.json" % _tableName, null)
		if _data == null:
			push_error("缺少内容表: data/%s.json" % _tableName)
			return false
		tables[_tableName] = _data
	BuildIndexes()
	return true




const CRAFT_TEST_GRANTS := {
	"人参": 12, "白术": 12, "茯苓": 12, "甘草": 12,
	"当归": 12, "川芎": 12, "白芍": 12, "熟地黄": 12,
	"山茱萸": 12, "山药": 12, "泽泻": 12, "牡丹皮": 12,
	"桂枝": 12, "生姜": 12, "大枣": 12, "柴胡": 12,
	"黄芩": 12, "半夏": 12,
}

const CRAFT_TEST_BLUEPRINTS := {
	"四君子汤·图纸": 1, "四物汤·图纸": 1, "六味地黄丸·图纸": 1,
	"桂枝汤·图纸": 1, "小柴胡汤·图纸": 1,
}

const CRAFT_TEST_ENCHANT_BLUEPRINTS := {
	"主手武器·触发效果图纸": 1, "副手武器·触发效果图纸": 1,
	"头盔·触发效果图纸": 1, "左肩甲·触发效果图纸": 1,
}

const CRAFT_TEST_ENCHANT_BLUEPRINTS_V2 := {
	"左手套·属性附魔图纸": 1, "胸甲·触发效果图纸": 1,
	"靴子·触发效果图纸": 1, "腰带·属性附魔图纸": 1,
}

const CRAFT_TEST_TALISMAN_GRANTS := {
	"透视符·图纸": 1, "神行符·图纸": 1,
	"透视符": 2, "神行符": 2, "隐秘水晶": 10,
}

const CRAFT_TEST_RUNE_CUBE_GRANTS := {
	"学徒战靴": 8, "学徒皮甲": 8, "学徒宽斧": 8,
	"铁矿石": 20, "皮革": 20, "宁神花": 20, "空瓶": 10,
	"雷符": 10, "风符": 10,
}

const DIG_REVEAL_GRANT := {"透视符": 5}

const DIG_REVEAL_GRANT_EXTRA := {"透视符": 99}

const CRAFT_TEST_UNLEARN := [
	"四君子汤·图纸", "四物汤·图纸", "六味地黄丸·图纸",
	"桂枝汤·图纸", "小柴胡汤·图纸",
]



func SeedCraftTestIfNeeded() -> void:
	var _kernel: Variant = ModuleRef.KernelRef if ModuleRef != null else null
	if _kernel == null or _kernel.Config == null:
		return
	var _debugCfg: Variant = _kernel.Config.Config().get("debug", {})
	if not (_debugCfg is Dictionary) or not bool((_debugCfg as Dictionary).get("craftTestSeed", false)):
		return
	var _flags: Dictionary = Saves.Data.get("flags", {})
	var _changed := false
	if not bool(_flags.get("craftTestUnlearnV1", false)):
		var _learned: Array = CraftLearned()
		var _removed := 0
		for _tag in CRAFT_TEST_UNLEARN:
			if _learned.has(str(_tag)):
				_learned.erase(str(_tag))
				_removed += 1
		_flags["craftTestUnlearnV1"] = true
		_changed = true
		if _removed > 0:
			print("[CRAFT_TEST] 撤销直写已学会 %d 条" % _removed)
	if not bool(_flags.get("craftTestSeedV1", false)):
		var _failed: Array = []
		for _tag in CRAFT_TEST_GRANTS:
			var _result: Dictionary = AddItem(str(_tag), int(CRAFT_TEST_GRANTS[_tag]))
			if not bool(_result.get("ok", false)):
				_failed.append(str(_tag))
		_flags["craftTestSeedV1"] = true
		_changed = true
		if _failed.is_empty():
			print("[CRAFT_TEST] 已发放制作测试物资")
		else:
			push_warning("[CRAFT_TEST] 发放失败: %s" % "、".join(_failed))
	if not bool(_flags.get("debugGrantXrayFeatherV1", false)):
		var _failedGrant: Array = []
		for _pair in [["透视符", 100], ["羽毛", 1000]]:
			var _grant: Dictionary = AddItem(str(_pair[0]), int(_pair[1]))
			if not bool(_grant.get("ok", false)):
				_failedGrant.append(str(_pair[0]))
		_flags["debugGrantXrayFeatherV1"] = true
		_changed = true
		if _failedGrant.is_empty():
			print("[DEBUG_GRANT] 已发放 透视符×100 羽毛×1000")
		else:
			push_warning("[DEBUG_GRANT] 发放失败: %s" % "、".join(_failedGrant))
	if not bool(_flags.get("craftTestBpV1", false)):
		var _granted := 0
		for _tag in CRAFT_TEST_BLUEPRINTS:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_BLUEPRINTS[_tag]))
			_granted += 1
		_flags["craftTestBpV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放测试图纸 %d 张" % _granted)
	if not bool(_flags.get("craftTestGoldV1", false)):
		AddCurrency("gold", 500)
		_flags["craftTestGoldV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放测试金币 500")
	if not bool(_flags.get("craftTestEnchantV1", false)):
		var _grantedBp := 0
		for _tag in CRAFT_TEST_ENCHANT_BLUEPRINTS:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_ENCHANT_BLUEPRINTS[_tag]))
			_grantedBp += 1
		AddCurrency("enchantDust", 30)
		_flags["craftTestEnchantV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放附魔图纸 %d 张 + 附魔尘 30" % _grantedBp)
	if not bool(_flags.get("craftTestEnchantV2", false)):
		var _grantedBp2 := 0
		for _tag in CRAFT_TEST_ENCHANT_BLUEPRINTS_V2:
			if CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag)):
				continue
			AddItem(str(_tag), int(CRAFT_TEST_ENCHANT_BLUEPRINTS_V2[_tag]))
			_grantedBp2 += 1
		_flags["craftTestEnchantV2"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放后四张附魔图纸 %d 张" % _grantedBp2)
	if not bool(_flags.get("craftTestTalismanV1", false)):
		var _grantedTalisman := 0
		for _tag in CRAFT_TEST_TALISMAN_GRANTS:
			var _qty := int(CRAFT_TEST_TALISMAN_GRANTS[_tag])
			AddItem(str(_tag), _qty)
			_grantedTalisman += 1
		_flags["craftTestTalismanV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放符箓测试内容 %d 项" % _grantedTalisman)
	if not bool(_flags.get("craftTestRuneCubeV1", false)):
		var _grantedRuneCube := 0
		for _tag in CRAFT_TEST_RUNE_CUBE_GRANTS:
			var _qty := int(CRAFT_TEST_RUNE_CUBE_GRANTS[_tag])
			if str(_tag).ends_with("图纸") and (CountItem(str(_tag)) > 0 or IsRecipeLearned(str(_tag))):
				continue
			if not str(_tag).ends_with("图纸") and CountItem(str(_tag)) > 0:
				continue
			AddItem(str(_tag), _qty)
			_grantedRuneCube += 1
		_flags["craftTestRuneCubeV1"] = true
		_changed = true
		print("[CRAFT_TEST] 已发放合成盒整备物资 %d 项" % _grantedRuneCube)
	
	if not bool(_flags.get("craftTestRuneCubeV2", false)):
		var _staleNames := [
			"合成·雷纹皮甲·图纸", "合成·风纹战靴·图纸",
			"合成·灵纹长剑·图纸", "合成·金创药·图纸",
		]
		var _cleaned := 0
		var _staleStacks: Array = []
		for _raw in Board():
			if _raw is Dictionary and _staleNames.has(str((_raw as Dictionary).get("defId", ""))):
				_staleStacks.append({
					"uid": str((_raw as Dictionary).get("uid", "")),
					"qty": int((_raw as Dictionary).get("qty", 1)),
				})
		for _stale in _staleStacks:
			if RemoveUid(str(_stale.get("uid", "")), int(_stale.get("qty", 1))):
				_cleaned += 1
		_flags["craftTestRuneCubeV2"] = true
		_changed = true
		if _cleaned > 0:
			print("[CRAFT_TEST] 已清理作废的合成图纸 %d 件" % _cleaned)
	
	if not bool(_flags.get("digRevealSeedV1", false)):
		for _tag in DIG_REVEAL_GRANT:
			AddItem(str(_tag), int(DIG_REVEAL_GRANT[_tag]))
		_flags["digRevealSeedV1"] = true
		_changed = true
		print("[DIG_TEST] 已发放透视符 %d 张" % int(DIG_REVEAL_GRANT["透视符"]))
	if not bool(_flags.get("digRevealSeedV2", false)):
		for _tag in DIG_REVEAL_GRANT_EXTRA:
			AddItem(str(_tag), int(DIG_REVEAL_GRANT_EXTRA[_tag]))
		_flags["digRevealSeedV2"] = true
		_changed = true
		print("[DIG_TEST] 追加发放透视符 %d 张" % int(DIG_REVEAL_GRANT_EXTRA["透视符"]))
	if _changed:
		Saves.Data["flags"] = _flags
		Saves.MarkDirty()



func MakeAuthority() -> RefCounted:
	var _raw: Variant = {}
	if Assets != null:
		_raw = Assets.LoadJson("data/featureFlags.json", {})
	var _flags: Dictionary = _raw if _raw is Dictionary else {}
	var _mode := AUTHORITY_MODEL.ModeFromFlags(_flags, "economyAuthority")
	if _mode == AUTHORITY_MODEL.AUTH_REMOTE:
		return REMOTE_AUTHORITY.new()
	return LOCAL_AUTHORITY.new()



func AuthorityMode() -> String:
	if authority == null:
		return AUTHORITY_MODEL.AUTH_LOCAL
	return str(authority.call("AuthorityMode"))



func SeedStarterIfNeeded() -> void:
	if bool(Saves.Data.get("flags", {}).get("starterGranted", false)):
		return
	var _starter: Array = GetLootTable("starter")
	for _entry in _starter:
		if _entry is String:
			AddItem(str(_entry), 1)
		elif _entry is Dictionary:
			AddItem(str(_entry.get("id", "")), int(_entry.get("qty", 1)))
	Saves.SetValue("flags/starterGranted", true)
	Saves.MarkDirty()



func OnPlayerLoaded() -> void:
	NormalizeBoard()
	NormalizeCube()
	SeedStarterIfNeeded()
	SeedCraftTestIfNeeded()



func BuildIndexes() -> void:
	indexes = DATA_LOGIC.BuildIndexes(tables)
	items = indexes["items"]
	
	itemsById = {}
	for _key in items.keys():
		var _row: Dictionary = items[_key]
		var _numeric := IdText(_row.get("id", ""))
		if not _numeric.is_empty():
			itemsById[_numeric] = _row



func Table(tableName: String) -> Variant:
	return tables.get(tableName, null)



func CraftTable(tableName: String) -> Variant:
	var _key := tableName.strip_edges()
	if _key.is_empty():
		return []
	if tables.has(_key):
		return tables[_key]
	var _loaded: Variant = Assets.LoadJson("data/%s.json" % _key, null)
	if _loaded is Array:
		tables[_key] = _loaded
		return _loaded
	return []



func Item(defId: String) -> Dictionary:
	var _row: Dictionary = items.get(IdText(defId), {}) as Dictionary
	if _row.is_empty():
		return itemsById.get(IdText(defId), {}) as Dictionary
	return _row



func Hero(heroId: String) -> Dictionary:
	return indexes["heroes"].get(IdText(heroId), {}) as Dictionary



func Skill(skillId: String) -> Dictionary:
	return indexes["skills"].get(IdText(skillId), {}) as Dictionary



func Status(statusId: String) -> Dictionary:
	return indexes["statuses"].get(IdText(statusId), {}) as Dictionary




func Enemy(enemyId: String) -> Dictionary:
	var _row: Dictionary = indexes["heroes"].get(IdText(enemyId), {}) as Dictionary
	if _row.is_empty():
		_row = indexes["enemies"].get(IdText(enemyId), {}) as Dictionary
	return _row



func Artifact(artifactId: String) -> Dictionary:
	return indexes["artifacts"].get(IdText(artifactId), {}) as Dictionary



func Talent(talentId: String) -> Dictionary:
	return indexes["talents"].get(IdText(talentId), {}) as Dictionary



func TalentTree(talentTreeId: String) -> Dictionary:
	return indexes["talentTrees"].get(IdText(talentTreeId), {}) as Dictionary



func TalentNode(talentNodeId: String) -> Dictionary:
	return indexes["talentNodes"].get(IdText(talentNodeId), {}) as Dictionary



func HeartMethod(heartId: String) -> Dictionary:
	return indexes["heartMethods"].get(IdText(heartId), {}) as Dictionary



func Affix(affixId: String) -> Dictionary:
	return indexes["affixes"].get(IdText(affixId), {}) as Dictionary



func EnchantRecipe(recipeId: String) -> Dictionary:
	return indexes["enchantRecipes"].get(IdText(recipeId), {}) as Dictionary



func NpcShop(shopTag: String) -> Dictionary:
	return indexes.get("npcShops", {}).get(IdText(shopTag), {}) as Dictionary



func NpcTeach(teachTag: String) -> Dictionary:
	return indexes.get("npcTeach", {}).get(IdText(teachTag), {}) as Dictionary





func CraftLearned() -> Array:
	var _meta: Dictionary = Saves.Data.get("meta", {})
	if not (_meta.get("craftLearned") is Array):
		_meta["craftLearned"] = []
		Saves.Data["meta"] = _meta
	return _meta["craftLearned"]



func IsRecipeLearned(blueprintTag: String) -> bool:
	var _key := IdText(blueprintTag)
	if _key.is_empty():
		return false
	return CraftLearned().has(_key)



func LearnRecipe(blueprintTag: String) -> bool:
	var _key := IdText(blueprintTag)
	if _key.is_empty() or IsRecipeLearned(_key):
		return false
	CraftLearned().append(_key)
	Saves.MarkDirty()
	return true



func MapDef(mapId: String) -> Dictionary:
	return indexes["maps"].get(IdText(mapId), {}) as Dictionary



func AllMaps() -> Array:
	return tables.get("maps", [])



func GraphMaps() -> Array:
	return tables.get("graphMaps", [])



func GraphMapDef(mapId: String) -> Dictionary:
	return indexes["graphMaps"].get(IdText(mapId), {}) as Dictionary



func NodeTypes() -> Array:
	return tables.get("nodeTypes", [])



func NodeType(typeId: String) -> Dictionary:
	return indexes["nodeTypes"].get(IdText(typeId), {}) as Dictionary



func ItemsInCategory(category: String) -> Array:
	return DATA_LOGIC.ItemsInCategory(items, category)



func GetLootTable(poolKey: String) -> Array:
	var _loot := tables.get("loot", {}) as Dictionary
	return _loot.get(poolKey, [])




func Board() -> Array:
	if not (Saves.Data.get("board") is Array):
		Saves.Data["board"] = []
	return Saves.Data["board"]



func BagOf(slot: int) -> int:
	if slot < 0 or slot >= DataModelDefine.BAG_TOTAL:
		return -1
	return floori(float(slot) / float(DataModelDefine.BAG_SIZE))



func BagSlots(bag: int) -> Array:
	return DATA_LOGIC.SlotMapRange(Board(), bag * DataModelDefine.BAG_SIZE, DataModelDefine.BAG_SIZE)



func BagStacks(bag: int) -> Array:
	var _result: Array = []
	for _stack in Board():
		if BagOf(int(_stack.get("slot", -1))) == bag:
			_result.append(_stack)
	return _result



func FreeSlotInBag(bag: int) -> int:
	return DATA_LOGIC.FindFreeSlotInRange(
		Board(), bag * DataModelDefine.BAG_SIZE, DataModelDefine.BAG_SIZE
	)



func StackAt(slot: int) -> Dictionary:
	return DATA_LOGIC.StackAt(Board(), slot)



func FreeBagSlotCount() -> int:
	var _used := {}
	for _stack in Board():
		_used[int(_stack.get("slot", -1))] = true
	var _count := 0
	for _slot in range(DataModelDefine.BAG_TOTAL):
		if not _used.has(_slot):
			_count += 1
	return _count



func CanAcceptItem(defId: String, qty: int = 1) -> bool:
	if qty <= 0 or Item(defId).is_empty():
		return false
	var _key := ItemStackKey(defId)
	var _remaining := qty
	for _stack in Board():
		if str(_stack.get("defId", "")) != _key:
			continue
		_remaining -= maxi(0, DataModelDefine.MAX_STACK - int(_stack.get("qty", 0)))
		if _remaining <= 0:
			return true
	var _needed := int(ceil(float(_remaining) / float(DataModelDefine.MAX_STACK)))
	return FreeBagSlotCount() >= _needed



func StackByUid(uid: String) -> Dictionary:
	return DATA_LOGIC.StackByUid(Board(), Saves.Data.get("inventory", []), uid)



func AllStacks() -> Array:
	return DATA_LOGIC.AllStacks(Board(), Saves.Data.get("inventory", []))



func BoardCount() -> int:
	return Board().size()



func TotalItemCount() -> int:
	return DATA_LOGIC.TotalQty(Board()) + DATA_LOGIC.TotalQty(Saves.Data.get("inventory", []))




func Cube() -> Array:
	if not (Saves.Data.get("cube") is Array):
		Saves.Data["cube"] = []
	return Saves.Data["cube"]



func CubeSlots() -> Array:
	return DATA_LOGIC.SlotMap(Cube(), DataModelDefine.CUBE_SIZE)



func CubeStackAt(slot: int) -> Dictionary:
	return DATA_LOGIC.StackAt(Cube(), slot)



func FindFreeCubeSlot() -> int:
	return DATA_LOGIC.FindFreeSlot(Cube(), DataModelDefine.CUBE_SIZE)



func MoveBoardToCube(fromSlot: int, toCubeSlot: int) -> Dictionary:
	if fromSlot < 0 or fromSlot >= DataModelDefine.BAG_TOTAL or toCubeSlot < 0 or toCubeSlot >= DataModelDefine.CUBE_SIZE:
		return {"ok": false, "error": "badSlot"}
	var _source := StackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	if not CubeStackAt(toCubeSlot).is_empty():
		return {"ok": false, "error": "cubeSlotFull"}
	Board().erase(_source)
	_source["slot"] = toCubeSlot
	Cube().append(_source)
	AfterChange("cubeIn", {"from": fromSlot, "to": toCubeSlot})
	return {"ok": true, "stack": _source}



func MoveCubeToBoard(cubeSlot: int, toBoardSlot: int) -> Dictionary:
	if cubeSlot < 0 or cubeSlot >= DataModelDefine.CUBE_SIZE or toBoardSlot < 0 or toBoardSlot >= DataModelDefine.BAG_TOTAL:
		return {"ok": false, "error": "badSlot"}
	var _source := CubeStackAt(cubeSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	if not StackAt(toBoardSlot).is_empty():
		return {"ok": false, "error": "slotFull"}
	Cube().erase(_source)
	_source["slot"] = toBoardSlot
	Board().append(_source)
	AfterChange("cubeOut", {"from": cubeSlot, "to": toBoardSlot})
	return {"ok": true, "stack": _source}



func EmptyCubeToBag() -> Dictionary:
	var _pending: Array = Cube()
	if _pending.is_empty():
		return {"ok": true, "moved": 0}
	var _freeCount := 0
	for _i in range(DataModelDefine.BAG_TOTAL):
		if StackAt(_i).is_empty():
			_freeCount += 1
	if _freeCount < _pending.size():
		return {"ok": false, "error": "bagFull"}
	var _stacks: Array = _pending.duplicate()
	for _stack in _stacks:
		var _freeSlot := FindFreeSlot()
		if _freeSlot < 0:
			return {"ok": false, "error": "bagFull"}
		Cube().erase(_stack)
		_stack["slot"] = _freeSlot
		Board().append(_stack)
	AfterChange("cubeClear", {"moved": _stacks.size()})
	return {"ok": true, "moved": _stacks.size()}



func MoveCubeSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": true}
	if fromSlot < 0 or fromSlot >= DataModelDefine.CUBE_SIZE or toSlot < 0 or toSlot >= DataModelDefine.CUBE_SIZE:
		return {"ok": false, "error": "badSlot"}
	var _source := CubeStackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	var _target := CubeStackAt(toSlot)
	if _target.is_empty():
		_source["slot"] = toSlot
	else:
		_source["slot"] = toSlot
		_target["slot"] = fromSlot
	AfterChange("cubeMove", {"from": fromSlot, "to": toSlot})
	return {"ok": true}



func RearrangeBoardSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": true}
	if fromSlot < 0 or fromSlot >= DataModelDefine.BAG_TOTAL or toSlot < 0 or toSlot >= DataModelDefine.BAG_TOTAL:
		return {"ok": false, "error": "badSlot"}
	var _source := StackAt(fromSlot)
	if _source.is_empty():
		return {"ok": false, "error": "emptySource"}
	var _target := StackAt(toSlot)
	var _plan: Dictionary = DATA_LOGIC.PlanRearrange(_source, _target, Item(str(_source.get("defId", ""))), DataModelDefine.MAX_STACK)
	match str(_plan.get("action", "")):
		"move":
			_source["slot"] = toSlot
			AfterChange("move", _source)
			return {"ok": true, "action": "move"}
		"stack":
			var _addCount := int(_plan.get("add", 0))
			_target["qty"] = int(_target.get("qty", 0)) + _addCount
			DecreaseStack(_source, _addCount)
			AfterChange("stack", _target)
			return {"ok": true, "action": "stack"}
	
	var _fromValue := int(_source.get("slot", fromSlot))
	_source["slot"] = int(_target.get("slot", toSlot))
	_target["slot"] = _fromValue
	AfterChange("swap", {"from": fromSlot, "to": toSlot})
	return {"ok": true, "action": "swap"}



func SortBag(bag: int) -> Dictionary:
	if bag < 0 or bag >= DataModelDefine.BAG_COUNT:
		return {"ok": false, "error": "badBag", "message": "背包号不对"}
	var _stacks := BagStacks(bag)
	if _stacks.is_empty():
		return {"ok": true, "count": 0}
	var _categoryRank := {}
	for _i in range(DataModelDefine.CATEGORIES.size()):
		_categoryRank[str(DataModelDefine.CATEGORIES[_i])] = _i
	_stacks.sort_custom(func(a: Variant, b: Variant) -> bool:
		var _defA := Item(str((a as Dictionary).get("defId", "")))
		var _defB := Item(str((b as Dictionary).get("defId", "")))
		var _catA := int(_categoryRank.get(str(_defA.get("category", "")), 99))
		var _catB := int(_categoryRank.get(str(_defB.get("category", "")), 99))
		if _catA != _catB:
			return _catA < _catB
		var _tierA := int(_defA.get("tier", 0))
		var _tierB := int(_defB.get("tier", 0))
		if _tierA != _tierB:
			return _tierA > _tierB
		var _nameA := str(_defA.get("name", ""))
		var _nameB := str(_defB.get("name", ""))
		if _nameA != _nameB:
			return _nameA < _nameB
		return str((a as Dictionary).get("uid", "")) < str((b as Dictionary).get("uid", "")))
	var _base := bag * DataModelDefine.BAG_SIZE
	for _i in range(_stacks.size()):
		_stacks[_i]["slot"] = _base + _i
	AfterChange("sortBag", {"bag": bag, "count": _stacks.size()})
	return {"ok": true, "count": _stacks.size()}



func CubeTotalQty() -> int:
	return DATA_LOGIC.TotalQty(Cube(), true)



func CubeHint() -> String:
	var _total := CubeTotalQty()
	if _total == 0:
		return "把背包里 3 件材料拖进方块"
	if _total != 3:
		return "方块里需要正好 3 件材料，现在是 %d 件" % _total
	var _recipeMatch := DATA_LOGIC.MatchCubeRecipe(Cube(), items)
	if not bool(_recipeMatch.get("ok", false)):
		return "这 3 件没有可用配方"
	var _output: Dictionary = _recipeMatch.get("output", {})
	var _label := "3 件同名同阶" if str(_recipeMatch.get("recipe", "")) == "same" else "3 件同类同阶"
	return "可转换：%s -> %s" % [_label, str(_output.get("name", _recipeMatch.get("outputId", "")))]



func CubeTransmute() -> Dictionary:
	var _recipeMatch := DATA_LOGIC.MatchCubeRecipe(Cube(), items)
	if not bool(_recipeMatch.get("ok", false)):
		return _recipeMatch
	
	Cube().clear()
	var _outputId := str(_recipeMatch.get("outputId", ""))
	var _outputSlot := 0
	var _outputStack := MakeStack(_outputId, 1, _outputSlot)
	Cube().append(_outputStack)
	var _stats: Dictionary = Saves.Data.get("statistics", {})
	_stats["merges"] = int(_stats.get("merges", 0)) + 1
	Saves.Data["statistics"] = _stats
	AfterChange("cubeTransmute", {"output": _outputId, "slot": _outputSlot})
	return {
		"ok": true,
		"action": "transmute",
		"outputId": _outputId,
		"output": _recipeMatch.get("output", {}),
		"outputSlot": _outputSlot,
		"recipe": _recipeMatch.get("recipe", ""),
	}



func AddItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:
	return authority.call("GrantItem", self, defId, qty, targetSlot)



func AddInstanceItem(instance: Dictionary, targetSlot: int = -1) -> Dictionary:
	return authority.call("GrantInstance", self, instance, targetSlot)



func MarkNewItems(uids: Array) -> void:
	for _raw in uids:
		var _uid := str(_raw)
		if _uid.is_empty() or newItemUids.has(_uid):
			continue
		newItemUids.append(_uid)



func IsNewItem(uid: String) -> bool:
	return not uid.is_empty() and newItemUids.has(uid)



func ClearNewItem(uid: String) -> void:
	if uid.is_empty():
		return
	newItemUids.erase(uid)



func NewItemUids() -> Array:
	return newItemUids.duplicate()



func ApplyGrantItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:
	if qty <= 0:
		return {"ok": false, "error": "qty"}
	var _def := Item(defId)
	if _def.is_empty():
		return {"ok": false, "error": "unknownItem:" + defId}
	
	defId = ItemStackKey(defId)
	var _stacks: Array = Board()
	
	var _touched: Array = []
	if targetSlot >= 0 and targetSlot < DataModelDefine.BAG_TOTAL:
		var _existing := StackAt(targetSlot)
		if _existing.is_empty():
			var _newStack := MakeStack(defId, qty, targetSlot)
			_stacks.append(_newStack)
			AfterChange("add", _newStack)
			return {"ok": true, "stack": _newStack, "stacks": [_newStack], "overflow": false}
		if str(_existing.get("defId", "")) == defId and not _existing.has("equip"):
			var _addCount := mini(qty, DataModelDefine.MAX_STACK - int(_existing.get("qty", 1)))
			if _addCount > 0:
				_existing["qty"] = int(_existing.get("qty", 1)) + _addCount
				qty -= _addCount
				_touched.append(_existing)
				if qty <= 0:
					AfterChange("stack", _existing)
					return {"ok": true, "stack": _existing, "stacks": _touched, "overflow": false}
	for _stack in _stacks:
		if _stack.has("equip"):
			continue
		if str(_stack.get("defId", "")) == defId and int(_stack.get("qty", 0)) < DataModelDefine.MAX_STACK:
			var _canAdd := mini(qty, DataModelDefine.MAX_STACK - int(_stack.get("qty", 0)))
			_stack["qty"] = int(_stack.get("qty", 0)) + _canAdd
			qty -= _canAdd
			_touched.append(_stack)
			if qty <= 0:
				AfterChange("stack", _stack)
				return {"ok": true, "stack": _stack, "stacks": _touched, "overflow": false}
	while qty > 0:
		var _free := FindFreeSlot()
		if _free < 0:
			var _overflow: Array = Saves.Data.get("inventory", [])
			_overflow.append(MakeStack(defId, qty, -1))
			Saves.Data["inventory"] = _overflow
			AfterChange("overflow", {"defId": defId, "qty": qty})
			return {"ok": true, "stacks": _touched, "overflow": true}
		var _chunk := mini(qty, DataModelDefine.MAX_STACK)
		var _newStack := MakeStack(defId, _chunk, _free)
		_stacks.append(_newStack)
		_touched.append(_newStack)
		qty -= _chunk
	AfterChange("add", {})
	return {"ok": true, "stacks": _touched, "overflow": false}



func ApplyGrantInstance(instance: Dictionary, targetSlot: int = -1) -> Dictionary:
	if not (instance is Dictionary) or (instance as Dictionary).is_empty():
		return {"ok": false, "error": "badInstance"}
	var _defId := str((instance as Dictionary).get("defId", ""))
	var _generated := bool((instance as Dictionary).get("generated", false))
	
	if _defId.is_empty() and not _generated:
		return {"ok": false, "error": "badInstance"}
	if not _defId.is_empty() and Item(_defId).is_empty():
		return {"ok": false, "error": "unknownItem:" + _defId}
	if str((instance as Dictionary).get("name", "")).strip_edges().is_empty():
		return {"ok": false, "error": "badInstance"}
	var _slot := targetSlot
	if _slot < 0 or _slot >= DataModelDefine.BAG_TOTAL or not StackAt(_slot).is_empty():
		_slot = FindFreeSlot()
	if _slot < 0:
		return {"ok": false, "error": "bagFull"}
	var _stack := MakeStack(_defId, 1, _slot)
	_stack["equip"] = (instance as Dictionary).duplicate(true)
	Board().append(_stack)
	AfterChange("addInstance", _stack)
	return {"ok": true, "stack": _stack, "overflow": false}



func RemoveUid(uid: String, qty: int = 1) -> bool:
	return bool(authority.call("RemoveItem", self, uid, qty))



func ApplyRemoveItem(uid: String, qty: int = 1) -> bool:
	var _stack := StackByUid(uid)
	if _stack.is_empty():
		return false
	if Board().has(_stack):
		return DecreaseStack(_stack, qty)
	var _overflow: Array = Saves.Data.get("inventory", [])
	var _current := int(_stack.get("qty", 0))
	if _current < qty:
		return false
	if _current == qty:
		_overflow.erase(_stack)
	else:
		_stack["qty"] = _current - qty
	Saves.Data["inventory"] = _overflow
	AfterChange("remove", _stack)
	return true



func RemoveSlot(slot: int, qty: int = 1) -> bool:
	var _stack := StackAt(slot)
	if _stack.is_empty():
		return false
	return DecreaseStack(_stack, qty)



func CountItem(defId: String) -> int:
	var _key := ItemStackKey(defId)
	if _key.is_empty():
		return 0
	var _total := 0
	for _stack in AllStacks():
		if IdText(str((_stack as Dictionary).get("defId", ""))) == _key:
			_total += int((_stack as Dictionary).get("qty", 0))
			continue
		
		if StackSpecialTag(_stack) == _key:
			_total += int((_stack as Dictionary).get("qty", 0))
	return _total



func StackSpecialTag(stack: Dictionary) -> String:
	var _payload: Variant = stack.get("equip", null)
	if _payload is Dictionary and not (_payload as Dictionary).is_empty():
		return IdText(str((_payload as Dictionary).get("specialTag", "")))
	return ""



func TakeItem(defId: String, qty: int) -> bool:
	if qty <= 0:
		return true
	if CountItem(defId) < qty:
		return false
	var _key := ItemStackKey(defId)
	for _stack in AllStacks():
		if qty <= 0:
			break
		if IdText(str((_stack as Dictionary).get("defId", ""))) != _key 				and StackSpecialTag(_stack) != _key:
			continue
		var _take := mini(qty, int((_stack as Dictionary).get("qty", 0)))
		if int((_stack as Dictionary).get("slot", -1)) >= 0:
			RemoveSlot(int((_stack as Dictionary).get("slot", -1)), _take)
		else:
			RemoveUid(str((_stack as Dictionary).get("uid", "")), _take)
		qty -= _take
	return qty <= 0




func ItemStackKey(defId: String) -> String:
	var _def := Item(defId)
	if _def.is_empty():
		return IdText(defId)
	var _tag := IdText(str(_def.get("tag", "")))
	if _tag.is_empty():
		_tag = IdText(str(_def.get("name", "")))
	return _tag if not _tag.is_empty() else IdText(str(_def.get("id", defId)))



func DecreaseStack(stack: Dictionary, qty: int) -> bool:
	if qty <= 0:
		return false
	var _current := int(stack.get("qty", 0))
	if _current < qty:
		return false
	if _current == qty:
		Board().erase(stack)
	else:
		stack["qty"] = _current - qty
	AfterChange("remove", stack)
	return true



func SplitStack(uid: String, qty: int, bag: int = -1) -> Dictionary:
	var _stack := StackByUid(uid)
	if _stack.is_empty():
		return {"ok": false, "error": "missingStack", "message": "物件不存在"}
	var _total := int(_stack.get("qty", 0))
	if qty <= 0 or _total <= 1 or qty >= _total:
		return {"ok": false, "error": "badQty", "message": "分离数量必须在 1 到 %d 之间" % maxi(0, _total - 1)}
	var _targetSlot := -1
	if bag >= 0 and bag < DataModelDefine.BAG_COUNT:
		_targetSlot = FreeSlotInBag(bag)
	else:
		_targetSlot = FindFreeSlot()
	if _targetSlot < 0:
		return {"ok": false, "error": "bagFull", "message": "背包已满，无法分离"}
	var _defId := str(_stack.get("defId", ""))
	_stack["qty"] = _total - qty
	var _newStack := MakeStack(_defId, qty, _targetSlot)
	Board().append(_newStack)
	AfterChange("split", {"uid": uid, "qty": qty, "slot": _targetSlot})
	return {"ok": true, "uid": _newStack.get("uid", ""), "slot": _targetSlot, "stack": _newStack}



func CombineSlots(fromSlot: int, toSlot: int) -> Dictionary:
	if fromSlot == toSlot:
		return {"ok": false, "error": "sameSlot"}
	var _source := StackAt(fromSlot)
	var _target := StackAt(toSlot)
	var _sourceDef := Item(str(_source.get("defId", "")))
	var _targetDef := Item(str(_target.get("defId", "")))
	var _plan: Dictionary = DATA_LOGIC.PlanCombine(_source, _target, _sourceDef, _targetDef, DataModelDefine.MAX_STACK)
	var _action := str(_plan.get("action", "none"))
	if _action == "none":
		return {"ok": false, "error": str(_plan.get("error", ""))}
	if _action == "move":
		_source["slot"] = toSlot
		AfterChange("move", _source)
		return {"ok": true, "action": "move", "stack": _source}
	if _action == "stack":
		var _addCount := int(_plan.get("add", 0))
		_target["qty"] = int(_target.get("qty", 0)) + _addCount
		DecreaseStack(_source, _addCount)
		AfterChange("stack", _target)
		return {"ok": true, "action": "stack", "stack": _target}
	if _action == "merge":
		var _nextId := str(_sourceDef.get("next", ""))
		var _nextDef := Item(_nextId)
		if _nextDef.is_empty():
			return {"ok": false, "error": "missingNext"}
		DecreaseStack(_source, 1)
		DecreaseStack(_target, 1)
		var _resultSlot := toSlot if StackAt(toSlot).is_empty() else FindFreeSlot()
		if _resultSlot < 0:
			AddItem(_nextId, 1)
		else:
			Board().append(MakeStack(_nextId, 1, _resultSlot))
		var _stats: Dictionary = Saves.Data.get("statistics", {})
		_stats["merges"] = int(_stats.get("merges", 0)) + 1
		Saves.Data["statistics"] = _stats
		AfterChange("merge", {"from": fromSlot, "to": toSlot, "output": _nextId})
		return {"ok": true, "action": "merge", "outputId": _nextId, "output": _nextDef}
	
	var _sourceSlot := int(_source.get("slot", fromSlot))
	_source["slot"] = int(_target.get("slot", toSlot))
	_target["slot"] = _sourceSlot
	AfterChange("swap", {"from": fromSlot, "to": toSlot})
	return {"ok": true, "action": "swap"}



func CanMergeSlots(fromSlot: int, toSlot: int) -> bool:
	var _source := StackAt(fromSlot)
	var _target := StackAt(toSlot)
	if _source.is_empty() or _target.is_empty():
		return false
	return DATA_LOGIC.CanMerge(Item(str(_source.get("defId", ""))), Item(str(_target.get("defId", ""))))



func MergeHint(slot: int) -> String:
	var _stack := StackAt(slot)
	if _stack.is_empty():
		return ""
	var _def := Item(str(_stack.get("defId", "")))
	var _nextId := str(_def.get("next", ""))
	if _nextId.is_empty():
		return ""
	var _nextDef := Item(_nextId)
	return "2 × %s => %s" % [_def.get("name", ""), _nextDef.get("name", "")]



func GrantLoot(poolKey: String, count: int = 1, rng: RandomNumberGenerator = null) -> Array:
	return GrantLootEntries(GetLootTable(poolKey), count, rng)



func SetLootBonus(bonus: Dictionary) -> void:
	var _normalized: Dictionary = {}
	for _rawKey in bonus.keys():
		var _key := ItemStackKey(str(_rawKey))
		var _multiplier := maxf(float(bonus[_rawKey]), 1.0)
		if _key.is_empty() or is_equal_approx(_multiplier, 1.0):
			continue
		_normalized[_key] = maxf(_multiplier, float(_normalized.get(_key, 1.0)))
	taskLoot.SetTaskMultipliers(_normalized)



func ClearLootBonus() -> void:
	taskLoot.Clear()



func LootBonusFor(defId: String) -> float:
	return taskLoot.MultiplierFor(ItemStackKey(defId))



func LootBonusMap() -> Dictionary:
	return taskLoot.Multipliers()



func TaskLootChance(itemId: String, baseChance: float) -> float:
	return taskLoot.BoostChance(ItemStackKey(itemId), baseChance)



func GrantLootEntries(entries: Array, count: int = 1, rng: RandomNumberGenerator = null) -> Array:
	var _granted: Array = []
	if entries.is_empty():
		return _granted
	var _localRng := rng
	if _localRng == null:
		_localRng = RandomNumberGenerator.new()
		_localRng.randomize()
	for _i in range(count):
		var _picked := DATA_LOGIC.PickWeighted(entries, _localRng)
		if _picked.is_empty():
			continue
		var _defId := str(_picked.get("id", ""))
		var _qty := int(_picked.get("qty", 1))
		if _defId.is_empty():
			continue
		AddItem(_defId, _qty)
		_granted.append({"id": _defId, "qty": _qty})
	for _bonus in taskLoot.BonusEntries(entries, _granted, _localRng):
		var _bonusId := str((_bonus as Dictionary).get("id", ""))
		var _bonusQty := int((_bonus as Dictionary).get("qty", 1))
		if _bonusId.is_empty() or _bonusQty <= 0:
			continue
		AddItem(_bonusId, _bonusQty)
		_granted.append({"id": _bonusId, "qty": _bonusQty})
	return _granted



func GrantItems(entries: Array) -> Array:
	var _granted: Array = []
	for _entry in entries:
		if _entry is String:
			AddItem(str(_entry), 1)
			_granted.append({"id": str(_entry), "qty": 1})
		elif _entry is Dictionary:
			var _defId := str(_entry.get("id", ""))
			var _qty := int(_entry.get("qty", 1))
			if not _defId.is_empty():
				AddItem(_defId, _qty)
				_granted.append({"id": _defId, "qty": _qty})
	return _granted



func MakeStack(defId: String, qty: int, slot: int) -> Dictionary:
	uidCounter += 1
	return {
		"uid": "%d_%d" % [Time.get_ticks_usec(), uidCounter],
		"defId": defId,
		"qty": qty,
		"slot": slot,
	}



func FindFreeSlot() -> int:
	return DATA_LOGIC.FindFreeSlot(Board(), DataModelDefine.BAG_TOTAL)



func NormalizeBoard() -> void:
	var _clean: Array = []
	var _seenSlots: Dictionary = {}
	for _stack in Board():
		if not (_stack is Dictionary):
			continue
		var _defId := str(_stack.get("defId", ""))
		if Item(_defId).is_empty():
			continue
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= DataModelDefine.BAG_TOTAL or _seenSlots.has(_slot):
			continue
		_seenSlots[_slot] = true
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, DataModelDefine.MAX_STACK)
		if str(_stack.get("uid", "")).is_empty():
			uidCounter += 1
			_stack["uid"] = "%d_%d" % [Time.get_ticks_usec(), uidCounter]
		_clean.append(_stack)
	Saves.Data["board"] = _clean
	Saves.MarkDirty()



func NormalizeCube() -> void:
	var _clean: Array = []
	var _seenSlots: Dictionary = {}
	for _stack in Cube():
		if not (_stack is Dictionary):
			continue
		var _defId := str(_stack.get("defId", ""))
		if Item(_defId).is_empty():
			continue
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= DataModelDefine.CUBE_SIZE or _seenSlots.has(_slot):
			continue
		_seenSlots[_slot] = true
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, DataModelDefine.MAX_STACK)
		if str(_stack.get("uid", "")).is_empty():
			uidCounter += 1
			_stack["uid"] = "%d_%d" % [Time.get_ticks_usec(), uidCounter]
		_clean.append(_stack)
	Saves.Data["cube"] = _clean
	Saves.MarkDirty()



func AfterChange(_action: String, _payload: Variant) -> void:
	Saves.MarkDirty()




func GetCurrency(key: String) -> int:
	var _currencies: Dictionary = Saves.Data.get("profile", {}).get("currencies", {})
	return int(_currencies.get(key, 0))



func AddCurrency(key: String, amount: int) -> void:
	authority.call("GrantCurrency", self, key, amount)



func ApplyCurrencyDelta(key: String, amount: int) -> void:
	if amount == 0:
		return
	var _profile: Dictionary = Saves.Data.get("profile", {})
	var _currencies: Dictionary = _profile.get("currencies", {})
	_currencies[key] = maxi(0, int(_currencies.get(key, 0)) + amount)
	_profile["currencies"] = _currencies
	Saves.Data["profile"] = _profile
	Saves.MarkDirty()
	ModuleRef.Events().Dispatch(Topics.CURRENCY_CHANGED, {"key": key, "value": _currencies[key]})



func SpendCurrency(key: String, amount: int) -> bool:
	return bool(authority.call("SpendCurrency", self, key, amount))



func AddStat(key: String, amount: int = 1) -> void:
	var _stats: Dictionary = Saves.Data.get("statistics", {})
	_stats[key] = int(_stats.get(key, 0)) + amount
	Saves.Data["statistics"] = _stats
	Saves.MarkDirty()



func Statistics() -> Dictionary:
	return Saves.Data.get("statistics", {}) as Dictionary



func Profile() -> Dictionary:
	return Saves.Data.get("profile", {}) as Dictionary
