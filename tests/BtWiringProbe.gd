extends SceneTree

## 行为树连线锁（2026-11-17 用户定案：父节点只由画布连线决定，侧栏不给下拉）。
##
## 锁两件事：
##   1. 侧栏没有「父节点」下拉（field_parent 必须找不到）；
##   2. 真的能用鼠标在画布上拖出一条连线：从父节点右端口按下 → 拖到子节点左端口松开，
##      边落到 _edges 里，且 ParentOf 读到的就是它。
## 第 2 条是父节点唯一的设置入口，坏了整张树就没法长——必须每次都能跑通。
## 运行：Godot_v4.5.2-stable_win64.exe --path . --script res://tests/BtWiringProbe.gd（要真窗口）

const PAGE_SCRIPT := preload("res://Addons/AiGraph/AiGraphPanel.gd")

var page: Control = null
var passCount := 0
var fail := 0


func _initialize() -> void:
	page = PAGE_SCRIPT.new() as Control
	root.add_child(page)
	page.size = Vector2(1500, 950)
	Run()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
		print("  FAIL %s" % label)


func Btn(pos: Vector2, pressed: bool) -> void:
	var _ev := InputEventMouseButton.new()
	_ev.button_index = MOUSE_BUTTON_LEFT
	_ev.pressed = pressed
	_ev.position = pos
	_ev.global_position = pos
	root.push_input(_ev)


func Move(pos: Vector2) -> void:
	var _ev := InputEventMouseMotion.new()
	_ev.position = pos
	_ev.global_position = pos
	_ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(_ev)


func Run() -> void:
	await process_frame
	page.call("OnNewBt")
	for _i in range(4):
		await process_frame
	var _condId: String = str(page.call("DebugAddNode", "condition"))
	for _i in range(4):
		await process_frame

	Check(page.call("DebugField", "fieldParent") == null,
		"侧栏没有「父节点」下拉（父子关系只认画布连线）")

	var _graph := page.get("graph") as GraphEdit
	var _gns: Array = []
	for _child in _graph.get_children():
		if _child is GraphNode:
			_gns.append(_child)
	Check(_gns.size() == 2, "画布上有根节点和新加的条件（%d）" % _gns.size())
	if _gns.size() < 2:
		Finish()
		return
	var _n0 := _gns[0] as GraphNode
	var _n1 := _gns[1] as GraphNode
	# 端口在卡片左右边缘中点：右端口出、左端口进。
	var _p0: Vector2 = _n0.get_global_position() \
		+ _n0.get_global_transform().basis_xform(_n0.get_output_port_position(0))
	var _p1: Vector2 = _n1.get_global_position() \
		+ _n1.get_global_transform().basis_xform(_n1.get_input_port_position(0))
	Btn(_p0, true)
	for _i in range(10):
		Move(_p0.lerp(_p1, float(_i + 1) / 10.0))
	Btn(_p1, false)
	for _i in range(4):
		await process_frame

	var _parentOk := false
	for _edge in page.get("edges"):
		if str((_edge as Dictionary).get("from", "")) == "root" \
				and str((_edge as Dictionary).get("to", "")) == _condId:
			_parentOk = true
	Check(_parentOk, "从端口拖到卡片就接上了父子连线")
	Check(str(page.call("ParentOf", _condId)) == "root", "侧栏读到的父节点就是这条连线")
	Finish()


func Finish() -> void:
	print("RESULT: %s (%d/%d)" % ["ALL PASS" if fail == 0 else "FAIL", passCount, passCount + fail])
	quit(0 if fail == 0 else 1)
