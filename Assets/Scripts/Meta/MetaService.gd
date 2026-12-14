class_name MetaService
extends RefCounted





@warning_ignore("shadowed_global_identifier")

const META_LOGIC := preload("res://Assets/Scripts/Meta/MetaLogic.gd")

const HEART_DEFINE := preload("res://Assets/Scripts/Data/HeartMethodDefine.gd")

const LANDING_ENCHANT := preload("res://Assets/Scripts/Craft/LandingEnchant.gd")


const MAX_TEAM := 6

const MAX_SPLIT_TEAM := 6

const MAX_TALENTS := 3

const MAX_HEART_METHODS := 10


var Data = null

var Saves: SaveStore

var ModuleRef: Node

var rng := RandomNumberGenerator.new()

var instanceCounter := 0

var buffFlushLeft := 0.0

const BUFF_FLUSH_SECONDS := 5.0



func Setup(module: Node) -> bool:
	ModuleRef = module
	Data = DataMgr.Instance
	Saves = module.call("Saves") as SaveStore
	if Data == null or Saves == null:
		return false
	rng.randomize()
	EnsureStructure()
	ApplyOfflineReviveDecay()
	return true



func Meta() -> Dictionary:
	if not (Saves.Data.get("meta") is Dictionary):
		Saves.Data["meta"] = {}
	return Saves.Data["meta"] as Dictionary



func EnsureStructure() -> void:
	var _root := Meta()
	if not (_root.get("team") is Array):
		_root["team"] = []
	if not (_root.get("splitTeam") is Array):
		_root["splitTeam"] = []
	if not (_root.get("heroes") is Dictionary):
		_root["heroes"] = {}
	if not (_root.get("equipment") is Dictionary):
		_root["equipment"] = {}
	if not (_root.get("heartMethods") is Dictionary):
		_root["heartMethods"] = {}
	if not (_root.get("artifacts") is Array):
		_root["artifacts"] = []
	if not (_root.get("talents") is Array):
		_root["talents"] = []
	if not (_root.get("unlockedSkills") is Array):
		_root["unlockedSkills"] = []
	if not (_root.get("equipped") is Dictionary):
		_root["equipped"] = {}
	if not (_root.get("activeArtifact") is String):
		_root["activeArtifact"] = ""
	if not (_root.get("activeTalents") is Array):
		_root["activeTalents"] = []
	if not (_root.get("heroTalents") is Dictionary):
		_root["heroTalents"] = {}
	if not (_root.get("heartProgress") is Dictionary):
		_root["heartProgress"] = {}
	if not (_root.get("heroHeartMethods") is Dictionary):
		_root["heroHeartMethods"] = {}
	if not (_root.get("buffs") is Dictionary):
		_root["buffs"] = {}
	var _teams: Dictionary = META_LOGIC.CleanTeams(
		_root["heroes"] as Dictionary, _root["team"] as Array, _root["splitTeam"] as Array,
		MAX_TEAM, MAX_SPLIT_TEAM)
	_root["team"] = _teams["team"]
	_root["splitTeam"] = _teams["splitTeam"]
	_root["activeTalents"] = META_LOGIC.FilterTalents(_root["talents"] as Array, _root["activeTalents"] as Array, MAX_TALENTS)
	MigrateHeartProgress()


# 旧存档的全局心法进度（heartProgress[心法名]）迁到队伍第一人名下，并记入该角色已掌握列表 .
func MigrateHeartProgress() -> void:
	var _all: Dictionary = Meta().get("heartProgress", {}) as Dictionary
	var _oldNames: Array = []
	for _key in _all.keys():
		var _value: Variant = _all[_key]
		if _value is Dictionary and ((_value as Dictionary).has("rate") or (_value as Dictionary).has("nodes")):
			_oldNames.append(str(_key))
	if _oldNames.is_empty():
		return
	var _heroId := CaptainId()
	if _heroId.is_empty():
		return
	var _heroMap: Dictionary = {}
	if _all.get(_heroId) is Dictionary:
		_heroMap = _all[_heroId]
	for _heartName in _oldNames:
		var _legacy: Variant = _all[_heartName]
		_all.erase(_heartName)
		if not _heroMap.has(_heartName):
			_heroMap[_heartName] = _legacy
	_all[_heroId] = _heroMap
	Meta()["heartProgress"] = _all
	var _learnedAll: Dictionary = Meta().get("heroHeartMethods", {}) as Dictionary
	var _list: Array = []
	if _learnedAll.get(_heroId) is Array:
		_list = _learnedAll[_heroId]
	for _heartName in _oldNames:
		if not _list.has(_heartName) and _list.size() < MAX_HEART_METHODS:
			_list.append(_heartName)
	_learnedAll[_heroId] = _list
	Meta()["heroHeartMethods"] = _learnedAll



func OnPlayerLoaded() -> void:
	EnsureStructure()
	ApplyOfflineReviveDecay()
	SeedSwordStarterLoadout()
	Saves.MarkDirty()



func Team() -> Array:
	return Meta().get("team", []) as Array



func SplitTeam() -> Array:
	return Meta().get("splitTeam", []) as Array



func OwnsHero(heroId: String) -> bool:
	return (Meta().get("heroes", {}) as Dictionary).has(heroId)



func OwnedHeroIds() -> Array:
	return (Meta().get("heroes", {}) as Dictionary).keys()



func SetTeam(heroIds: Array) -> void:
	SetTeams(heroIds, SplitTeam())



func SetTeams(teamIds: Array, splitIds: Array) -> void:
	var _teams: Dictionary = META_LOGIC.CleanTeams(
		Meta().get("heroes", {}) as Dictionary, teamIds, splitIds,
		MAX_TEAM, MAX_SPLIT_TEAM)
	Meta()["team"] = _teams["team"]
	Meta()["splitTeam"] = _teams["splitTeam"]
	After("teams", {"team": Meta()["team"], "splitTeam": Meta()["splitTeam"]})



var HeroLevelCap := 0



func SetHeroLevelCap(cap: int) -> void:
	HeroLevelCap = clampi(cap, 0, 65535)



func HeroLevel(heroId: String) -> int:
	var _entry: Dictionary = (Meta().get("heroes", {}) as Dictionary).get(heroId, {})
	return int(_entry.get("level", 1))



func HeroExp(heroId: String) -> int:
	var _entry: Dictionary = (Meta().get("heroes", {}) as Dictionary).get(heroId, {})
	return int(_entry.get("exp", 0))



func AddHeroExp(heroId: String, amount: int) -> void:
	if not OwnsHero(heroId) or amount <= 0:
		return
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _grown: Dictionary = META_LOGIC.ApplyExp(int(_entry.get("level", 1)), int(_entry.get("exp", 0)),
		amount, HeroLevelCap)
	_entry["exp"] = _grown["exp"]
	_entry["level"] = _grown["level"]
	After("heroExp", {"heroId": heroId, "level": _entry["level"]})



func UseFinalItem(uid: String) -> Dictionary:
	var _stack: Dictionary = Data.StackByUid(uid)
	if _stack.is_empty():
		return {"ok": false, "error": "missingStack", "message": "物件不存在"}
	var _def: Dictionary = Data.Item(str(_stack.get("defId", "")))
	if not bool(_def.get("final", false)):
		return {"ok": false, "error": "notFinal", "message": "这个物件还不是完整形态"}
	var _granted := ApplyFinalGrant(_def)
	if not bool(_granted.get("ok", false)):
		return _granted
	if not Data.RemoveUid(uid, 1):
		return {"ok": false, "error": "consumeFailed", "message": "扣除材料失败"}
	After("useFinal", _granted.get("result", {}))
	return _granted




func GrantFinalItem(defId: String, affixPoolOverride: Array = []) -> Dictionary:
	var _def: Dictionary = Data.Item(defId)
	if _def.is_empty():
		return {"ok": false, "error": "unknownItem", "message": "物品不存在：" + defId}
	if not bool(_def.get("final", false)):
		return {"ok": false, "error": "notFinal", "message": "这个物品还不是完整形态"}
	var _granted := ApplyFinalGrant(_def, affixPoolOverride)
	if bool(_granted.get("ok", false)):
		After("grantFinal", _granted.get("result", {}))
	return _granted




func BuildEquipmentItem(defId: String, affixPoolOverride: Array = []) -> Dictionary:
	var _def: Dictionary = Data.Item(defId)
	if _def.is_empty():
		return {"ok": false, "error": "unknownItem", "message": "物品不存在：" + defId}
	if str(_def.get("category", "")) != "equipment":
		return {"ok": false, "error": "notEquipment", "message": "这不是装备"}
	if not bool(_def.get("final", false)):
		return {"ok": false, "error": "notFinal", "message": "这个物品还不是完整形态"}
	var _grant: Dictionary = _def.get("grant", {})
	if str(_grant.get("type", "")) != "equipment":
		return {"ok": false, "error": "badGrant", "message": "装备定义缺少穿戴配置"}
	var _instance := CreateEquipment(_def, _grant, affixPoolOverride)
	return {"ok": true, "instance": _instance}



func ApplyFinalGrant(def: Dictionary, affixPoolOverride: Array = []) -> Dictionary:
	var _grant: Dictionary = def.get("grant", {})
	var _grantType := str(_grant.get("type", ""))
	var _root := Meta()
	var _result: Dictionary = {}
	match _grantType:
		"hero":
			var _heroId := str(_grant.get("heroId", ""))
			if OwnsHero(_heroId):
				return {"ok": false, "error": "alreadyOwned", "message": "已经拥有该角色"}
			_root["heroes"][_heroId] = {"level": 1, "exp": 0}
			if (_root["team"] as Array).size() < MAX_TEAM:
				(_root["team"] as Array).append(_heroId)
			_root["equipped"][_heroId] = META_LOGIC.NewEquippedEntry(MetaModelDefine.EQUIP_SLOTS)
			_result = {"type": "hero", "id": _heroId, "name": str(Data.Hero(_heroId).get("name", def.get("name", "")))}
		"equipment":
			var _instance := CreateEquipment(def, _grant, affixPoolOverride)
			_root["equipment"][_instance["uid"]] = _instance
			_result = {"type": "equipment", "id": _instance["uid"], "name": _instance["name"], "slot": _instance["slot"]}
		"skill":
			var _skillId := ConstDefine.IdText(_grant.get("skillId", ""))
			if (_root["unlockedSkills"] as Array).has(_skillId):
				return {"ok": false, "error": "alreadyOwned", "message": "已经掌握该技能"}
			_root["unlockedSkills"].append(_skillId)
			_result = {"type": "skill", "id": _skillId, "name": str(Data.Skill(_skillId).get("name", def.get("name", "")))}
		"artifact":
			var _artifactId := str(_grant.get("artifactId", ""))
			if (_root["artifacts"] as Array).has(_artifactId):
				return {"ok": false, "error": "alreadyOwned", "message": "已经拥有该法器"}
			_root["artifacts"].append(_artifactId)
			if str(_root.get("activeArtifact", "")).is_empty():
				_root["activeArtifact"] = _artifactId
			_result = {"type": "artifact", "id": _artifactId, "name": str(Data.Artifact(_artifactId).get("name", def.get("name", "")))}
		"talent":
			var _talentId := str(_grant.get("talentId", ""))
			if (_root["talents"] as Array).has(_talentId):
				return {"ok": false, "error": "alreadyOwned", "message": "已经拥有该天赋"}
			_root["talents"].append(_talentId)
			_result = {"type": "talent", "id": _talentId, "name": str(Data.Talent(_talentId).get("name", def.get("name", "")))}
		"heartMethod":
			var _heartId := str(_grant.get("heartId", ""))
			var _heartInstance := CreateHeartMethod(def, _heartId)
			_root["heartMethods"][_heartInstance["uid"]] = _heartInstance
			_result = {"type": "heartMethod", "id": _heartInstance["uid"], "name": _heartInstance["name"]}
		"buff", "reveal":
			var _buffId := str(_grant.get("buffId", ""))
			if _buffId.is_empty():
				_buffId = "reveal" if _grantType == "reveal" else str(def.get("tag", ""))
			if _buffId.is_empty():
				
				_buffId = str(def.get("name", ""))
			var _duration := float(_grant.get("durationSeconds", 60.0))
			var _added := AddBuff({
				"id": _buffId,
				"name": str(_grant.get("name", def.get("name", _buffId))),
				"desc": str(_grant.get("desc", def.get("desc", ""))).strip_edges(),
				"icon": str(_grant.get("icon", def.get("icon", ""))),
				"mods": (_grant.get("mods", {}) as Dictionary).duplicate(true),
			}, _duration)
			if not bool(_added.get("ok", false)):
				return _added
			_result = {"type": "buff", "id": _buffId,
				"name": str(_grant.get("name", def.get("name", _buffId))),
				"remain": float((_added.get("buff", {}) as Dictionary).get("remain", 0.0))}
		_:
			return {"ok": false, "error": "unknownGrant", "message": "未知的合成产物"}
	return {"ok": true, "result": _result}





func BuildGeneratedEquipment(spec: Dictionary) -> Dictionary:
	var _category := str(spec.get("category", "equipment")).strip_edges()
	if _category.is_empty():
		_category = "equipment"
	var _quality := clampi(int(spec.get("quality", 1)), 1, 7)
	var _baseName := str(spec.get("name", "装备")).strip_edges()
	if _baseName.is_empty():
		_baseName = "装备"
	var _slot := str(spec.get("slot", "")).strip_edges()
	var _equipType := ""
	if _category == "equipment":
		if _slot.is_empty():
			return {"ok": false, "error": "slotMissing", "message": "自动生成缺少装备槽位"}
		
		_equipType = MetaModelDefine.EquipTypeForSlot(_slot)
		if _equipType.is_empty():
			return {"ok": false, "error": "slotInvalid", "message": "装备槽位不存在：" + _slot}
	else:
		
		_slot = ""
	var _pool: Array = spec.get("affixPool", []) if spec.get("affixPool", []) is Array else []
	if _category != "equipment":
		_pool = []
	if _pool.is_empty() and _category == "equipment":
		var _rows: Variant = Data.Table("affixes")
		if _rows is Array:
			for _raw in _rows:
				if _raw is Dictionary:
					# 带部位的词条是附魔，不进随机词条池 .
					var _rawSlot := str((_raw as Dictionary).get("slot", "")).strip_edges()
					if not _rawSlot.is_empty():
						continue
					var _affixName := str((_raw as Dictionary).get("name", "")).strip_edges()
					if not _affixName.is_empty():
						_pool.append(_affixName)
	var _want := META_LOGIC.AffixCountForQuality(_quality)
	var _affixes: Array = []
	if _want > 0 and not _pool.is_empty():
		var _indices: Array = []
		for _i in range(_pool.size()):
			_indices.append(_i)
		for _i in range(_indices.size()):
			var _j := rng.randi_range(_i, _indices.size() - 1)
			var _swap: Variant = _indices[_i]
			_indices[_i] = _indices[_j]
			_indices[_j] = _swap
		for _i in range(mini(_want, _indices.size())):
			_affixes.append(str(_pool[int(_indices[_i])]))
	var _display := _baseName
	if _affixes.size() >= 2:
		_display = "%s·%s·%s" % [str(_affixes[0]), _baseName, str(_affixes[_affixes.size() - 1])]
	elif _affixes.size() == 1:
		_display = "%s·%s" % [str(_affixes[0]), _baseName]
	instanceCounter += 1
	var _instance := {
		"uid": "eq_%d_%d" % [Time.get_ticks_usec(), instanceCounter],
		"defId": "",
		"name": _display,
		"icon": str(spec.get("icon", "crossed-swords")),
		"quality": _quality,
		"category": _category,
		"specialTag": str(spec.get("tag", "")).strip_edges(),
		"slot": _slot,
		"slotName": str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot)) if not _slot.is_empty() else "",
		"skillIds": [],
		"affixes": _affixes,
		"enchantId": "",
		"stats": EquipBaseStats(_equipType, _quality) if _category == "equipment" else {},
		"generated": true,
	}
	return {"ok": true, "instance": _instance}



func EquipBaseStats(equipType: String, quality: int) -> Dictionary:
	var _rows: Variant = Data.Table("equipBases")
	if not (_rows is Array):
		return {}
	for _raw in (_rows as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("equipType", "")) == equipType 				and int((_raw as Dictionary).get("quality", 0)) == quality:
			var _stats: Variant = (_raw as Dictionary).get("stats", {})
			return (_stats as Dictionary).duplicate(true) if _stats is Dictionary else {}
	return {}



## 剑客初始全套装备：空部位补测试装备，每件补一个附魔（攻击/受击/属性分开）。
func SeedSwordStarterLoadout() -> void:
	var _flags: Dictionary = Saves.Data.get("flags", {}) as Dictionary
	if bool(_flags.get("swordStarterLoadoutV1", false)):
		return
	if not OwnsHero("剑客"):
		return
	var _plan := [
		{"slot": "weapon", "item": "青锋剑", "enchant": "主手武器·触发效果"},
		{"slot": "weaponOff", "item": "短斧", "enchant": "副手武器·属性附魔"},
		{"slot": "helmet", "item": "铁盔", "enchant": "头盔·受击效果"},
		{"slot": "shoulderL", "item": "护肩·左", "enchant": "左肩甲·属性附魔"},
		{"slot": "shoulderR", "item": "护肩·右", "enchant": "右肩甲·属性附魔"},
		{"slot": "armor", "item": "玄铁甲", "enchant": "胸甲·触发效果"},
		{"slot": "gloveL", "item": "皮手套·左", "enchant": "左手套·属性附魔"},
		{"slot": "gloveR", "item": "皮手套·右", "enchant": "右手套·属性附魔"},
		{"slot": "belt", "item": "麻绳腰带", "enchant": "腰带·属性附魔"},
		{"slot": "legs", "item": "布裤", "enchant": "裤子·属性附魔"},
		{"slot": "boots", "item": "疾风靴", "enchant": "靴子·触发效果"},
		{"slot": "necklace", "item": "青玉项链", "enchant": "项链·属性附魔"},
		{"slot": "ring", "item": "赤铜戒指", "enchant": "戒指·受击回复"},
		{"slot": "bracelet", "item": "灵纹手镯", "enchant": "手镯·属性附魔"},
	]
	for _raw in _plan:
		var _entry: Dictionary = _raw
		var _slot := str(_entry.get("slot", ""))
		var _uid := str(Equipped("剑客").get(_slot, ""))
		if _uid.is_empty():
			if not bool(Data.AddItem(str(_entry.get("item", "")), 1).get("ok", false)):
				continue
			var _stackUid := FirstStackUid(str(_entry.get("item", "")))
			if _stackUid.is_empty():
				continue
			var _worn: Dictionary = EquipFromStack("剑客", _stackUid)
			if not bool(_worn.get("ok", false)):
				continue
			_uid = str(_worn.get("uid", ""))
		var _instance := EquipmentInstance(_uid)
		if _instance.is_empty() or not str(_instance.get("enchantId", "")).is_empty():
			continue
		ApplyEnchant(_uid, str(_entry.get("enchant", "")))
	_flags["swordStarterLoadoutV1"] = true
	Saves.Data["flags"] = _flags
	Saves.MarkDirty()


func FirstStackUid(defId: String) -> String:
	for _raw in Data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func ApplyEnchant(equipmentUid: String, enchantId: String) -> Dictionary:
	var _instance := EquipmentInstance(equipmentUid)
	if _instance.is_empty():
		return {"ok": false, "error": "equipmentMissing", "message": "目标装备不存在"}
	var _enchantDef: Dictionary = Data.Affix(enchantId)
	if _enchantDef.is_empty():
		return {"ok": false, "error": "enchantMissing", "message": "附魔不存在"}
	if not EnchantSlotMatches(_instance, _enchantDef):
		return {"ok": false, "error": "slotMismatch", "message": "附魔部位与装备不匹配"}
	_instance["enchantId"] = enchantId
	Meta()["equipment"][equipmentUid] = _instance
	After("enchant", {"uid": equipmentUid, "enchantId": enchantId})
	return {"ok": true, "enchantId": enchantId, "name": str(_enchantDef.get("name", enchantId))}


# 应用一条词条：属性进 stats，附加技能进触发列表 .
func ApplyAffixDef(affixDef: Dictionary, stats: Dictionary, skillMods: Array, triggers: Array) -> void:
	if affixDef.is_empty():
		return
	for _modKey in (affixDef.get("mods", {}) as Dictionary).keys():
		if str(_modKey) == "skillDamage":
			skillMods.append({"type": "skillDamage", "tag": "", "value": float(affixDef["mods"][_modKey])})
		else:
			META_LOGIC.ApplyMods(stats, {_modKey: affixDef["mods"][_modKey]})
	var _triggerTiming := str(affixDef.get("trigger", "")).strip_edges()
	var _skillsVariant: Variant = affixDef.get("skills", [])
	var _triggerSkills: Array = []
	if _skillsVariant is Array:
		for _rawSkill in (_skillsVariant as Array):
			if not (_rawSkill is Dictionary):
				continue
			var _skillRow: Dictionary = _rawSkill
			var _skillId := ConstDefine.IdText(_skillRow.get("skillId", ""))
			if _skillId.is_empty():
				continue
			_triggerSkills.append({
				"skillId": _skillId,
				"chance": clampf(float(_skillRow.get("chance", 0.3)), 0.0, 1.0),
			})
	if not _triggerTiming.is_empty() and not _triggerSkills.is_empty():
		triggers.append({
			"when": _triggerTiming,
			"name": str(affixDef.get("name", "")),
			"skills": _triggerSkills,
		})



func EnchantSlotMatches(instance: Dictionary, enchantDef: Dictionary) -> bool:
	return str(enchantDef.get("slot", "")) == str(instance.get("slot", ""))



func ImportEquipmentInstance(instance: Dictionary) -> Dictionary:
	var _slot := str(instance.get("slot", "")).strip_edges()
	var _defId := str(instance.get("defId", "")).strip_edges()
	if _slot.is_empty() or _defId.is_empty():
		return {"ok": false, "error": "badInstance"}
	var _copy := instance.duplicate(true)
	_copy.erase("mods")
	instanceCounter += 1
	_copy["uid"] = "eq_%d_%d" % [Time.get_ticks_usec(), instanceCounter]
	Meta()["equipment"][_copy["uid"]] = _copy
	var _result := {"type": "equipment", "id": _copy["uid"],
		"name": str(_copy.get("name", "")), "slot": _slot}
	After("equipmentDrop", _result)
	return {"ok": true, "result": _result}



func CreateEquipment(def: Dictionary, grant: Dictionary, affixPoolOverride: Array = []) -> Dictionary:
	instanceCounter += 1
	return META_LOGIC.MakeEquipment(def, grant, "eq_%d_%d" % [Time.get_ticks_usec(), instanceCounter],
		rng, affixPoolOverride)



func CreateHeartMethod(def: Dictionary, heartId: String) -> Dictionary:
	instanceCounter += 1
	return META_LOGIC.MakeHeartMethod(
		def, Data.HeartMethod(heartId), heartId,
		"heart_%d_%d" % [Time.get_ticks_usec(), instanceCounter], rng
	)



func OwnedEquipment() -> Array:
	var _result: Array = []
	for _instance in (Meta().get("equipment", {}) as Dictionary).values():
		_result.append(_instance)
	_result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("slot", "")) < str(b.get("slot", ""))
	)
	return _result



func OwnedHeartMethods() -> Array:
	var _result: Array = []
	for _instance in (Meta().get("heartMethods", {}) as Dictionary).values():
		_result.append(_instance)
	return _result



func OwnedArtifactIds() -> Array:
	return Meta().get("artifacts", []) as Array



func OwnedTalentIds() -> Array:
	return Meta().get("talents", []) as Array



func ActiveArtifactId() -> String:
	return str(Meta().get("activeArtifact", ""))



func ActiveTalentIds() -> Array:
	return Meta().get("activeTalents", []) as Array




func HeroTalentPicks(heroId: String) -> Dictionary:
	var _all: Dictionary = Meta().get("heroTalents", {})
	var _picks: Variant = _all.get(heroId, {})
	return (_picks as Dictionary).duplicate(true) if _picks is Dictionary else {}


func SetHeroTalentPick(heroId: String, tierLevel: int, nodeId: String) -> void:
	var _nodeId := nodeId.strip_edges()
	if _nodeId.is_empty() or not OwnsHero(heroId):
		return
	var _all: Dictionary = Meta().get("heroTalents", {})
	var _picks: Dictionary = _all.get(heroId, {}) if _all.get(heroId, {}) is Dictionary else {}
	_picks[str(tierLevel)] = _nodeId
	_all[heroId] = _picks
	Meta()["heroTalents"] = _all
	Saves.MarkDirty()
	After("heroTalents", {"heroId": heroId, "picks": _picks.duplicate(true)})


func ClearHeroTalentPick(heroId: String, tierLevel: int) -> void:
	var _all: Dictionary = Meta().get("heroTalents", {})
	if not (_all.get(heroId, {}) is Dictionary):
		return
	var _picks: Dictionary = _all[heroId]
	if not _picks.has(str(tierLevel)):
		return
	_picks.erase(str(tierLevel))
	_all[heroId] = _picks
	Meta()["heroTalents"] = _all
	Saves.MarkDirty()
	After("heroTalents", {"heroId": heroId, "picks": _picks.duplicate(true)})




func AddBuff(buff: Dictionary, durationSeconds: float) -> Dictionary:
	var _buffId := str(buff.get("id", "")).strip_edges()
	if _buffId.is_empty():
		return {"ok": false, "error": "buffMissing", "message": "增益没有 id"}
	if not (Meta().get("buffs") is Dictionary):
		Meta()["buffs"] = {}
	var _entry: Dictionary = buff.duplicate(true)
	_entry["id"] = _buffId
	_entry["remain"] = maxf(0.1, durationSeconds)
	_entry["total"] = _entry["remain"]
	Meta()["buffs"][_buffId] = _entry
	Saves.MarkDirty()
	After("buff", {"buffId": _buffId, "remain": _entry["remain"]})
	return {"ok": true, "buff": _entry}



func TickBuffs(delta: float) -> void:
	var _buffs: Dictionary = Meta().get("buffs", {})
	if _buffs.is_empty() or delta <= 0.0:
		return
	var _expired: Array = []
	for _buffId in _buffs.keys():
		var _entry: Variant = _buffs[_buffId]
		if not (_entry is Dictionary):
			_expired.append(_buffId)
			continue
		var _remain := float((_entry as Dictionary).get("remain", 0.0)) - delta
		(_entry as Dictionary)["remain"] = _remain
		if _remain <= 0.0:
			_expired.append(_buffId)
	for _buffId in _expired:
		_buffs.erase(_buffId)
	if not _expired.is_empty():
		buffFlushLeft = 0.0
		Saves.MarkDirty()
		return
	buffFlushLeft -= delta
	if buffFlushLeft <= 0.0:
		buffFlushLeft = BUFF_FLUSH_SECONDS
		Saves.MarkDirty()




func ClearBuffs() -> void:
	var _buffs: Variant = Meta().get("buffs", null)
	if not (_buffs is Dictionary) or (_buffs as Dictionary).is_empty():
		return
	(_buffs as Dictionary).clear()
	buffFlushLeft = 0.0
	Saves.MarkDirty()
	After("buff", {"buffId": "", "remain": 0.0})



func BuffRemain(buffId: String) -> float:
	var _entry: Variant = (Meta().get("buffs", {}) as Dictionary).get(buffId.strip_edges(), {})
	if not (_entry is Dictionary):
		return 0.0
	return maxf(0.0, float((_entry as Dictionary).get("remain", 0.0)))



func ActiveBuffs() -> Array:
	var _result: Array = []
	for _raw in (Meta().get("buffs", {}) as Dictionary).values():
		if not (_raw is Dictionary):
			continue
		
		if float((_raw as Dictionary).get("remain", 0.0)) <= 0.0:
			continue
		_result.append((_raw as Dictionary).duplicate(true))
	return _result



func HasBuff(buffId: String) -> bool:
	return BuffRemain(buffId) > 0.0



func BuffMods() -> Dictionary:
	var _mods: Dictionary = {}
	for _raw in ActiveBuffs():
		var _buff: Dictionary = _raw
		var _buffModsValue: Variant = _buff.get("mods", {})
		if not (_buffModsValue is Dictionary):
			continue
		for _key in (_buffModsValue as Dictionary).keys():
			var _keyString := str(_key)
			_mods[_keyString] = float(_mods.get(_keyString, 0.0)) + float((_buffModsValue as Dictionary)[_key])
	return _mods



func Equipped(heroId: String) -> Dictionary:
	var _allEquipped: Dictionary = Meta().get("equipped", {})
	var _entry: Dictionary = _allEquipped.get(heroId, {})
	if not _entry.has("hearts"):
		_entry["hearts"] = []
	return _entry



func EquipmentInstance(uid: String) -> Dictionary:
	return (Meta().get("equipment", {}) as Dictionary).get(uid, {}) as Dictionary



func EquipmentOwner(uid: String) -> String:
	return META_LOGIC.EquipmentOwner(Meta().get("equipped", {}) as Dictionary, MetaModelDefine.EQUIP_SLOTS, uid)



func HeartOwner(uid: String) -> String:
	return META_LOGIC.HeartOwner(Meta().get("equipped", {}) as Dictionary, uid)



func HeartInstance(uid: String) -> Dictionary:
	return (Meta().get("heartMethods", {}) as Dictionary).get(uid, {}) as Dictionary


# 心法修炼进度：按角色分开，每角色每套心法一份，rate 成功率 / nodes 节点层数 .
func HeartProgress(heroId: String, heartName: String) -> Dictionary:
	var _all: Dictionary = Meta().get("heartProgress", {}) as Dictionary
	if not (_all.get(heroId) is Dictionary):
		_all[heroId] = {}
		Meta()["heartProgress"] = _all
	var _heroMap: Dictionary = _all[heroId]
	if not (_heroMap.get(heartName) is Dictionary):
		_heroMap[heartName] = {"rate": 100.0, "nodes": {}}
	return _heroMap[heartName] as Dictionary


# 改某角色某套心法的修炼进度并落盘 .
func UpdateHeartProgress(heroId: String, heartName: String, progress: Dictionary) -> void:
	var _all: Dictionary = Meta().get("heartProgress", {}) as Dictionary
	if not (_all.get(heroId) is Dictionary):
		_all[heroId] = {}
		Meta()["heartProgress"] = _all
	var _heroMap: Dictionary = _all[heroId]
	_heroMap[heartName] = progress
	After("heartProgress", {"heroId": heroId, "heart": heartName})


# 废弃心法：从角色已掌握列表移除该心法，并清掉该角色对它的修炼进度；其余角色不受影响 .
func ForgetHeartMethod(heroId: String, heartName: String) -> bool:
	var _key := heartName.strip_edges()
	var _list: Array = HeroHeartMethods(heroId).duplicate()
	if not _list.has(_key):
		return false
	_list.erase(_key)
	var _learnedAll: Dictionary = Meta().get("heroHeartMethods", {}) as Dictionary
	_learnedAll[heroId] = _list
	Meta()["heroHeartMethods"] = _learnedAll
	var _all: Dictionary = Meta().get("heartProgress", {}) as Dictionary
	if _all.get(heroId) is Dictionary:
		var _heroMap: Dictionary = _all[heroId]
		_heroMap.erase(_key)
		_all[heroId] = _heroMap
		Meta()["heartProgress"] = _all
	After("heartForget", {"heroId": heroId, "heart": _key})
	return true



# 角色已掌握的心法名列表（空数组 = 还没学任何心法） .
func HeroHeartMethods(heroId: String) -> Array:
	var _all: Dictionary = Meta().get("heroHeartMethods", {}) as Dictionary
	var _list: Variant = _all.get(heroId, null)
	return _list if _list is Array else []



# 学习心法：校验角色、心法存在、未重复、数量未达上限；成功记入并落盘 .
func LearnHeartMethod(heroId: String, heartId: String) -> Dictionary:
	if not OwnsHero(heroId):
		return {"ok": false, "error": "heroNotOwned", "message": "没有这个角色"}
	var _heartId := heartId.strip_edges()
	var _heartDef: Dictionary = Data.HeartMethod(_heartId) if not _heartId.is_empty() else {}
	if _heartDef.is_empty():
		return {"ok": false, "error": "heartMissing", "message": "心法不存在：%s" % heartId}
	var _list: Array = HeroHeartMethods(heroId)
	if _list.has(_heartId):
		return {"ok": false, "error": "alreadyLearned", "message": "已经掌握该心法：%s" % _heartId}
	if _list.size() >= MAX_HEART_METHODS:
		return {"ok": false, "error": "heartLimit", "message": "心法已达上限（最多 %d 个）" % MAX_HEART_METHODS}
	var _all: Dictionary = Meta().get("heroHeartMethods", {}) as Dictionary
	_list.append(_heartId)
	_all[heroId] = _list
	Meta()["heroHeartMethods"] = _all
	After("heroHeartMethods", {"heroId": heroId, "heartId": _heartId})
	return {"ok": true, "heroId": heroId, "heartId": _heartId, "name": str(_heartDef.get("name", _heartId))}



func ConsumeEquipmentInstance(uid: String) -> bool:
	var _key := uid.strip_edges()
	if _key.is_empty() or not str(EquipmentOwner(_key)).is_empty():
		return false
	var _equipment: Dictionary = Meta().get("equipment", {}) as Dictionary
	if not _equipment.has(_key):
		return false
	_equipment.erase(_key)
	After("equipmentConsume", {"uid": _key})
	return true



func RestoreEquipmentInstance(instance: Dictionary) -> void:
	if not (instance is Dictionary) or (instance as Dictionary).is_empty():
		return
	var _uid := str((instance as Dictionary).get("uid", ""))
	if _uid.is_empty():
		return
	Meta()["equipment"][_uid] = (instance as Dictionary).duplicate(true)
	After("equipmentRestore", {"uid": _uid})




func EquipFromStack(heroId: String, stackUid: String) -> Dictionary:
	if not OwnsHero(heroId):
		return {"ok": false, "error": "heroNotOwned", "message": "没有这个角色"}
	var _stack: Dictionary = Data.StackByUid(stackUid)
	if _stack.is_empty():
		return {"ok": false, "error": "missingStack", "message": "物件不存在"}
	var _def: Dictionary = Data.Item(str(_stack.get("defId", "")))
	var _payload: Variant = _stack.get("equip", null)
	var _hasInstance := _payload is Dictionary and not (_payload as Dictionary).is_empty()
	
	if not _def.is_empty():
		if str(_def.get("category", "")) != "equipment":
			return {"ok": false, "error": "notEquipment", "message": "这不是装备"}
		if not bool(_def.get("final", false)):
			return {"ok": false, "error": "notFinal", "message": "先合成到完整形态再穿"}
	elif not _hasInstance:
		return {"ok": false, "error": "unknownItem", "message": "这不是装备"}
	var _grant: Dictionary = _def.get("grant", {}) if _def.get("grant", {}) is Dictionary else {}
	if not _def.is_empty() and str(_grant.get("type", "")) != "equipment":
		return {"ok": false, "error": "badGrant", "message": "装备定义缺少穿戴配置"}
	
	var _instance: Dictionary
	if _payload is Dictionary and not (_payload as Dictionary).is_empty():
		_instance = (_payload as Dictionary).duplicate(true)
	else:
		_instance = CreateEquipment(_def, _grant)
	Meta()["equipment"][_instance["uid"]] = _instance
	if not Data.RemoveUid(stackUid, 1):
		Meta()["equipment"].erase(_instance["uid"])
		return {"ok": false, "error": "consumeFailed", "message": "扣除装备失败"}
	var _worn := EquipEquipment(heroId, str(_instance["uid"]))
	if not bool(_worn.get("ok", false)):
		Meta()["equipment"].erase(_instance["uid"])
		if _payload is Dictionary and not (_payload as Dictionary).is_empty():
			Data.AddInstanceItem(_payload)
		else:
			Data.AddItem(str(_stack.get("defId", "")), 1)
		return _worn
	return {
		"ok": true,
		"uid": str(_instance["uid"]),
		"slot": str(_instance.get("slot", "")),
		"name": str(_instance.get("name", "")),
	}



func EquipEquipment(heroId: String, equipmentUid: String) -> Dictionary:
	if not OwnsHero(heroId):
		return {"ok": false, "error": "heroNotOwned"}
	var _instance := EquipmentInstance(equipmentUid)
	if _instance.is_empty():
		return {"ok": false, "error": "equipmentMissing"}
	var _slot := str(_instance.get("slot", "weapon"))
	
	if not MetaModelDefine.EQUIP_SLOTS.has(_slot):
		return {"ok": false, "error": "slotMissing", "message": "这不是可穿戴装备"}
	META_LOGIC.ClearSlot(Meta().get("equipped", {}) as Dictionary, _slot, equipmentUid)
	var _entry := Equipped(heroId)
	_entry[_slot] = equipmentUid
	Meta()["equipped"][heroId] = _entry
	After("equip", {"heroId": heroId, "slot": _slot, "uid": equipmentUid})
	return {"ok": true, "slot": _slot}



func Unequip(heroId: String, slot: String) -> void:
	var _entry := Equipped(heroId)
	_entry[slot] = ""
	Meta()["equipped"][heroId] = _entry
	After("unequip", {"heroId": heroId, "slot": slot})



func HeartSlots(heroId: String) -> int:
	return META_LOGIC.HeartSlotCount(HeroLevel(heroId))



func EquipHeart(heroId: String, heartUid: String, slotIndex: int = -1) -> Dictionary:
	if not OwnsHero(heroId):
		return {"ok": false, "error": "heroNotOwned"}
	if HeartInstance(heartUid).is_empty():
		return {"ok": false, "error": "heartMissing"}
	var _entry := Equipped(heroId)
	var _slots := HeartSlots(heroId)
	var _hearts: Array = _entry.get("hearts", [])
	while _hearts.size() < _slots:
		_hearts.append("")
	META_LOGIC.ClearHearts(Meta().get("equipped", {}) as Dictionary, heartUid)
	var _target: int = META_LOGIC.ResolveHeartSlot(slotIndex, _slots, _hearts)
	_hearts[_target] = heartUid
	_entry["hearts"] = _hearts
	Meta()["equipped"][heroId] = _entry
	After("equipHeart", {"heroId": heroId, "uid": heartUid, "slot": _target})
	return {"ok": true, "slot": _target}



func UnequipHeart(heroId: String, slotIndex: int) -> void:
	var _entry := Equipped(heroId)
	var _hearts: Array = _entry.get("hearts", [])
	if slotIndex >= 0 and slotIndex < _hearts.size():
		_hearts[slotIndex] = ""
		_entry["hearts"] = _hearts
		Meta()["equipped"][heroId] = _entry
		After("unequipHeart", {"heroId": heroId, "slot": slotIndex})



func EquipArtifact(artifactId: String) -> void:
	if not (Meta().get("artifacts", []) as Array).has(artifactId):
		return
	Meta()["activeArtifact"] = artifactId
	After("artifact", {"id": artifactId})



func UnequipArtifact() -> void:
	Meta()["activeArtifact"] = ""
	After("artifact", {"id": ""})



func ToggleTalent(talentId: String) -> void:
	if not (Meta().get("talents", []) as Array).has(talentId):
		return
	var _active: Array = Meta().get("activeTalents", [])
	META_LOGIC.ToggleTalent(_active, talentId, MAX_TALENTS)
	Meta()["activeTalents"] = _active
	After("talents", {"active": _active})



func LearnSkill(skillId: String) -> Dictionary:
	var _key := ConstDefine.IdText(skillId)
	if _key.is_empty() or Data.Skill(_key).is_empty():
		return {"ok": false, "error": "skillMissing", "message": "技能不存在"}
	var _root := Meta()
	var _unlocked: Array = _root.get("unlockedSkills", [])
	if _unlocked.has(_key):
		return {"ok": false, "error": "alreadyOwned", "message": "已经掌握该技能",
			"name": str(Data.Skill(_key).get("name", _key))}
	_unlocked.append(_key)
	_root["unlockedSkills"] = _unlocked
	var _result := {"ok": true, "error": "", "id": _key,
		"name": str(Data.Skill(_key).get("name", _key))}
	After("skill", _result)
	return _result



func CraftEnchant(equipmentUid: String, recipeId: String) -> Dictionary:
	var _recipe: Dictionary = Data.EnchantRecipe(recipeId)
	if _recipe.is_empty():
		return {"ok": false, "error": "recipeMissing"}
	var _landingEnchant := load("res://Assets/Scripts/Craft/LandingEnchant.gd")
	return _landingEnchant.new().Run(Data, _recipe, [], {"equipmentUid": equipmentUid})



func BuildParty() -> Array:
	var _units: Array = []
	for _heroId in Team():
		if OwnsHero(str(_heroId)):
			_units.append(BuildHeroUnit(str(_heroId)))
	if _units.is_empty():
		_units.append(META_LOGIC.FallbackUnit())
	return _units



func CaptainId() -> String:
	var _t := Team()
	if not _t.is_empty():
		return str(_t[0])
	var _owned := OwnedHeroIds()
	return str(_owned[0]) if not _owned.is_empty() else ""




func DeployedMaxLevel() -> int:
	var _best := 0
	for _heroId in Team():
		_best = maxi(_best, HeroLevel(str(_heroId)))
	for _heroId in SplitTeam():
		_best = maxi(_best, HeroLevel(str(_heroId)))
	return _best




func WorldRoster() -> Array:
	var _result: Array = []
	var _cap := CaptainId()
	if not _cap.is_empty() and OwnsHero(_cap):
		_result.append(_cap)
	for _heroId in SplitTeam():
		var _id := str(_heroId)
		if OwnsHero(_id) and not _result.has(_id):
			_result.append(_id)
			break
	return _result




func BattleRoster() -> Array:
	var _result: Array = []
	for _heroId in Team():
		var _id := str(_heroId)
		if OwnsHero(_id) and not _result.has(_id):
			_result.append(_id)
	for _heroId in SplitTeam():
		var _id := str(_heroId)
		if OwnsHero(_id) and not _result.has(_id):
			_result.append(_id)
	return _result



func TeamIdsOf(heroId: String) -> Array:
	var _id := heroId.strip_edges()
	if _id.is_empty():
		return []
	if (SplitTeam() as Array).has(_id):
		return (SplitTeam() as Array).duplicate()
	if (Team() as Array).has(_id):
		return (Team() as Array).duplicate()
	return []



func BuildPartyOf(heroId: String) -> Array:
	var _ids: Array = TeamIdsOf(heroId)
	if _ids.is_empty():
		_ids = Team()
	var _units: Array = []
	for _rawId in _ids:
		var _id := str(_rawId)
		if not OwnsHero(_id) or HeroHp(_id) <= 0:
			continue
		_units.append(BuildHeroUnit(_id))
	return _units



func BuildWorldParty() -> Array:
	var _units: Array = []
	for _heroId in BattleRoster():
		if HeroHp(str(_heroId)) <= 0:
			continue
		_units.append(BuildHeroUnit(str(_heroId)))
	return _units



func BuildHeroUnit(heroId: String) -> Dictionary:
	var _base: Dictionary = Data.Hero(heroId)
	var _level := HeroLevel(heroId)
	var _stats: Dictionary = (_base.get("stats", {}) as Dictionary).duplicate(true)
	var _strengthMultiplier := maxf(0.0, float(_base.get("strengthMultiplier", 1.0)))
	for _key in _stats.keys():
		var _value: Variant = _stats[_key]
		if _value is float or _value is int:
			# 速度不乘强度系数：速度是大世界跑速与战场移动的统一口径，保持表里原值。
			if str(_key) == "speed":
				continue
			_stats[_key] = float(_value) * _strengthMultiplier
	var _levelScale: float = META_LOGIC.HeroLevelScale(_level)
	_stats["atk"] = float(_stats.get("atk", 10)) * _levelScale
	_stats["maxHp"] = float(_stats.get("maxHp", 100)) * _levelScale
	_stats["def"] = float(_stats.get("def", 0)) * _levelScale
	_stats["crit"] = float(_stats.get("crit", 0.05))
	_stats["dodge"] = float(_stats.get("dodge", 0.0))
	_stats["critDamage"] = float(_stats.get("critDamage", 1.5))
	_stats["speed"] = float(_stats.get("speed", 10))
	_stats["thorns"] = 0.0
	var _skillIds: Array = (_base.get("skills", []) as Array).duplicate()
	var _skillMods: Array = []
	var _triggers: Array = []
	var _entry := Equipped(heroId)
	for _slot in MetaModelDefine.EQUIP_SLOTS:
		var _equipmentUid := str(_entry.get(_slot, ""))
		if _equipmentUid.is_empty():
			continue
		var _instance := EquipmentInstance(_equipmentUid)
		if _instance.is_empty():
			continue
		META_LOGIC.ApplyMods(_stats, _instance.get("stats", {}))
		# 词条与附魔同表：逐条应用属性与附加技能 .
		for _affixId in _instance.get("affixes", []):
			ApplyAffixDef(Data.Affix(str(_affixId)), _stats, _skillMods, _triggers)
		for _grantedSkill in _instance.get("skillIds", []):
			var _grantedId := ConstDefine.IdText(_grantedSkill)
			if not _skillIds.has(_grantedId):
				_skillIds.append(_grantedId)
		var _enchantId := str(_instance.get("enchantId", ""))
		if not _enchantId.is_empty():
			ApplyAffixDef(Data.Affix(_enchantId), _stats, _skillMods, _triggers)
	var _hearts: Array = _entry.get("hearts", [])
	for _heartUid in _hearts:
		if str(_heartUid).is_empty():
			continue
		var _heart := HeartInstance(str(_heartUid))
		for _node in _heart.get("nodes", []):
			META_LOGIC.ApplyHeartNode(_stats, _node, _skillMods)
	# 天赋激活节点：属性进 stats，技能进技能列表并带等级 .
	var _talentSkillLevels: Dictionary = {}
	# 心法修炼进度：该角色已修炼节点的属性/技能增伤按层叠加，习得技能并入技能列表 .
	var _heartProgressAll: Variant = Meta().get("heartProgress", {})
	if _heartProgressAll is Dictionary and (_heartProgressAll as Dictionary).get(heroId) is Dictionary:
		var _heroHearts: Dictionary = (_heartProgressAll as Dictionary)[heroId]
		for _heartName in _heroHearts.keys():
			var _treeDef: Dictionary = HEART_DEFINE.TREES.get(str(_heartName), {})
			var _treeNodes: Array = _treeDef.get("nodes", [])
			var _entryProg: Variant = _heroHearts[_heartName]
			if not (_entryProg is Dictionary):
				continue
			var _levels: Variant = (_entryProg as Dictionary).get("nodes", {})
			if not (_levels is Dictionary):
				continue
			for _rawIndex in (_levels as Dictionary).keys():
				var _layer := int((_levels as Dictionary)[_rawIndex])
				var _nodeIndex := int(_rawIndex)
				if _layer <= 0 or _nodeIndex < 0 or _nodeIndex >= _treeNodes.size():
					continue
				var _heartNode: Dictionary = _treeNodes[_nodeIndex]
				META_LOGIC.ApplyHeartTreeMods(_stats, _heartNode, _layer)
				for _rawSkillMod in _heartNode.get("skillMods", []):
					if not (_rawSkillMod is Dictionary):
						continue
					var _skillMod: Dictionary = (_rawSkillMod as Dictionary).duplicate(true)
					_skillMod["value"] = float(_skillMod.get("value", 0.0)) * float(_layer)
					_skillMods.append(_skillMod)
				var _skillGrant: Variant = _heartNode.get("skill", null)
				if _skillGrant is Dictionary:
					var _heartSkillId := ConstDefine.IdText((_skillGrant as Dictionary).get("id", ""))
					if _heartSkillId.is_empty():
						continue
					_talentSkillLevels[_heartSkillId] = maxi(
						int(_talentSkillLevels.get(_heartSkillId, 0)), int((_skillGrant as Dictionary).get("level", 1)))
					if not _skillIds.has(_heartSkillId):
						_skillIds.append(_heartSkillId)
	var _talentTreeId := str(_base.get("talentId", ""))
	if not _talentTreeId.is_empty():
		var _tree: Dictionary = Data.TalentTree(_talentTreeId)
		var _talentPicks: Dictionary = HeroTalentPicks(heroId)
		for _rawTier in _tree.get("nodes", []):
			var _tier: Dictionary = _rawTier
			var _pickedId := str(_talentPicks.get(str(int(_tier.get("level", 0))), ""))
			if _pickedId.is_empty():
				continue
			var _talentNode: Dictionary = Data.TalentNode(_pickedId)
			for _rawBonus in _talentNode.get("bonuses", []):
				var _bonus: Dictionary = _rawBonus
				if str(_bonus.get("type", "")) == "attr":
					META_LOGIC.ApplyMods(_stats, {str(_bonus.get("key", "")): float(_bonus.get("value", 0.0))})
				elif str(_bonus.get("type", "")) == "skill":
					var _talentSkillId := ConstDefine.IdText(_bonus.get("skillId", ""))
					if _talentSkillId.is_empty():
						continue
					_talentSkillLevels[_talentSkillId] = maxi(
						int(_talentSkillLevels.get(_talentSkillId, 0)), int(_bonus.get("level", 1)))
					if not _skillIds.has(_talentSkillId):
						_skillIds.append(_talentSkillId)
	for _talentId in ActiveTalentIds():
		META_LOGIC.ApplyMods(_stats, Data.Talent(str(_talentId)).get("mods", {}))
	META_LOGIC.ApplyMods(_stats, BuffMods())
	for _skillId in Meta().get("unlockedSkills", []):
		var _unlockedId := ConstDefine.IdText(_skillId)
		if not _skillIds.has(_unlockedId):
			_skillIds.append(_unlockedId)
	var _artifactId := ActiveArtifactId()
	if not _artifactId.is_empty():
		var _artifactEffect: Dictionary = Data.Artifact(_artifactId).get("effect", {})
		if str(_artifactEffect.get("type", "")) == "skillDamage":
			_skillMods.append({"type": "skillDamage", "tag": "", "value": float(_artifactEffect.get("value", 0.0))})
	_stats["crit"] = clampf(float(_stats.get("crit", 0.0)), 0.0, 0.85)
	_stats["dodge"] = clampf(float(_stats.get("dodge", 0.0)), 0.0, 0.75)
	var _skills: Array = []
	for _i in range(mini(_skillIds.size(), 8)):
		var _skillId := ConstDefine.IdText(_skillIds[_i])
		if Data.Skill(_skillId).is_empty():
			continue
		_skills.append({"id": _skillId, "level": int(_talentSkillLevels.get(_skillId, 1))})
	if _skills.is_empty():
		_skills.append({"id": 1, "level": 1})
	var _unit := META_LOGIC.HeroUnit(heroId, _base, _level, _stats, _skills, _skillMods, _triggers)
	var _heroEntry: Dictionary = Meta()["heroes"][heroId]
	var _maxHp := float(_unit.get("maxHp", 1.0))
	var _maxMp := float(_unit.get("maxMp", 0.0))
	_unit["hp"] = clampf(float(_heroEntry.get("hp", _maxHp)), 0.0, _maxHp)
	_unit["mp"] = clampf(float(_heroEntry.get("mp", _maxMp)), 0.0, _maxMp)
	return _unit


# 角色最终速度点数（含强度系数、装备、心法、天赋、增益）：大世界跑速按它换算。
func HeroSpeedPoints(heroId: String) -> float:
	if not OwnsHero(heroId):
		return 0.0
	return float(BuildHeroUnit(heroId).get("speed", 10.0))



func BuildEnemy(enemyId: String, levelOverride: int = 0, uid: String = "",
		equipment: Array = []) -> Dictionary:
	var _base: Dictionary = Data.Enemy(enemyId)
	var _level := levelOverride if levelOverride > 0 else int(_base.get("level", 1))
	var _unitUid := uid if not uid.is_empty() else "enemy:%s:%d" % [enemyId, Time.get_ticks_usec()]
	return META_LOGIC.EnemyUnit(enemyId, _base, _level, _unitUid, equipment)



func BuildBattleGlobals() -> Dictionary:
	var _artifactId := ActiveArtifactId()
	var _artifactEffect: Dictionary = {}
	if not _artifactId.is_empty():
		_artifactEffect = (Data.Artifact(_artifactId).get("effect", {}) as Dictionary).duplicate(true)
	var _talentMods: Array = []
	for _talentId in ActiveTalentIds():
		_talentMods.append((Data.Talent(str(_talentId)).get("mods", {}) as Dictionary).duplicate(true))
	return {
		"artifactId": _artifactId,
		"artifactEffect": _artifactEffect,
		"talentMods": _talentMods,
	}



func HeroHp(heroId: String) -> int:
	if not OwnsHero(heroId):
		return 0
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _maxHp := int(BuildHeroUnit(heroId).get("maxHp", 0))
	var _current := int(_entry.get("hp", _maxHp))
	if _current < 0 or _current > _maxHp:
		_current = _maxHp
		_entry["hp"] = _current
	return _current



func HeroMp(heroId: String) -> int:
	if not OwnsHero(heroId):
		return 0
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _maxMp := int(BuildHeroUnit(heroId).get("maxMp", 0))
	var _current := int(_entry.get("mp", _maxMp))
	if _current < 0 or _current > _maxMp:
		_current = _maxMp
		_entry["mp"] = _current
	return _current



func SetHeroBattleState(heroId: String, hp: float, mp: float) -> void:
	if not OwnsHero(heroId):
		return
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _unit := BuildHeroUnit(heroId)
	_entry["hp"] = clampf(hp, 0.0, float(_unit.get("maxHp", 1.0)))
	_entry["mp"] = clampf(mp, 0.0, float(_unit.get("maxMp", 0.0)))
	After("heroState", {"heroId": heroId, "hp": _entry["hp"], "mp": _entry["mp"]})



func RestoreAllHeroesFull() -> void:
	for _heroId in OwnedHeroIds():
		var _unit := BuildHeroUnit(str(_heroId))
		SetHeroBattleState(str(_heroId), float(_unit.get("maxHp", 1.0)),
			float(_unit.get("maxMp", 0.0)))




const REVIVE_WINDOW_SECONDS := 1800

const REVIVE_COST_MAX := 3



func ReviveCost() -> int:
	var _state: Dictionary = Meta().get("revive", {})
	return clampi(int(_state.get("cost", 1)), 1, REVIVE_COST_MAX)



func MarkReviveSkipped() -> void:
	var _state: Dictionary = Meta().get("revive", {})
	if int(_state.get("pendingSince", 0)) > 0:
		return
	_state["pendingSince"] = int(Time.get_unix_time_from_system())
	Meta()["revive"] = _state
	Saves.MarkDirty()
	After("revive", _state.duplicate())



func MarkRevive() -> void:
	var _state: Dictionary = Meta().get("revive", {})
	var _last := int(_state.get("lastReviveTs", 0))
	var _cost := clampi(int(_state.get("cost", 1)), 1, REVIVE_COST_MAX)
	var _now := int(Time.get_unix_time_from_system())
	if _last > 0 and _now - _last <= REVIVE_WINDOW_SECONDS:
		_cost = mini(_cost + 1, REVIVE_COST_MAX)
	_state["cost"] = _cost
	_state["lastReviveTs"] = _now
	_state["pendingSince"] = 0
	Meta()["revive"] = _state
	Saves.MarkDirty()
	After("revive", _state.duplicate())



func ApplyOfflineReviveDecay() -> bool:
	var _state: Dictionary = Meta().get("revive", {})
	var _pending := int(_state.get("pendingSince", 0))
	if _pending <= 0:
		return false
	var _now := int(Time.get_unix_time_from_system())
	if _now - _pending <= REVIVE_WINDOW_SECONDS:
		return false
	_state["cost"] = maxi(1, int(_state.get("cost", 1)) - 1)
	_state["pendingSince"] = 0
	Meta()["revive"] = _state
	Saves.MarkDirty()
	After("revive", _state.duplicate())
	return true



func HasPendingDefeat() -> bool:
	return bool(Meta().get("pendingDefeat", false))



func SetPendingDefeat(flag: bool) -> void:
	Meta()["pendingDefeat"] = flag
	Saves.MarkDirty()
	After("defeat", {"pending": flag})



func ReturnSplitToPool() -> Array:
	var _root := Meta()
	var _split: Array = _root.get("splitTeam", []) as Array
	if _split.is_empty():
		return []
	var _released: Array = []
	for _rawId in _split:
		var _id := str(_rawId)
		if OwnsHero(_id) and not _released.has(_id):
			_released.append(_id)
	_root["splitTeam"] = []
	Saves.MarkDirty()
	After("teams", {"team": _root["team"], "splitTeam": _root["splitTeam"]})
	return _released



func ReturnDefeatedSplitToPool() -> Array:
	var _released: Array = ReturnSplitToPool()
	for _heroId in _released:
		SetHeroBattleState(str(_heroId), 1.0, 1.0)
	return _released



func DamageHero(heroId: String, amount: float) -> void:
	if not OwnsHero(heroId):
		return
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _maxHp := int(BuildHeroUnit(heroId).get("maxHp", 0))
	var _current := int(_entry.get("hp", _maxHp))
	_entry["hp"] = clampi(_current - int(ceil(amount)), 0, _maxHp)
	After("heroHp", {"heroId": heroId, "hp": _entry["hp"]})



func UseConsumableOnHero(heroId: String, itemId: String, qty: int = 1) -> Dictionary:
	if not OwnsHero(heroId):
		return {"ok": false, "error": "heroNotOwned", "message": "没有这个角色"}
	if qty <= 0 or int(Data.CountItem(itemId)) < qty:
		return {"ok": false, "error": "itemShort", "message": "药品不足"}
	var _def: Dictionary = Data.Item(itemId)
	if str(_def.get("category", "")) != "consumable":
		return {"ok": false, "error": "notConsumable", "message": "这不是消耗品"}
	var _use: Dictionary = _def.get("battleUse", {})
	var _heal := int(_use.get("heal", 0))
	var _mp := int(_use.get("mp", 0))
	if _heal <= 0 and _mp <= 0:
		return {"ok": false, "error": "noDailyEffect", "message": "这个物品不能直接使用"}
	if not Data.TakeItem(itemId, qty):
		return {"ok": false, "error": "itemShort", "message": "药品不足"}
	var _entry: Dictionary = Meta()["heroes"][heroId]
	var _unit := BuildHeroUnit(heroId)
	var _maxHp := float(_unit.get("maxHp", 0.0))
	var _maxMp := float(_unit.get("maxMp", 0.0))
	var _beforeHp := HeroHp(heroId)
	var _beforeMp := HeroMp(heroId)
	_entry["hp"] = minf(_maxHp, _beforeHp + _heal * qty)
	_entry["mp"] = minf(_maxMp, _beforeMp + _mp * qty)
	After("heroState", {"heroId": heroId, "hp": _entry["hp"], "mp": _entry["mp"], "source": "consumable"})
	return {"ok": true, "heroId": heroId, "hp": _entry["hp"], "mp": _entry["mp"],
		"healed": int(_entry["hp"]) - _beforeHp, "restoredMp": int(_entry["mp"]) - _beforeMp,
		"message": "已使用 %s" % str(_def.get("name", itemId))}



func HeroSummary(heroId: String) -> Dictionary:
	if not OwnsHero(heroId):
		return {}
	var _base: Dictionary = Data.Hero(heroId)
	var _level := HeroLevel(heroId)
	var _unit := BuildHeroUnit(heroId)
	var _exp := int((Meta()["heroes"][heroId] as Dictionary).get("exp", 0))
	var _summary := META_LOGIC.HeroSummary(heroId, _base, _level, _exp, _unit, Equipped(heroId))
	_summary["hp"] = HeroHp(heroId)
	_summary["mp"] = HeroMp(heroId)
	return _summary



func After(action: String, payload: Dictionary) -> void:
	Saves.MarkDirty()
	if ModuleRef != null:
		ModuleRef.Events().Dispatch(Topics.PROFILE_CHANGED, {"action": action, "payload": payload})
