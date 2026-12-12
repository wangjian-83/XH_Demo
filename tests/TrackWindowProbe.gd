extends SceneTree
## 轨迹编辑窗口：选中点 + Delete/Backspace 删除。
var passCount := 0
var fail := 0


func _initialize() -> void:
	Run()

func Run() -> void:
	var _win = load("res://Addons/RandomMapEditor/BirdTrackWindow.gd").new()
	root.add_child(_win)
	await process_frame
	_win.OpenWith({"mode": "polyline", "points": [[0.0, 0.0], [0.3, 0.2], [0.6, 0.4]]})
	for _i in range(3):
		await process_frame
	Check(_win.call("Points").size() == 3, "初始 3 个点")
	_win.set("selectedIndex", 1)
	var _key := InputEventKey.new()
	_key.keycode = KEY_DELETE
	_key.pressed = true
	_win.call("_input", _key)
	Check(_win.call("Points").size() == 2, "Delete 删掉选中点")
	Check(int(_win.get("selectedIndex")) == 1, "删完选中落到下一个")
	var _back := InputEventKey.new()
	_back.keycode = KEY_BACKSPACE
	_back.pressed = true
	_win.call("_input", _back)
	Check(_win.call("Points").size() == 1, "Backspace 也能删")
	_win.set("selectedIndex", -1)
	_win.call("_input", _key)
	Check(_win.call("Points").size() == 1, "没选中时按键不删")
	print("RESULT: %s (%d/%d)" % ["ALL PASS" if fail == 0 else "FAIL", passCount, passCount + fail])
	quit(0)

func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
	print(("  PASS " if ok else "  FAIL ") + label)
