extends Node

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _page: Control = PAGE_SCRIPT.new()
	add_child(_page)
	await get_tree().process_frame
	var _ok: bool = _page.call("DebugSelectTable", "items")
	var _ids: Array = _page.call("DebugRowIds")
	if not _ok or _ids.is_empty():
		print("ITEM_EDITOR select_failed")
		get_tree().quit(1)
		return
	_page.call("DebugSelectRow", str(_ids[0]))
	await get_tree().process_frame
	var _controls: Dictionary = _page.get("fieldControls")
	var _hasType: bool = _controls.has("battleItemType")
	var _rangeBefore: bool = _controls.has("battleRange")
	var _row: Dictionary = _page.call("CurrentRow")
	_page.call("SetFieldValue", _row, "battleItemType", "weapon")
	await get_tree().process_frame
	await get_tree().process_frame
	_controls = _page.get("fieldControls")
	var _rangeAfter: bool = _controls.has("battleRange")
	var _shapeAfter: bool = _controls.has("battleShape")
	_page.call("SetFieldValue", _row, "battleItemType", "medicine")
	await get_tree().process_frame
	await get_tree().process_frame
	_controls = _page.get("fieldControls")
	var _healAfter: bool = _controls.has("battleHeal")
	var _rangeMedicine: bool = _controls.has("battleRange")
	print("ITEM_EDITOR type=%s range_before=%s range_after=%s shape=%s heal=%s range_medicine=%s" % [
		str(_hasType), str(_rangeBefore), str(_rangeAfter), str(_shapeAfter), str(_healAfter), str(_rangeMedicine)])
	get_tree().quit(0 if _hasType and not _rangeBefore and _rangeAfter and _shapeAfter and _healAfter and not _rangeMedicine else 1)
