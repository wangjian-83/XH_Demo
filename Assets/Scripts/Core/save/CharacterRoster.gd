
# 角色名册 , 维护 meta/characters 里的同职业多角色列表与当前选择 .
extends Node


# 角色列表在存档里的键路径 .
const KEY := "meta/characters"

# 当前选中角色 id 的键路径 .
const CURRENT_KEY := "meta/currentCharacter"

# 角色行内任务进度的键名 .
const QUESTS_KEY := "quests"


# 存档仓库 .
var saves: SaveStore = null

# 当前投影到游戏数据的角色，切换编号后必须重新装载。
var boundCharacterId := ""



# 注入存档仓库 .
func Setup(savesRef: SaveStore) -> void:
	saves = savesRef



# 取全部角色行 , 存档未就绪时返回空 .
func List() -> Array:
	if saves == null:
		return []
	# 读到的角色列表原始值 .
	var _rows: Variant = saves.GetValue(KEY, [])
	return _rows if _rows is Array else []



# 是否已有角色 .
func HasAny() -> bool:
	return not List().is_empty()



# 新建同职业角色 , 按已有序号取下一个编号 , 例如 剑客加序号 .
func Create(heroTag: String, heroName: String) -> Dictionary:
	# 已有角色行 .
	var _rows := List()
	# 已占用序号表 .
	var _used := {}
	# 遍历已有角色 .
	for _row in _rows:
		# 当前角色行 .
		var _entry: Dictionary = _row
		if str(_entry.get("hero", "")) == heroTag:
			_used[int(_entry.get("order", 0))] = true
	# 新角色序号 .
	var _order := 1
	var deletedIds: Array = saves.GetValue("meta/deletedCharacterIds", [])
	while _used.has(_order) or deletedIds.has("%s_%d" % [heroName, _order]) or not EntryOf("%s_%d" % [heroName, _order]).is_empty():
		_order += 1
	# 新建角色行 .
	var _created := {
		"id": "%s_%d" % [heroName, _order],
		"hero": heroTag,
		"order": _order,
	}
	# 追加后的角色列表 .
	var _next: Array = _rows.duplicate()
	_next.append(_created)
	saves.SetValue(KEY, _next)
	return _created



# 选中指定角色 id , 不存在时返回 false .
func Select(id: String) -> bool:
	if not isUniqueId(id):
		return false
	if CurrentId() != id:
		storeActiveCharacter()
		boundCharacterId = ""
	saves.SetValue(CURRENT_KEY, id)
	return true



# 取当前角色 id , 失效时返回空 .
func CurrentId() -> String:
	if saves == null:
		return ""
	# 读到的当前角色 id .
	var _id := str(saves.GetValue(CURRENT_KEY, ""))
	return _id if not EntryOf(_id).is_empty() else ""



# 取当前角色的任务进度 .
func CharacterQuests() -> Dictionary:
	# 角色行里的任务进度原始值 .
	var _raw: Variant = EntryOf(CurrentId()).get(QUESTS_KEY, {})
	return _raw if _raw is Dictionary else {}



# 写当前角色的任务进度 .
func SetCharacterQuests(progress: Dictionary) -> bool:
	# 当前角色 id .
	var _id := CurrentId()
	if _id.is_empty():
		return false
	# 角色行列表 .
	var _rows := List()
	# 查找匹配 id 的角色行 .
	for _row in _rows:
		if str((_row as Dictionary).get("id", "")) == _id:
			(_row as Dictionary)[QUESTS_KEY] = progress.duplicate(true)
			saves.SetValue(KEY, _rows)
			return true
	return false



# 按 id 找角色行 , 找不到返回空字典 .
func isUniqueId(id: String) -> bool:
	if id.is_empty():
		return false
	var count := 0
	for row in List():
		if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
			count += 1
	return count == 1


# 删除唯一编号对应的角色，保留编号以防旧地图被新角色误读。
func deleteCharacter(id: String) -> bool:
	if saves == null or not isUniqueId(id):
		return false
	var wasCurrent := CurrentId() == id
	if wasCurrent:
		boundCharacterId = ""
	var characters := List().duplicate(true)
	for index in range(characters.size() - 1, -1, -1):
		if str((characters[index] as Dictionary).get("id", "")) == id:
			characters.remove_at(index)
	var deletedIds: Array = saves.GetValue("meta/deletedCharacterIds", []).duplicate()
	if not deletedIds.has(id):
		deletedIds.append(id)
	if wasCurrent:
		var shared := sharedCurrencies().duplicate(true)
		var sharedFlags := accountFlags().duplicate(true)
		var legacy: Variant = saves.GetValue("meta/legacyCharacterData", null)
		var defaults: Dictionary = saves.DefaultData()
		for key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "battlefield"]:
			saves.Data[key] = defaults[key]
		saves.Data["meta"]["currentCharacter"] = ""
		saves.Data["meta"]["sharedCurrencies"] = shared
		if legacy != null:
			saves.Data["meta"]["legacyCharacterData"] = legacy
		saves.Data["meta"]["sharedFlags"] = sharedFlags
		for key in ["gold", "feather"]:
			saves.Data["profile"]["currencies"][key] = shared[key]
	saves.Data["meta"]["characters"] = characters
	saves.Data["meta"]["deletedCharacterIds"] = deletedIds
	saves.MarkDirty()
	return true


# 只打包当前角色实际使用的游戏数据，名册和账号设置保持独立。
func captureCharacterState(id: String) -> Dictionary:
	if saves == null or not isUniqueId(id) or CurrentId() != id or boundCharacterId != id:
		return {}
	var state := {}
	for key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "battlefield"]:
		if saves.Data.has(key):
			var value: Variant = saves.Data[key]
			state[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	state["characterId"] = id
	state["accountId"] = str(Kernel.Account.AuthUid())
	state["quests"] = CharacterQuests().duplicate(true)
	if state.get("meta") is Dictionary:
		state["meta"].erase("characters")
		state["meta"].erase("currentCharacter")
		state["meta"].erase("deletedCharacterIds")
		state["meta"].erase("sharedCurrencies")
		state["meta"].erase("legacyCharacterData")
		state["meta"].erase("sharedFlags")
	if state.get("profile") is Dictionary:
		var currencies: Dictionary = state["profile"].get("currencies", {})
		currencies.erase("gold")
		currencies.erase("feather")
	return state


func characterState(id: String) -> Dictionary:
	if not isUniqueId(id):
		return {}
	var entry := EntryOf(id)
	var state: Variant = entry.get("characterState", entry.get("campState", {}))
	if not (state is Dictionary) or not validCharacterState(state):
		return {}
	if state.get("characterId") != id or state.get("accountId") != str(Kernel.Account.AuthUid()):
		return {}
	return (state as Dictionary).duplicate(true)


func saveCharacterState(id: String, state: Dictionary) -> bool:
	if not isUniqueId(id) or not validCharacterState(state):
		return false
	if state.get("characterId") != id or state.get("accountId") != str(Kernel.Account.AuthUid()):
		return false
	var characters := List().duplicate(true)
	for entry in characters:
		if str((entry as Dictionary).get("id", "")) == id:
			(entry as Dictionary)["characterState"] = state.duplicate(true)
			(entry as Dictionary).erase("campState")
			saves.SetValue(KEY, characters)
			return true
	return false


func storeActiveCharacter() -> bool:
	var state := captureCharacterState(boundCharacterId)
	if state.is_empty():
		return false
	var entry := EntryOf(boundCharacterId)
	entry["characterState"] = state
	entry.erase("campState")
	return true


# 金币和羽毛属于账号，其余货币保留在角色档案。
func sharedCurrencies() -> Dictionary:
	var meta: Dictionary = saves.Data.get("meta", {})
	var shared: Variant = meta.get("sharedCurrencies")
	if shared is Dictionary:
		for key in ["gold", "feather"]:
			(shared as Dictionary)[key] = maxi(0, int((shared as Dictionary).get(key, 0)))
		return shared as Dictionary
	var profile: Dictionary = saves.Data.get("profile", {})
	var currencies: Dictionary = profile.get("currencies", {})
	var result := {"gold": int(currencies.get("gold", 120)), "feather": int(currencies.get("feather", 0))}
	meta["sharedCurrencies"] = result
	saves.Data["meta"] = meta
	return result


func accountFlags() -> Dictionary:
	var meta: Dictionary = saves.Data.get("meta", {})
	var flags: Variant = meta.get("sharedFlags")
	if flags is Dictionary:
		return flags as Dictionary
	var result := {}
	meta["sharedFlags"] = result
	saves.Data["meta"] = meta
	return result


# 将旧背包中的羽毛移入账号余额，其余堆叠保持原样。
func extractFeathers(data: Dictionary) -> int:
	var count := 0
	for key in ["board", "inventory", "cube"]:
		var stacks: Variant = data.get(key)
		if not (stacks is Array):
			continue
		for index in range((stacks as Array).size() - 1, -1, -1):
			var stack: Variant = (stacks as Array)[index]
			if not (stack is Dictionary):
				continue
			var defId := str((stack as Dictionary).get("defId", ""))
			var isFeather := defId == "羽毛"
			if not isFeather and DataMgr.IsLive():
				isFeather = str(DataMgr.Instance.Item(defId).get("tag", "")) == "羽毛"
			if isFeather:
				count += maxi(0, int((stack as Dictionary).get("qty", 0)))
				(stacks as Array).remove_at(index)
	return count


func prepareLoadedCharacters(legacy: bool) -> void:
	boundCharacterId = ""
	sharedCurrencies()
	var id := CurrentId()
	var profile: Dictionary = saves.Data.get("profile", {})
	if legacy and HasAny() and str(profile.get("name", "")) != id:
		archiveLegacyCharacterData()
	if legacy:
		var shared := sharedCurrencies()
		var oldFlags: Dictionary = saves.Data.get("flags", {})
		var flags := accountFlags()
		if bool(oldFlags.get("craftTestGoldV1", false)):
			flags["craftTestGoldV1"] = true
		if bool(oldFlags.get("debugGrantXrayFeatherV1", false)):
			flags["debugGrantFeatherV1"] = true
		var currentIsKnown := not id.is_empty() and str(profile.get("name", "")) == id
		if currentIsKnown:
			shared["feather"] = int(shared.get("feather", 0)) + extractFeathers(saves.Data)
		for entry in List():
			if not (entry is Dictionary):
				continue
			var row := entry as Dictionary
			var rowId := str(row.get("id", ""))
			if currentIsKnown and rowId == id:
				continue
			var state := characterState(rowId)
			if not state.is_empty():
				var characterFlags: Dictionary = state.get("flags", {})
				if bool(characterFlags.get("craftTestGoldV1", false)):
					flags["craftTestGoldV1"] = true
				if bool(characterFlags.get("debugGrantXrayFeatherV1", false)):
					flags["debugGrantFeatherV1"] = true
				shared["feather"] = int(shared.get("feather", 0)) + extractFeathers(state)
				row["characterState"] = state
				row.erase("campState")
	if id.is_empty() or not isUniqueId(id):
		return
	var stored := characterState(id)
	# 旧版只有当前角色的全局投影，名称吻合时才迁移给该角色。
	if legacy and str(profile.get("name", "")) == id:
		boundCharacterId = id
		storeActiveCharacter()
	elif not stored.is_empty():
		restoreCharacterState(id, stored, false)


func archiveLegacyCharacterData() -> void:
	var meta: Dictionary = saves.Data.get("meta", {})
	if meta.has("legacyCharacterData"):
		return
	var archive := {}
	for key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "battlefield"]:
		if saves.Data.has(key):
			var value: Variant = saves.Data[key]
			archive[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	var archivedMeta: Dictionary = archive.get("meta", {})
	for key in ["characters", "currentCharacter", "deletedCharacterIds", "sharedCurrencies", "sharedFlags", "legacyCharacterData"]:
		archivedMeta.erase(key)
	var currencies: Dictionary = (archive.get("profile", {}) as Dictionary).get("currencies", {})
	currencies.erase("gold")
	currencies.erase("feather")
	meta["legacyCharacterData"] = archive


# 新游戏从默认数据创建所选角色，避免沿用其他角色的装备和进度。
func startFreshCharacter(id: String) -> bool:
	if saves == null or not isUniqueId(id) or CurrentId() != id:
		return false
	var hero := str(EntryOf(id).get("hero", ""))
	if hero.is_empty():
		return false
	var savedState := characterState(id)
	if not savedState.is_empty():
		return restoreCharacterState(id, savedState)
	var defaults: Dictionary = saves.DefaultData()
	var meta: Dictionary = defaults["meta"]
	meta["heroes"] = {hero: {"level": 1, "exp": 0}}
	meta["team"] = [hero]
	var profile: Dictionary = defaults["profile"]
	profile["name"] = id
	var state := {
		"profile": profile, "inventory": defaults["inventory"],
		"board": defaults["board"], "cube": defaults["cube"],
		"meta": meta, "flags": defaults["flags"], "statistics": defaults["statistics"],
		"battlefield": defaults["battlefield"],
		"quests": {}, "characterId": id, "accountId": str(Kernel.Account.AuthUid()),
	}
	return restoreCharacterState(id, state)


# 校验角色后整体恢复该角色的数据，保留账号名册。
func restoreCharacterState(id: String, state: Dictionary, notify := true) -> bool:
	if saves == null or not isUniqueId(id) or CurrentId() != id or not validCharacterState(state):
		return false
	if str(state["characterId"]) != id or str(state["accountId"]) != str(Kernel.Account.AuthUid()):
		return false
	var shared := sharedCurrencies().duplicate(true)
	var flags := accountFlags().duplicate(true)
	var legacy: Variant = saves.GetValue("meta/legacyCharacterData", null)
	var normalized := state.duplicate(true)
	var feathers := extractFeathers(normalized)
	if feathers > 0 and characterState(id).is_empty():
		shared["feather"] = int(shared.get("feather", 0)) + feathers
	var characters := List()
	var deletedIds: Array = saves.GetValue("meta/deletedCharacterIds", [])
	for key in ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "battlefield"]:
		if normalized.has(key):
			var value: Variant = normalized[key]
			saves.Data[key] = value.duplicate(true) if value is Dictionary or value is Array else value
		else:
			saves.Data.erase(key)
	var meta: Dictionary = saves.Data["meta"]
	meta.erase("legacyCharacterData")
	meta["characters"] = characters
	meta["currentCharacter"] = id
	meta["deletedCharacterIds"] = deletedIds
	meta["sharedCurrencies"] = shared
	meta["sharedFlags"] = flags
	if legacy != null:
		meta["legacyCharacterData"] = legacy
	var profile: Dictionary = saves.Data["profile"]
	var currencies: Dictionary = profile.get("currencies", {})
	for key in ["gold", "feather"]:
		currencies[key] = shared[key]
	profile["currencies"] = currencies
	boundCharacterId = id
	var entry := EntryOf(id)
	entry[QUESTS_KEY] = (state.get("quests", {}) as Dictionary).duplicate(true)
	if feathers > 0:
		storeActiveCharacter()
	if notify:
		saves.MarkDirty()
		saves.DispatchPlayerLoaded(false)
	return true


static func validCharacterState(state: Dictionary) -> bool:
	return state.get("meta") is Dictionary and state.get("inventory") is Array \
		and state.get("profile") is Dictionary and state.get("quests") is Dictionary \
		and state.get("characterId") is String and not str(state["characterId"]).is_empty() \
		and state.get("accountId") is String and not str(state["accountId"]).is_empty()


# 按角色编号查找存档行。
func EntryOf(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	# 遍历角色行查找 .
	for _row in List():
		if str((_row as Dictionary).get("id", "")) == id:
			return _row
	return {}
