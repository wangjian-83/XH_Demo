extends Node

const VALIDATOR = preload("res://Addons/DataEditor/DataValidator.gd")

func _ready() -> void:
	var _tables := {}
	for _name in ["items", "skills", "heroes", "artifacts", "talents", "heartMethods", "affixes", "enchantments"]:
		var _path := "res://Assets/Config/data/%s.json" % _name
		if not FileAccess.file_exists(_path):
			continue
		var _raw := FileAccess.get_file_as_string(_path)
		var _parsed = JSON.parse_string(_raw)
		if _parsed == null:
			continue
		_tables[_name] = _parsed
	var _findings: Array = VALIDATOR.Validate(_tables)
	var _errs := 0
	for _f in _findings:
		if str(_f.get("level", "")) == "error":
			_errs += 1
			print("ERROR %s/%s %s : %s" % [_f.get("table"), _f.get("row"), _f.get("field"), _f.get("message")])
	print("VALIDATE errors=%d total=%d" % [_errs, _findings.size()])
	get_tree().quit(0)
