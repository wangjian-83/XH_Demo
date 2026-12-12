extends SceneTree

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")


func _initialize() -> void:
	var _table := SCHEMA.GetTable("items")
	var _fields := SCHEMA.FieldMap(_table)
	var _required := [
		"battleItemType", "battleTarget", "battleRange", "battleShape",
		"battleRadius", "battleDamageRatio", "battleDamageFlat",
		"battleHeal", "battleMp", "battleStatus", "battleStatusRounds", "battleStatusStacks",
	]
	var _missing: Array = []
	for _key in _required:
		if not _fields.has(_key):
			_missing.append(_key)
	var _row: Dictionary = SCHEMA.MakeRow(_table)
	print("ITEM_SCHEMA missing=%s type=%s" % [str(_missing), str(_row.get("battleItemType", "<missing>"))])
	quit(0 if _missing.is_empty() and str(_row.get("battleItemType", "")) == "" else 1)
