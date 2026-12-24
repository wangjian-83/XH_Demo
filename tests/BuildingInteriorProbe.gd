extends Node

## 建筑内景占位界面探针：
##   1) UI 模块登记了 buildingInterior 视图；
##   2) WorldView 收到 ROOM_ENTER_REQUESTED → 打开全屏内景界面，payload 的建筑传进去；
##   3) 内景按建筑的 insideNpcs 在屋名单刷卡片：标题=建筑名，副标题「在屋 N 人」，卡片数 = 名单条数，名字优先名单里记的 name，空名单显示「屋里没有人。」；
##   4) 返回按钮 / OnBack 关掉界面。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BuildingInteriorProbe.tscn --quit-after 900

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "Kernel 启动")
		Finish()
		return
	Check(UIMgr.IsLive() and UIMgr.Instance.HasView(&"buildingInterior"),
		"UI 模块登记了 buildingInterior 视图")
	# 用真 WorldView 的进入处理函数（不挂树不加载世界，只验订阅后的处理逻辑）。
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _worldView: Node = _packed.instantiate()
	var _building := {
		"id": "prop_probe", "type": "prop", "variant": "cottage", "name": "茅屋",
		"x": 6, "y": 6,
		"npcs": ["3", "1"],
		"insideNpcs": [
			{"id": "npc_1", "name": "游方道人", "variant": "3"},
			{"id": "npc_2", "name": "行脚商人·老王", "variant": "1"},
		],
	}
	_worldView.call("OnRoomEnterRequested", {
		"scenePath": "RoomDefault", "kind": "scene", "building": _building})
	await get_tree().process_frame
	await get_tree().process_frame
	var _view: Variant = null
	if UIMgr.Instance.IsViewOpen(&"buildingInterior"):
		_view = UIMgr.Instance.GetTopView() if UIMgr.Instance.has_method("GetTopView") else null
	Check(UIMgr.Instance.IsViewOpen(&"buildingInterior"), "ROOM_ENTER_REQUESTED 打开内景界面")
	var _node: Node = _findOpenView()
	if _node != null:
		_view = _node
	if _view == null:
		_worldView.free()
		Finish()
		return
	var _title := _view.get_node_or_null("%Title") as Label
	var _subtitle := _view.get_node_or_null("%Subtitle") as Label
	var _row := _view.get_node_or_null("%NpcRow") as HBoxContainer
	var _empty := _view.get_node_or_null("%EmptyHint") as Label
	Check(_title != null and _title.text == "茅屋", "标题 = 建筑名（%s）" % ("" if _title == null else _title.text))
	Check(_subtitle != null and _subtitle.text == "在屋 2 人",
		"副标题 = 在屋 N 人（%s）" % ("" if _subtitle == null else _subtitle.text))
	Check(_row != null and _row.get_child_count() == 2,
		"按 insideNpcs 刷出 2 张 NPC 卡（%d）" % (0 if _row == null else _row.get_child_count()))
	Check(_empty != null and not _empty.visible, "有在屋 NPC 时隐藏空提示")
	var _names: Array = []
	if _row != null:
		for _raw in _row.get_children():
			var _found := _labelTextOf(_raw as Node)
			if not _found.is_empty():
				_names.append(_found)
	Check(_names.has("游方道人") and _names.has("行脚商人·老王"),
		"卡片名字取在屋名单里记的名字（%s）" % str(_names))
	# 界面开着时有人进屋/出屋：名单跟着事件实时刷新（世界不冻结，AI 照跑）。
	(_building["insideNpcs"] as Array).append({"id": "npc_3", "name": "货郎·王二", "variant": "6"})
	Kernel.Events.Dispatch(Topics.NPC_ENTERED_BUILDING, {
		"npcId": "npc_3", "npcName": "货郎·王二", "buildingId": "prop_probe",
		"buildingCell": [6, 6], "insideCount": 3, "inside": _building["insideNpcs"]})
	await get_tree().process_frame
	Check(_subtitle != null and _subtitle.text == "在屋 3 人",
		"进屋事件后副标题实时刷新（%s）" % ("" if _subtitle == null else _subtitle.text))
	Check(_row != null and _row.get_child_count() == 3,
		"进屋事件后卡片数实时刷新（%d）" % (0 if _row == null else _row.get_child_count()))
	# 别的建筑的消息不串到这栋。
	Kernel.Events.Dispatch(Topics.NPC_ENTERED_BUILDING, {
		"npcId": "npc_4", "npcName": "别人", "buildingId": "prop_other",
		"buildingCell": [99, 99], "insideCount": 1, "inside": [{"id": "npc_4", "name": "别人"}]})
	await get_tree().process_frame
	Check(_row != null and _row.get_child_count() == 3, "别的建筑进屋消息不串到这栋内景")
	(_building["insideNpcs"] as Array).remove_at(2)
	Kernel.Events.Dispatch(Topics.NPC_LEFT_BUILDING, {
		"npcId": "npc_3", "npcName": "货郎·王二", "buildingId": "prop_probe",
		"buildingCell": [6, 6], "insideCount": 2, "inside": _building["insideNpcs"]})
	await get_tree().process_frame
	Check(_subtitle != null and _subtitle.text == "在屋 2 人"
		and _row != null and _row.get_child_count() == 2, "出屋事件后名单实时回落")
	# 再发一条同建筑请求：旧的内景关掉重开，不叠两层。
	_worldView.call("OnRoomEnterRequested", {
		"scenePath": "RoomDefault", "kind": "scene", "building": _building})
	await get_tree().process_frame
	var _openCount := 0
	for _child in UIMgr.Instance.get_tree().root.find_children("*", "Control", true, false):
		if _child is Control and _child.has_method("FillInside"):
			_openCount += 1
	Check(_openCount == 1, "重复进同一建筑不叠第二层内景（%d）" % _openCount)
	# 空名单建筑：显示「屋里没有人。」。
	_worldView.call("OnRoomEnterRequested", {
		"scenePath": "RoomDefault", "kind": "scene",
		"building": {"id": "prop_empty", "type": "prop", "variant": "cottage", "name": "空屋"}})
	await get_tree().process_frame
	var _emptyView := _findOpenView()
	Check(_emptyView != null, "空名单建筑也能打开内景")
	if _emptyView != null:
		var _emptyLabel := _emptyView.get_node_or_null("%EmptyHint") as Label
		var _emptySub := _emptyView.get_node_or_null("%Subtitle") as Label
		var _emptyRow := _emptyView.get_node_or_null("%NpcRow") as HBoxContainer
		Check(_emptyLabel != null and _emptyLabel.visible
			and _emptyLabel.text == "屋里没有人。", "空名单显示「屋里没有人。」")
		Check(_emptySub != null and _emptySub.text == "在屋 0 人", "空名单副标题 0 人")
		Check(_emptyRow != null and _emptyRow.get_child_count() == 0, "空名单不刷卡片")
		# 返回按钮关闭。
		var _back := _emptyView.get_node_or_null("%BackButton") as Button
		Check(_back != null, "有返回按钮")
		if _back != null:
			_back.pressed.emit()
			await get_tree().process_frame
			Check(not UIMgr.Instance.IsViewOpen(&"buildingInterior"), "点返回关闭内景")
	_worldView.free()
	Finish()


# 找当前打开的内景视图节点（按脚本方法认）。
func _findOpenView() -> Node:
	for _child in get_tree().root.find_children("*", "Control", true, false):
		if _child is Control and _child.has_method("FillInside"):
			return _child
	return null


# 取卡片里第一个非空 Label 文本。
func _labelTextOf(node: Node) -> String:
	if node == null:
		return ""
	for _child in node.find_children("*", "Label", true, false):
		var _label := _child as Label
		if _label != null and not _label.text.is_empty():
			return _label.text
	return ""


func Finish() -> void:
	print("PROBE building_interior done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)
