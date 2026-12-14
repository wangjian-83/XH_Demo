extends SceneTree


func _initialize() -> void:
	var packed = load("res://Assets/Resources/UI/Meta/TalentView.tscn")
	var view = packed.instantiate()
	root.add_child(view)
	view.OnOpen()
	print("activated=", view.ACTIVATED_COUNT, " chosen=", view.chosenState)
	# 已激活档位点其他格子：不应产生待选
	view.OnCellPressed(0, 1)
	print("after click locked row: pending=", view.pendingTier, ".", view.pendingIndex,
		" chosen0=", view.chosenState[0])
	# 模拟未激活档位：清掉第 1 档后重新选择并激活
	view.chosenState[0] = -1
	view.OnCellPressed(0, 1)
	print("after click open row: pending=", view.pendingTier, ".", view.pendingIndex)
	view.OnActivate()
	print("after activate: chosen0=", view.chosenState[0], " pending=", view.pendingTier)
	view.OnCellPressed(0, 2)
	print("after click again: chosen0=", view.chosenState[0], " pending=", view.pendingTier)
	view.free()
	quit(0)
