extends SceneTree

# 增量脚本与场景无头编译门禁：在完整 Autoload 上下文下校验指定 res:// 资源可无错编译装载 .


func _initialize() -> void:
	var _args := OS.get_cmdline_user_args()
	var _targets: Array[String] = []
	for _raw in _args:
		var _item := str(_raw).strip_edges()
		if _item.begins_with("res://") and (_item.ends_with(".gd") or _item.ends_with(".tscn")):
			_targets.append(_item)
	if _targets.is_empty():
		print("[VERIFY_SUMMARY] checked=0 failed=0")
		quit(0)
		return
	var _failed := 0
	for _path in _targets:
		if not ResourceLoader.exists(_path):
			printerr("[VERIFY_ASSET] FAIL missing resource: " + _path)
			_failed += 1
			continue
		var _res := ResourceLoader.load(_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if _res == null:
			printerr("[VERIFY_ASSET] FAIL load returned null: " + _path)
			_failed += 1
			continue
		if _path.ends_with(".gd"):
			if not (_res is GDScript) or not (_res as GDScript).can_instantiate():
				printerr("[VERIFY_ASSET] FAIL script compile failed: " + _path)
				_failed += 1
				continue
		elif _path.ends_with(".tscn"):
			if not (_res is PackedScene) or not (_res as PackedScene).can_instantiate():
				printerr("[VERIFY_ASSET] FAIL scene instantiate check failed: " + _path)
				_failed += 1
				continue
		print("[VERIFY_ASSET] PASS " + _path)
	print("[VERIFY_SUMMARY] checked=%d failed=%d" % [_targets.size(), _failed])
	quit(0 if _failed == 0 else 1)
