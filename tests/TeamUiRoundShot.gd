extends Control

## 视觉探针：队伍面板圆形头像 + B 面板分类列/9×5 物品栏。

const PANEL_SCENE := preload("res://Assets/Resources/UI/Team/TeamEditPanel.tscn")
const BADGE_SCENE := preload("res://Assets/Resources/UI/Team/RoleBadge.tscn")


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var _background := ColorRect.new()
	_background.color = Color(0.035, 0.045, 0.07)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	var _panel := PANEL_SCENE.instantiate()
	_panel.visible = true
	add_child(_panel)
	var _badge := BADGE_SCENE.instantiate()
	_badge.position = Vector2(12, 64)
	add_child(_badge)
	for _i in range(4):
		await get_tree().process_frame
	await Shot("teamRoundShot")
	_panel.visible = false
	_badge.visible = false
	var _character: Variant = UIMgr.Instance.OpenPopup(&"character")
	for _i in range(5):
		await get_tree().process_frame
	await Shot("characterPanelShot")
	if _character != null:
		_character.call("SelectCategory", "character")
		for _i in range(3):
			await get_tree().process_frame
		await Shot("characterPanelCategoryShot")
	get_tree().quit(0)


func Shot(shotName: String) -> void:
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	_image.save_png("user://%s.png" % shotName)
	print("[SHOT] ", ProjectSettings.globalize_path("user://%s.png" % shotName))
