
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
	while _used.has(_order):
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
	if id.is_empty() or EntryOf(id).is_empty():
		return false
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
func EntryOf(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	# 遍历角色行查找 .
	for _row in List():
		if str((_row as Dictionary).get("id", "")) == id:
			return _row
	return {}
