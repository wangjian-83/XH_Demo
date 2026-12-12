extends Node

## 轨迹预设编辑器的数据层验收：格坐标、默认起终点（视野外 N 格）、每段弯曲、平滑、
## 以及运行时把一条手画路线换回世界坐标。窗口本身是 UI，headless 只验脚本能不能加载。
##
## 用法：Godot --headless --path . res://tests/PathEditorProbe.tscn

const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")
const PATH_ROUTE := preload("res://Addons/AiGraph/PathRoute.gd")
const PATH_WINDOW := preload("res://Addons/AiGraph/PathPresetWindow.gd")

## 下拉按存储值找下标（不能按位置猜，词表顺序会变）。
func PickerIndexOf(picker: OptionButton, value: String) -> int:
	if picker == null:
		return -1
	for _i in range(picker.item_count):
		if str(picker.get_item_metadata(_i)) == value:
			return _i
	return -1

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	CheckScriptsLoad()
	CheckCellRoundtrip()
	CheckDefaultRoute()
	CheckBends()
	CheckSmoothKeepsEnds()
	CheckSpecRoutes()
	CheckRuntimeAnchor()
	CheckWindowBuilds()
	CheckRecordLayer()
	CheckPanelWiring()
	CheckPathNodeGating()
	CheckStructuredEditing()
	CheckFullFlow()
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## 三个脚本都要能被加载/解析（窗口脚本只在编辑器里跑，但语法错了这里就能抓到）。
func CheckScriptsLoad() -> void:
	Check(PATH_TASK != null, "aTaskScript", "path_task.gd 加载失败")
	Check(PATH_ROUTE != null, "bRouteScript", "path_route.gd 加载失败")
	Check(PATH_WINDOW != null, "cWindowScript", "PathPresetWindow.gd 加载失败")


## 格 <-> 世界 来回换必须回到原值；(1,0) 一格正好是 (88,44)。
func CheckCellRoundtrip() -> void:
	var _one := PATH_TASK.CellToWorld(Vector2(1, 0))
	Check(_one.distance_to(Vector2(88, 44)) < 0.01, "dOneCellStep",
		"一格 = %s（应为 (88,44)）" % str(_one))
	var _probe := Vector2(3.25, -1.75)
	var _back := PATH_TASK.WorldToCell(PATH_TASK.CellToWorld(_probe))
	Check(_back.distance_to(_probe) < 0.0001, "eCellRoundtrip",
		"%s -> %s" % [str(_probe), str(_back)])


## 默认起终点：视野左右两侧之外 margin 格，y 在中线。
func CheckDefaultRoute() -> void:
	var _view := Vector2(1920, 1080)
	var _zoom := 0.5
	var _margin := 2.0
	var _route: Dictionary = PATH_ROUTE.DefaultRoute(_view, _zoom, _margin)
	var _points: Array = _route["points"]
	Check(_points.size() == 2, "fDefaultTwoPoints", str(_points.size()))
	var _a: Vector2 = PATH_TASK.CellToWorld(Vector2(_points[0][0], _points[0][1]))
	var _b: Vector2 = PATH_TASK.CellToWorld(Vector2(_points[1][0], _points[1][1]))
	var _worldW := _view.x / _zoom
	var _want := _worldW * 0.5 + _margin * PATH_TASK.CELL_STEP
	Check(absf(-_a.x - _want) < 1.0, "gDefaultLeftMargin",
		"左端 %.1f（应 %.1f）" % [-_a.x, _want])
	Check(absf(_b.x - _want) < 1.0, "hDefaultRightMargin",
		"右端 %.1f（应 %.1f）" % [_b.x, _want])
	Check(absf(_a.y) < 0.5 and absf(_b.y) < 0.5, "iDefaultCenterLine",
		"y = %.1f / %.1f" % [_a.y, _b.y])
	Check(str(_route["anchor"]) == "view", "jDefaultAnchor", str(_route["anchor"]))


## 每段弯曲：bend 0 不出弧，bend 1 真的鼓出去，且点列首尾不动。
func CheckBends() -> void:
	var _raw := PackedVector2Array([Vector2(0, 0), Vector2(1000, 0), Vector2(2000, 0)])
	var _flat: PackedVector2Array = PATH_TASK.ApplyBends(_raw, [0.0, 0.0])
	var _bulged: PackedVector2Array = PATH_TASK.ApplyBends(_raw, [1.0, -1.0])
	Check(_flat.size() == 3, "kBendsFlatPoints", str(_flat.size()))
	Check(_flat[1].distance_to(_raw[1]) < 0.01, "lBendsFlatUnchanged", str(_flat[1]))
	var _maxOff := 0.0
	for _pt in _bulged:
		_maxOff = maxf(_maxOff, absf(_pt.y))
	Check(_maxOff > 200.0, "mBendsBulge", "最大横向 %.1f" % _maxOff)
	Check(_bulged[0].distance_to(_raw[0]) < 0.01, "nBendsKeepsStart", str(_bulged[0]))
	Check(_bulged[_bulged.size() - 1].distance_to(_raw[2]) < 0.01, "oBendsKeepsEnd",
		str(_bulged[_bulged.size() - 1]))


## 平滑：端点必须保留，点列比控制点多。
func CheckSmoothKeepsEnds() -> void:
	var _points := [[-10.0, 0.0], [0.0, -2.0], [10.0, 0.0]]
	var _pts: PackedVector2Array = PATH_TASK.RoutePoints(_points, [0.5, -0.5], 0.8)
	Check(_pts.size() > 20, "pSmoothDense", str(_pts.size()))
	var _first := PATH_TASK.CellToWorld(Vector2(-10, 0))
	var _last := PATH_TASK.CellToWorld(Vector2(10, 0))
	Check(_pts[0].distance_to(_first) < 0.01, "qSmoothKeepsStart",
		"起点偏 %.2f" % _pts[0].distance_to(_first))
	Check(_pts[_pts.size() - 1].distance_to(_last) < 0.01, "rSmoothKeepsEnd",
		"终点偏 %.2f" % _pts[_pts.size() - 1].distance_to(_last))


## 动作里带 routes 时，parse_spec 必须认出手画路线，并能从多条里抽一条。
func CheckSpecRoutes() -> void:
	var _spec: Dictionary = PATH_TASK.ParseSpec({
		"action": "path", "pick": "random",
		"routes": [
			{"anchor": "view", "smooth": 0.6, "points": [[-10, 0], [0, -2], [10, 0]],
				"bends": [0.4, -0.4]},
			{"anchor": "view", "smooth": 0.2, "points": [[-8, 1], [8, 1]], "bends": [0.0]},
		],
	})
	Check(str(_spec["source"]) == PATH_TASK.SOURCE_PRESET, "sSpecPreset", str(_spec["source"]))
	Check(str(_spec.get("anchor", "")) == "view", "tSpecAnchor", str(_spec.get("anchor", "")))
	Check((_spec.get("points", []) as Array).size() >= 2, "uSpecPoints",
		str((_spec.get("points", []) as Array).size()))
	var _pickedOk := true
	for _i in range(20):
		var _again: Dictionary = PATH_TASK.ParseSpec({
			"action": "path",
			"routes": [
				{"anchor": "view", "points": [[-10, 0], [10, 0]], "bends": [0.0]},
				{"anchor": "view", "points": [[-8, 1], [8, 1]], "bends": [0.0]},
			],
		})
		if (_again.get("points", []) as Array).is_empty():
			_pickedOk = false
	Check(_pickedOk, "vSpecRandomPickAlwaysValid", "抽到空路线")


## 运行时锚定：把同一份路线放到不同的视野中心，世界坐标要整体平移同样的量。
func CheckRuntimeAnchor() -> void:
	var _route := {"points": [[-10.0, 0.0], [10.0, 0.0]], "bends": [0.3]}
	var _c1 := Vector2(5000, 3000)
	var _c2 := Vector2(5300, 3200)
	var _p1: PackedVector2Array = PATH_TASK.RoutePoints(_route["points"], _route["bends"], 0.0, _c1)
	var _p2: PackedVector2Array = PATH_TASK.RoutePoints(_route["points"], _route["bends"], 0.0, _c2)
	Check(_p1.size() >= 2 and _p2.size() == _p1.size(), "wAnchorSameShape",
		"%d vs %d" % [_p1.size(), _p2.size()])
	var _shift := _c2 - _c1
	var _worst := 0.0
	for _i in range(mini(_p1.size(), _p2.size())):
		_worst = maxf(_worst, (_p2[_i] - _p1[_i]).distance_to(_shift))
	Check(_worst < 0.01, "xAnchorTranslates", "最大偏差 %.3f" % _worst)
	# 编辑器画布传的是 Vector2，运行时传的是 [x,y]；两种都要认。
	var _vecPts: PackedVector2Array = PATH_TASK.RoutePoints(
		[Vector2(-10, 0), Vector2(10, 0)], [], 0.0, _c1)
	Check(_vecPts.size() >= 2, "x2VectorPointsAccepted", str(_vecPts.size()))
	# 起点在视野左边界外两格：-视图半宽 - 2 格
	var _viewHalf := (1920.0 / 0.5) * 0.5
	var _edge := PATH_TASK.WorldToCell(Vector2(-_viewHalf, 0.0))
	var _first := PATH_TASK.CellToWorld(_edge)
	Check(absf(_first.x + _viewHalf) < 0.5, "yAnchorEdgeX", "%.1f" % _first.x)


## 窗口本身冒烟：能建起来、画布能吃进一条路线、默认两点。
## 真正点鼠标只能在编辑器里做，这里保证脚本一打开不会炸。
func CheckWindowBuilds() -> void:
	var _window = PATH_WINDOW.new()
	add_child(_window)
	var _canvas = _window.get("canvas")
	Check(_canvas != null, "zWindowCanvas", "窗口没建出画布")
	if _canvas != null:
		var _route: Dictionary = PATH_ROUTE.DefaultRoute(Vector2(1920, 1080), 0.5, 2.0)
		_canvas.call("LoadRoute", _route, Vector2(1920, 1080), 0.5)
		Check((_canvas.get("points") as Array).size() == 2, "aaWindowRouteLoaded",
			"画布点数 %d" % (_canvas.get("points") as Array).size())
		Check(int(_canvas.get("selectedPoint")) == -1, "abWindowNoStaleSelection",
			str(_canvas.get("selectedPoint")))
		# 画布的增点 / 选中 / 删除 / 平滑：直接调交互函数，等价于右键、点选、按钮。
		_canvas.size = Vector2(800, 600)
		_window.set("routes", [_route])
		_canvas.call("AddPointAt", Vector2(400.0, 200.0))
		var _grown: Array = _canvas.get("points")
		Check(_grown.size() == 3, "ab2CanvasAddPoint", str(_grown.size()))
		Check(int(_canvas.get("selectedPoint")) >= 0, "ab3CanvasSelectsNew",
			str(_canvas.get("selectedPoint")))
		_canvas.call("DeleteSelectedPoint")
		Check((_canvas.get("points") as Array).size() == 2, "ab4CanvasDeletePoint",
			str((_canvas.get("points") as Array).size()))
		_window.call("OnSmoothPressed")
		Check(absf(float(_canvas.get("smooth")) - 0.8) < 0.01, "ab5CanvasSmooth",
			str(_canvas.get("smooth")))
		# 保存路径：产出的 records 里 points 必须是 [x, y] 数组（JSON 化之后运行时才读得懂）。
		var _box := {"data": {}}
		_window.connect("Applied", func(_data: Dictionary) -> void:
			_box["data"] = _data)
		_window.set("routes", [_route])
		_window.set("Records", [{"name": "记录 1", "view": Vector2(1920, 1080),
			"zoom": 0.5, "margin": 2.0, "pick": "random", "routes": [_route]}])
		_window.call("OnApply")
		var _data: Dictionary = _box["data"]
		var _recs: Array = _data.get("records", [])
		var _ok: bool = _recs.size() == 1 and int(_data.get("active", -1)) == 0
		if _ok:
			var _rec: Dictionary = _recs[0]
			var _pts: Array = (_rec["routes"] as Array)[0]["points"]
			_ok = _pts.size() == 2 and _pts[0] is Array and (_pts[0] as Array).size() == 2
		Check(_ok, "acWindowSerializesPoints", str(_data))
	_window.queue_free()


## 记录层（用户 11-03：原来只能做一条）：老数据合成一条、新建 N 条、
## 下拉浏览切换、删除下限、写回载荷带 records + active。
func CheckRecordLayer() -> void:
	var _window = PATH_WINDOW.new()
	add_child(_window)
	# 老数据（顶层 routes，没有 records）：打开时自动合成一条记录，路线不丢。
	# props 形状和 BT Action 节点一致：props 本身就是 action == "path" 的动作。
	_window.call("OpenFor", {
		"action": "path",
		"view": [1600, 900], "zoom": 0.4, "margin": 1.0,
		"routes": [{"anchor": "view", "smooth": 0.0,
			"points": [[-5.0, 0.0], [5.0, 0.0]], "bends": [0.0]}],
	})
	Check((_window.get("records") as Array).size() == 1, "caOldDataOneRecord",
		str((_window.get("records") as Array).size()))
	Check((_window.get("routes") as Array).size() == 1, "cbOldDataRoutesLoaded", "")
	# 新建两条：共 3 条，当前在第 3 条，名字自动编号，默认路线两点，沿用当前视野参数。
	_window.call("OnAddRecord")
	_window.call("OnAddRecord")
	Check((_window.get("records") as Array).size() == 3, "ccAddRecord", "")
	Check(int(_window.get("record")) == 2, "cdAddRecordSelectsNew",
		str(_window.get("record")))
	var _cur: Dictionary = (_window.get("records") as Array)[2]
	Check(str(_cur.get("name", "")) == "记录 3", "ceRecordNameNumbered",
		str(_cur.get("name", "")))
	var _newRoute: Dictionary = (_cur.get("routes", []) as Array)[0]
	Check((_newRoute.get("points", []) as Array).size() == 2, "cfNewRecordDefaultRoute",
		str(_newRoute))
	Check(VecClose(_cur.get("view", Vector2.ZERO), Vector2(1600, 900)),
		"cgRecordInheritsView", str(_cur.get("view", "")))
	# 切回第 1 条（浏览以往记录）：路线、视野参数跟着整套装载。
	_window.call("OnRecordSelected", 0)
	Check(int(_window.get("record")) == 0, "chSwitchRecord", str(_window.get("record")))
	Check((_window.get("routes") as Array).size() == 1, "ciSwitchLoadsRoutes", "")
	var _viewW: SpinBox = _window.get("viewW")
	Check(_viewW != null and absf(_viewW.value - 1600.0) < 0.01, "cjSwitchLoadsView",
		str(_viewW.value if _viewW != null else -1.0))
	# 删除：一直删到只剩一条就拒绝（下限保护）。
	_window.call("OnRemoveRecord")
	_window.call("OnRemoveRecord")
	_window.call("OnRemoveRecord")
	Check((_window.get("records") as Array).size() == 1, "ckRemoveRecordFloor",
		str((_window.get("records") as Array).size()))
	# 保存：载荷带全部记录 + 生效下标；记录字段齐全，points 是 [x, y]。
	var _box := {"data": {}}
	_window.connect("Applied", func(_data: Dictionary) -> void:
		_box["data"] = _data)
	_window.call("OnApply")
	var _data: Dictionary = _box["data"]
	var _recs: Array = _data.get("records", [])
	Check(_recs.size() == 1 and int(_data.get("active", -1)) == 0, "clApplyPayloadShape",
		str(_data))
	if not _recs.is_empty():
		var _rec0: Dictionary = _recs[0]
		Check(_rec0.has("name") and _rec0.get("view") is Array and _rec0.has("routes"),
			"cmApplyRecordFields", str(_rec0.keys()))
	_window.queue_free()


func VecClose(value: Variant, want: Vector2) -> bool:
	if value is Vector2:
		return (value as Vector2).distance_to(want) < 0.01
	if value is Array and (value as Array).size() >= 2:
		var _pair: Array = value
		return Vector2(float(_pair[0]), float(_pair[1])).distance_to(want) < 0.01
	return false


## 面板接线冒烟：AiGraph 面板要能建起来，并且“轨迹预设…”按钮只在侧栏、默认隐藏。
## 轨迹预设不是公共功能：顶栏没有这个按钮，它只属于 Path（轨迹预设）节点。
func CheckPanelWiring() -> void:
	var _script: Script = load("res://Addons/AiGraph/AiGraphPanel.gd")
	var _panel = _script.new() if _script != null else null
	Check(_panel != null, "adPanelBuilds", "AiGraphPanel.gd 加载失败")
	if _panel == null:
		return
	add_child(_panel)
	var _found := 0
	var _visibleCount := 0
	for _node in _panel.find_children("*", "Button", true, false):
		var _button := _node as Button
		if str(_button.text) == "轨迹编辑面板…":
			_found += 1
			if _button.visible:
				_visibleCount += 1
	Check(_found == 1, "aePanelHasPathButton",
		"轨迹编辑面板按钮出现 %d 次（应只在侧栏一次，顶栏公共按钮已删）" % _found)
	Check(_visibleCount == 0, "ae2PathButtonHiddenByDefault",
		"没选中 Path 节点时按钮应隐藏，出现 %d 个可见的" % _visibleCount)
	var _titleOk := false
	for _node in _panel.find_children("*", "Label", true, false):
		if str((_node as Label).text).contains("四页签"):
			_titleOk = true
	Check(_titleOk, "afPanelTitleMarker", "标题里没有版本标记，说明还是旧面板脚本")
	_panel.queue_free()


## 轨迹预设面板是「动作：轨迹」叶子的专属功能：
## 动作选成别的就不出现按钮，选成「轨迹（画飞行路线）」按钮就出现，节点属性就是那条 path 动作。
func CheckPathNodeGating() -> void:
	var _script: Script = load("res://Addons/AiGraph/AiGraphPanel.gd")
	if _script == null:
		return
	var _panel = _script.new()
	add_child(_panel)
	_panel.call("DebugSetUnit", "bird")
	_panel.call("OnNewBt")
	var _actions: Array = _panel.DebugActions()
	var _landIndex := _actions.find("land")
	var _pathIndex := _actions.find("path")
	Check(_landIndex >= 0 and _pathIndex >= 0, "baBtVocabHasLandAndPath",
		"land=%d path=%d，词表 %d 项" % [_landIndex, _pathIndex, _actions.size()])
	var _actId: String = str(_panel.DebugAddNode("action"))
	var _pathButton: Button = _panel.get("pathButton")
	# 普通动作（降落）：按钮不出现。
	_panel.call("OnBtActionChanged", _landIndex)
	Check(_pathButton != null and not _pathButton.visible, "bcPlainActionNoPathButton",
		"动作不是轨迹时不应出现轨迹面板按钮")
	# 换成「轨迹」：按钮出现，属性就是动作本身。
	_panel.call("OnBtActionChanged", _pathIndex)
	Check(_pathButton != null and _pathButton.visible, "bdPathActionShowsButton",
		"动作选成轨迹时侧栏应有轨迹面板按钮")
	var _nodes: Dictionary = _panel.get("nodes")
	var _props: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_props.get("action", "")) == "path", "bePathActionProps", str(_props.keys()))
	Check(bool(_panel.call("IsPathActionNode", _actId)), "bgPathActionRecognized",
		"应被认成轨迹动作节点")
	Check(not bool(_panel.call("IsPathActionNode", "root")), "bhStructureNodeNotPath",
		"结构节点不应被认成轨迹动作节点")
	_panel.queue_free()


## 类型下拉即时转换 + 属性下拉直选：
## 切类型属性立刻跟着变；动作/条件用下拉换，不手写 JSON 对接。
func CheckStructuredEditing() -> void:
	var _script: Script = load("res://Addons/AiGraph/AiGraphPanel.gd")
	if _script == null:
		return
	var _panel = _script.new()
	add_child(_panel)
	_panel.call("DebugSetUnit", "bird")
	_panel.call("OnNewBt")
	var _actId := str(_panel.DebugAddNode("action"))
	var _actionPicker: OptionButton = _panel.get("btActionPicker")
	var _pathButton: Button = _panel.get("pathButton")
	Check(_actionPicker != null and _actionPicker.visible, "aqStructuredControlsExist",
		"动作叶子没建出动作下拉")
	# 动作下拉换成「轨迹」：节点属性就是那条 path 动作，轨迹按钮跟着出现。
	var _kinds: Array = _panel.DebugActions()
	var _pathIndex := _kinds.find("path")
	Check(_pathIndex >= 0, "arActionVocabHasPath", "词表里没有 path")
	_panel.call("OnBtActionChanged", _pathIndex)
	var _nodes: Dictionary = _panel.get("nodes")
	var _props: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_props.get("action", "")) == "path", "atActionChangedToPath", str(_props.keys()))
	Check(_pathButton != null and _pathButton.visible, "auActionPathShowsButton",
		"选成轨迹后轨迹面板按钮应跟着出现")
	Check(_panel.DebugField("fieldPick") is OptionButton, "avParamsFollowAction",
		"参数区没按参数表重建（fieldPick 不是下拉）")
	var _graph: GraphEdit = _panel.get("graph")
	var _title := ""
	var _summary := ""
	for _child in _graph.get_children():
		if _child is GraphNode and str(_child.get_meta("aiId", "")) == _actId:
			_title = (_child as GraphNode).title
			if (_child as GraphNode).get_child_count() > 0:
				_summary = ((_child as GraphNode).get_child(0) as Label).text
	# 画布标题是节点类型，摘要里才是具体动作（中文口径）。
	Check(_title.contains("动作"), "awCanvasTitleFollowsType", _title)
	Check(_summary.contains("轨迹"), "aw2CanvasSummaryFollowsAction", _summary)
	# 画条路线，再换成别的动作、换回来：路线不丢（同一动作重复选择保留已调参数）。
	_panel.call("OnPathPresetApplied", {
		"records": [{"name": "记录 1", "view": [1920.0, 1080.0], "zoom": 0.5,
			"margin": 2.0, "pick": "random",
			"routes": [{"anchor": "view", "smooth": 0.0,
				"points": [[-10.0, 0.0], [10.0, 0.0]], "bends": [0.0]}]}],
		"active": 0})
	_nodes = _panel.get("nodes")
	_props = (_nodes[_actId] as Dictionary).get("props", {})
	Check((_props.get("routes", []) as Array).size() == 1, "axRoutesWritten", str(_props.keys()))
	Check((_props.get("records", []) as Array).size() == 1 and int(_props.get("record", -1)) == 0,
		"ax2RecordsWritten", str(_props.keys()))
	var _landIndex := _kinds.find("land")
	_panel.call("OnBtActionChanged", _landIndex)
	_panel.call("OnBtActionChanged", _pathIndex)
	Check(absf(float(_props.get("zoom", 0.0)) - 0.5) < 0.001, "ayViewKeptOnReselect",
		str(_props.get("zoom", "missing")))
	# 同一动作重复选择不抹掉已调参数（参数存在节点属性里，没有未应用的 JSON 缓冲）。
	var _cruiseIndex := _kinds.find("cruise")
	_panel.call("OnBtActionChanged", _cruiseIndex)
	_nodes = _panel.get("nodes")
	_props = (_nodes[_actId] as Dictionary)
	(_props["props"] as Dictionary)["to"] = "randomLeg"
	_panel.call("OnBtActionChanged", _cruiseIndex)
	_props = (_panel.get("nodes")[_actId] as Dictionary).get("props", {})
	Check(str(_props.get("to", "")) == "randomLeg", "azSameActionKeepsParams", str(_props))
	# —— 类型下拉即时转换：动作 → 条件 ——
	var _typePicker: OptionButton = _panel.get("nodeTypePicker")
	var _typeValues: Array = _panel.get("typeValues")
	var _condIndex := _typeValues.find("condition")
	Check(_typePicker != null and _condIndex >= 0, "ba2TypePickerHasCondition",
		str(_typeValues))
	_panel.set("selectedId", _actId)
	_panel.call("LoadNodeIntoSidebar", _actId)
	_typePicker.select(_condIndex)
	_panel.call("OnNodeTypeChanged", _condIndex)
	_nodes = _panel.get("nodes")
	Check(str((_nodes[_actId] as Dictionary).get("type", "")) == "condition", "bb2TypeToCondition",
		str((_nodes[_actId] as Dictionary).get("type", "")))
	Check(str((_nodes[_actId]["props"] as Dictionary).get("check", "")) == "always",
		"bc2TypeSwitchResetsProps", str(_nodes[_actId]["props"]))
	Check(_pathButton != null and not _pathButton.visible, "bd2ConditionHidesPathButton", "")
	# —— 条件下拉：换 check，带数值的条件预填默认值 ——
	var _whenPicker: OptionButton = _panel.get("whenPicker")
	Check(_whenPicker != null and _whenPicker.visible, "be2WhenPickerVisibleOnCondition", "")
	var _alwaysIndex := PickerIndexOf(_whenPicker, "always")
	_whenPicker.select(_alwaysIndex)
	_whenPicker.item_selected.emit(_alwaysIndex)
	Check(_panel.DebugField("fieldValue") == null, "bf2ValueHiddenForAlways", "")
	var _nearIndex := PickerIndexOf(_whenPicker, "enemyNear")
	_whenPicker.select(_nearIndex)
	_whenPicker.item_selected.emit(_nearIndex)
	_nodes = _panel.get("nodes")
	var _condProps: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_condProps.get("check", "")) == "enemyNear" and int(_condProps.get("value", -1)) == 14,
		"bg2WhenDefaultValue", str(_condProps))
	var _whenValue := _panel.DebugField("fieldValue") as SpinBox
	Check(_whenValue != null and _whenValue.editable, "bh2ValueEditable", "")
	if _whenValue != null:
		_whenValue.value = 20.0
	_condProps = (_panel.get("nodes")[_actId] as Dictionary).get("props", {})
	Check(int(_condProps.get("value", -1)) == 20, "bi2WhenValueWritten", str(_condProps))
	var _condSummary := ""
	for _child in (_panel.get("graph") as GraphEdit).get_children():
		if _child is GraphNode and str(_child.get_meta("aiId", "")) == _actId:
			_condSummary = ((_child as GraphNode).get_child(0) as Label).text
	# 图上摘要走中文标签（下拉字段中文化口径）：enemyNear 显示为"靠近敌人"。
	Check(_condSummary.contains("靠近敌人"), "bj2CanvasSummaryFollows", _condSummary)
	_panel.queue_free()


## 走一遍用户的真实路径：打开 birdFlightBt → 选中「动作：轨迹」的 cruise 叶子 →
## 开轨迹面板 → 写回路线 → 导出，路线得进这棵树。
func CheckFullFlow() -> void:
	var _script: Script = load("res://Addons/AiGraph/AiGraphPanel.gd")
	if _script == null:
		return
	var _panel = _script.new()
	add_child(_panel)
	_panel.call("OpenPath", "res://Assets/Config/ai/birdFlightBt.json")
	Check(str(_panel.get("kind")) == "behaviorTree", "akFlowLoadsBt", str(_panel.get("kind")))
	var _nodes: Dictionary = _panel.get("nodes")
	# 巡航动作在树里是 bodyCruise 叶子。
	Check(_nodes.has("bodyCruise"), "alFlowHasCruiseNode", str(_nodes.keys()))
	Check(bool(_panel.call("IsPathActionNode", "bodyCruise")), "amCruiseIsPathAction",
		str((_nodes.get("bodyCruise", {}) as Dictionary).get("props", {})))
	_panel.set("selectedId", "bodyCruise")
	_panel.call("LoadNodeIntoSidebar", "bodyCruise")
	var _pathButton: Button = _panel.get("pathButton")
	Check(_pathButton != null and _pathButton.visible, "anFlowButtonVisibleOnPath",
		"选中轨迹动作节点后侧栏应出现轨迹面板按钮")
	_panel.call("OnOpenPathPreset")
	var _window = _panel.get("pathWindow")
	Check(_window != null, "aoFlowWindowCreated", "窗口没建出来")
	if _window != null:
		Check(int((_window.get("routes") as Array).size()) >= 1, "apFlowWindowHasRoute",
			str((_window.get("routes") as Array).size()))
	_panel.call("OnPathPresetApplied", {
		"records": [{"name": "记录 1", "view": [1920.0, 1080.0], "zoom": 0.5,
			"margin": 2.0, "pick": "random",
			"routes": [{"anchor": "view", "smooth": 0.0,
				"points": [[-10.0, 0.0], [10.0, 0.0]], "bends": [0.0]}]}],
		"active": 0})
	_nodes = _panel.get("nodes")
	var _props: Dictionary = (_nodes["bodyCruise"] as Dictionary).get("props", {})
	Check((_props.get("routes", []) as Array).size() == 1, "aqFlowRoutesWritten",
		str(_props.keys()))
	# 顶层字段 = 当前生效记录；records/record 一并落进节点，供下次打开时浏览。
	Check((_props.get("records", []) as Array).size() == 1 and int(_props.get("record", -1)) == 0,
		"aq2FlowRecordsWritten", str(_props.keys()))
	Check(VecClose(_props.get("view", []), Vector2(1920, 1080))
			and absf(float(_props.get("zoom", 0.0)) - 0.5) < 0.001,
		"aq3ToplevelMatchesActiveRecord", str(_props.get("view", [])))
	# 导出：路线挂在同一棵树的 bodyCruise 叶子上，其他节点原样保留。
	var _exported: Dictionary = _panel.call("ExportBt")
	var _tree: Dictionary = _exported.get("tree", {})
	Check(not _tree.is_empty(), "arFlowExportHasTree", str(_exported.keys()))
	var _found := {"hit": false, "routes": 0}
	FindExportedPath(_tree.get("root", {}), _found)
	Check(_found["hit"], "asFlowExportContainsPathNode", "")
	Check(int(_found["routes"]) == 1, "atFlowExportRoutes", str(_found["routes"]))
	_panel.queue_free()


## 在导出的树里找带 routes 的轨迹动作叶子。
func FindExportedPath(node: Variant, found: Dictionary) -> void:
	if not (node is Dictionary):
		return
	var _props: Dictionary = (node as Dictionary).get("props", {})
	if str(_props.get("action", "")).to_lower() == "path" and _props.get("routes") is Array:
		found["hit"] = true
		found["routes"] = (_props["routes"] as Array).size()
	for _child in ((node as Dictionary).get("children", []) as Array):
		FindExportedPath(_child, found)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])
