extends SceneTree

var panel: Control

const PANEL := preload("res://Addons/EventEditor/EventEditorPanel.gd")


func _initialize() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1400, 800)
	var _host := Control.new()
	_host.size = Vector2(1400, 800)
	root.add_child(_host)
	panel = PANEL.new()
	panel.size = Vector2(1400, 800)
	_host.add_child(panel)
	Run.call_deferred()


func Collect(node: Node, labels: Array, edits: Array) -> void:
	for _child in node.get_children():
		if _child is Label:
			labels.append(str(_child.text))
		elif _child is LineEdit:
			edits.append(str(_child.text))
		Collect(_child, labels, edits)


func Run() -> void:
	create_timer(20.0).timeout.connect(func() -> void:
		print("WATCHDOG")
		quit(1))
	for _i in range(8):
		await process_frame
	var _data: Dictionary = panel.get("_data")
	panel.call("SelectKey", "trigger", "t1")
	await process_frame
	var _labels: Array = []
	var _edits: Array = []
	Collect(panel.get("propsBox"), _labels, _edits)
	print("trigger labels=", _labels)
	print("trigger line edits=", _edits)
	panel.call("OnApplyNode")
	await process_frame
	print("after apply id=", _data["EditorTriggers"]["t1"].get("Id"), " name=", _data["EditorTriggers"]["t1"].get("Name"))

	panel.call("SelectKey", "dialogue", "n1")
	await process_frame
	_labels.clear()
	_edits.clear()
	Collect(panel.get("propsBox"), _labels, _edits)
	print("dialogue has id label=", _labels.has("n1"), " line edits=", _edits)
	panel.call("OnApplyNode")
	await process_frame
	print("dialogue after apply id=", _data["Nodes"]["n1"].get("Id"), " options=", (_data["Nodes"]["n1"]["Options"] as Array).size())
	quit()
