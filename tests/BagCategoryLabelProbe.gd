extends SceneTree

## 背包物品标签探针：左上角显示物品类型，点击详情区显示名称与描述。


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _def := {
		"name": "小血瓶",
		"category": "consumable",
		"categoryName": "普通人",
		"tier": 1,
		"desc": "恢复 60 点生命。",
	}

	var _characterScene: PackedScene = load("res://Assets/Resources/UI/Views/CharacterView.tscn")
	var _view = _characterScene.instantiate()
	root.add_child(_view)
	await process_frame
	var _cell: Button = _view.get_node("Board/BagGrid/BagCell")
	_view.call("SetBagCategory", _cell, _def, 1)
	var _label := _cell.get_node_or_null("Category") as Label
	_ok = _ok and _label != null and str(_label.text) == "消耗品"

	if _view.has_method("ShowItemDetail"):
		_view.call("ShowItemDetail", _def, 1)
		var _hint := _view.get_node_or_null("Board/HintScroll/Hint") as Label
		_ok = _ok and _hint != null
		if _hint != null:
			_ok = _ok and str(_hint.text).contains("小血瓶")
			_ok = _ok and str(_hint.text).contains("消耗品")
			_ok = _ok and str(_hint.text).contains("普通人")
			_ok = _ok and str(_hint.text).contains("恢复 60 点生命")
	else:
		_ok = false

	var _teamScript = load("res://Assets/Scripts/UI/TeamEditPanel.gd")
	var _teamPanel = _teamScript.new()
	var _teamCellScene: PackedScene = load("res://Assets/Resources/UI/Team/TeamItemCell.tscn")
	var _teamCell = _teamCellScene.instantiate()
	_teamPanel.call("SetItemCategory", _teamCell, _def)
	var _teamLabel := _teamCell.get_node_or_null("Category") as Label
	_ok = _ok and _teamLabel != null and str(_teamLabel.text) == "消耗品"

	_teamCell.free()
	_teamPanel.free()
	_view.queue_free()
	print("BAG_CATEGORY_LABEL_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
