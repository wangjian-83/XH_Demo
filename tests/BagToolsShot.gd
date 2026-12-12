extends Control

## 背包整理/互换/选中框截图探针（临时）。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	var _previous := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "bagToolsShot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	var _data = Kernel.GetService("data")
	_data.Board().clear()
	_data.AddItem("小血瓶", 3)
	_data.AddItem("木材", 1)
	_data.AddItem("铁盔", 1)
	_data.AddItem("剑客残片", 1)
	var _view: UIView = UIMgr.Instance.OpenPopup(&"character")
	await get_tree().process_frame
	await get_tree().process_frame
	var _stacks: Array = _view.get("bagViewStacks")
	var _fromIndex := -1
	var _toIndex := -1
	for _i in range(_stacks.size()):
		var _stack: Variant = _stacks[_i]
		if not (_stack is Dictionary) or (_stack as Dictionary).is_empty():
			continue
		var _defId := str((_stack as Dictionary).get("defId", ""))
		if _defId == "小血瓶":
			_fromIndex = _i
		elif _defId == "木材":
			_toIndex = _i
	if _fromIndex >= 0:
		var _cells: Array = _view.get("bagCells")
		var _preview: Control = _view.call("BagDragPreview", _cells[_fromIndex])
		_preview.position = Vector2(420, 300)
		_view.add_child(_preview)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var _prev := get_viewport().get_texture().get_image()
		_prev.save_png("user://bagToolsPreview.png")
		print("[SHOT] ", ProjectSettings.globalize_path("user://bagToolsPreview.png"))
		_preview.queue_free()
		await get_tree().process_frame
	# 分离后提在手上跟鼠标，点格子放置。
	var _potionUid := ""
	for _raw in _data.Board():
		if str((_raw as Dictionary).get("defId", "")) == "小血瓶":
			_potionUid = str((_raw as Dictionary).get("uid", ""))
			break
	if not _potionUid.is_empty():
		var _splitResult: Dictionary = _data.SplitStack(_potionUid, 1, 0)
		_view.call("OnSplitHold", _splitResult)
		_view.set_process(false)
		var _heldPreview: Control = _view.get("heldPreview")
		if _heldPreview != null:
			_heldPreview.position = Vector2(420, 300)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var _heldImg := get_viewport().get_texture().get_image()
		_heldImg.save_png("user://bagToolsHeld.png")
		print("[SHOT] ", ProjectSettings.globalize_path("user://bagToolsHeld.png"))
		_view.call("PlaceHeld", 8)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var _placedImg := get_viewport().get_texture().get_image()
		_placedImg.save_png("user://bagToolsPlaced.png")
		print("[SHOT] ", ProjectSettings.globalize_path("user://bagToolsPlaced.png"))
	if _fromIndex >= 0 and _toIndex >= 0:
		var _moved: Dictionary = _stacks[_fromIndex]
		_view.call("BagDrop", Vector2.ZERO, {
			"uid": str(_moved.get("uid", "")),
			"defId": "小血瓶",
			"fromSlot": int(_moved.get("slot", -1)),
		}, _toIndex)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _first := get_viewport().get_texture().get_image()
	_first.save_png("user://bagToolsSwap.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://bagToolsSwap.png"))
	var _sortButton := _view.find_child("BagSort", true, false) as Button
	if _sortButton != null:
		_sortButton.emit_signal("pressed")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _second := get_viewport().get_texture().get_image()
	_second.save_png("user://bagToolsSorted.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://bagToolsSorted.png"))
	UIMgr.Instance.CloseAll()
	Kernel.Saves.SlotId = _previous
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/bagToolsShot.json"))
	get_tree().quit(0)
