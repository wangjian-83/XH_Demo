extends SceneTree

## 设置面板编译/节点自检：场景能加载、新加的触发方式按钮与脚本引用齐全。
func _initialize() -> void:
	var _ok := true
	var _packed = load("res://Assets/Resources/UI/Views/SettingsView.tscn")
	if _packed == null:
		print("[SETTINGS_CHECK] FAIL: 场景加载失败")
		quit(1)
		return
	var _inst = _packed.instantiate()
	_ok = _ok and _inst.has_node("Center/Panel/Margin/VBox/Scroll/Content/DoorButtons/DoorAutoButton")
	_ok = _ok and _inst.has_node("Center/Panel/Margin/VBox/Scroll/Content/DoorButtons/DoorConfirmButton")
	_ok = _ok and _inst.has_node("Center/Panel/Margin/VBox/Scroll/Content/DoorTitle")
	var _script = _inst.get_script()
	_ok = _ok and _script != null and _script.resource_path.ends_with("SettingsView.gd")
	_inst.free()
	print("[SETTINGS_CHECK] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
