
extends Node


const KEY := "meta/characters"

const CURRENT_KEY := "meta/currentCharacter"

const QUESTS_KEY := "quests"


var saves: SaveStore = null



func Setup(savesRef: SaveStore) -> void:
	saves = savesRef



func List() -> Array:
	if saves == null:
		return []
	var _rows: Variant = saves.GetValue(KEY, [])
	return _rows if _rows is Array else []



func HasAny() -> bool:
	return not List().is_empty()



func Create(heroTag: String, heroName: String) -> Dictionary:
	var _rows := List()
	var _used := {}
	for _row in _rows:
		var _entry: Dictionary = _row
		if str(_entry.get("hero", "")) == heroTag:
			_used[int(_entry.get("order", 0))] = true
	var _order := 1
	while _used.has(_order):
		_order += 1
	var _created := {
		"id": "%s_%d" % [heroName, _order],
		"hero": heroTag,
		"order": _order,
	}
	var _next: Array = _rows.duplicate()
	_next.append(_created)
	saves.SetValue(KEY, _next)
	return _created



func Select(id: String) -> bool:
	if id.is_empty() or EntryOf(id).is_empty():
		return false
	saves.SetValue(CURRENT_KEY, id)
	return true



func CurrentId() -> String:
	if saves == null:
		return ""
	var _id := str(saves.GetValue(CURRENT_KEY, ""))
	return _id if not EntryOf(_id).is_empty() else ""



func CharacterQuests() -> Dictionary:
	var _raw: Variant = EntryOf(CurrentId()).get(QUESTS_KEY, {})
	return _raw if _raw is Dictionary else {}



func SetCharacterQuests(progress: Dictionary) -> bool:
	var _id := CurrentId()
	if _id.is_empty():
		return false
	var _rows := List()
	for _row in _rows:
		if str((_row as Dictionary).get("id", "")) == _id:
			(_row as Dictionary)[QUESTS_KEY] = progress.duplicate(true)
			saves.SetValue(KEY, _rows)
			return true
	return false



func EntryOf(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for _row in List():
		if str((_row as Dictionary).get("id", "")) == id:
			return _row
	return {}
