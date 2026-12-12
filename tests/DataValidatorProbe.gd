extends SceneTree

## 只读探针：按编辑器同款加载全部数据表，跑一次保存校验并打印发现清单（不写盘）。


func _init() -> void:
	var _store = load("res://Addons/DataEditor/DataStore.gd").new()
	var _result: Dictionary = _store.LoadAll()
	print("LOAD_ERRORS=", JSON.stringify(_result.get("errors", {})))
	var _validator = load("res://Addons/DataEditor/DataValidator.gd")
	var _findings: Array = _validator.Validate(_store.tables, _store.baseDir, {})
	var _errors := 0
	var _warnings := 0
	for _finding in _findings:
		if str(_finding.get("level", "")) == "error":
			_errors += 1
		else:
			_warnings += 1
		print("%s | %s | %s | %s | %s" % [_finding.get("level", ""), _finding.get("table", ""),
			_finding.get("row", ""), _finding.get("field", ""), _finding.get("message", "")])
	print("SUMMARY errors=%d warnings=%d total=%d" % [_errors, _warnings, _findings.size()])
	quit(0)
