extends Node

## 背包面板尺寸探针：面板固定尺寸，整体在视口内；描述区有可见高度。

var fail := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	var _previous := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "bagPanelBoundsProbe"
	Kernel.Saves.LoadGame()
	var _view: UIView = UIMgr.Instance.OpenPopup(&"character")
	if _view == null:
		print("[FAIL] 角色面板打开失败")
		Finish(_previous)
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var _board := _view.get("panelBoard") as Panel
	if _board == null:
		print("[FAIL] 找不到面板")
		Finish(_previous)
		return
	var _viewSize := _view.size
	print("viewport=", _viewSize, " board_size=", _board.size, " board_pos=", _board.position)
	var _rect := Rect2(_board.position, _board.size)
	Check(absf(_board.size.x - 520.0) < 1.0 and absf(_board.size.y - 700.0) < 1.0, "面板固定 520×700")
	Check(_rect.position.x >= -0.5 and _rect.position.y >= -0.5, "面板左上角在屏幕内")
	Check(_rect.end.x <= _viewSize.x + 0.5 and _rect.end.y <= _viewSize.y + 0.5, "面板右下角在屏幕内")
	var _hint := _view.find_child("HintScroll", true, false) as ScrollContainer
	Check(_hint != null and _hint.size.y >= 90.0, "描述区高度 ≥ 90（实测 %.0f）" % (_hint.size.y if _hint != null else 0.0))
	var _bag := _view.find_child("BagGrid", true, false) as Control
	var _cells: Array = _view.get("bagCells")
	Check(_bag != null and _cells.size() == DataModelDefine.BAG_SIZE, "背包 %d 格齐全" % DataModelDefine.BAG_SIZE)
	if _bag != null and _cells.size() == DataModelDefine.BAG_SIZE:
		var _last := _cells[_cells.size() - 1] as Control
		Check(_last.position.y + _last.size.y <= _hint.position.y + 0.5,
			"最后一排背包格不压到描述区")
	var _doll := _view.find_child("DollPanel", true, false) as Panel
	Check(_doll != null and _doll.get_global_rect().end.x <= _rect.end.x + 0.5, "装备框在面板内")
	Finish(_previous)


func Check(ok: bool, label: String) -> void:
	if ok:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		fail += 1


func Finish(previous: String) -> void:
	Kernel.Saves.SlotId = previous
	print("RESULT: ", "PASS" if fail == 0 else "FAIL(%d)" % fail)
	get_tree().quit(0 if fail == 0 else 1)
