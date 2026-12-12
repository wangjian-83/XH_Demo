extends Control

## 分离物品对话框截图探针。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var _view: UIView = UIMgr.Instance.OpenPopup(&"character")
	await get_tree().process_frame
	await get_tree().process_frame
	var _stacks: Array = _view.get("bagViewStacks")
	for _raw in _stacks:
		if not (_raw is Dictionary):
			continue
		var _stack := _raw as Dictionary
		if _stack.is_empty() or int(_stack.get("qty", 1)) <= 1:
			continue
		UIMgr.Instance.OpenPopup(&"splitItem", {
			"uid": str(_stack.get("uid", "")),
			"maxQty": int(_stack.get("qty", 1)) - 1,
			"bag": 0,
		}, false)
		break
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _path := "user://itemSplitDialog.png"
	_image.save_png(_path)
	print("[SHOT] ", ProjectSettings.globalize_path(_path))
	get_tree().quit(0)
