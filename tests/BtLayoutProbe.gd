extends SceneTree

## 行为图自动布局锁（2026-11-17 用户定案：同级一律并排，层级只由纵深表示）。
##
## 锁三件事，缺一条就是又回到了被否掉的排法：
##   1. 同一个父节点下的所有孩子，顶端 y 必须完全相同（平级 = 同一行）；
##   2. 任意两张卡片不重叠；
##   3. 父节点整块在孩子的上方（层级只往下走，不出现回头/同层父子）。
## 另打印每张图的包围盒，供文档与“太宽了”的判断用。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/BtLayoutProbe.gd

const PAGE_SCRIPT := preload("res://Addons/AiGraph/AiGraphPanel.gd")
const DIR := "res://Assets/Config/ai"
const TREES := ["贤妻Bt", "泼皮Bt", "商贩Bt", "monsterGuardBt", "birdFlightBt",
	"小翠Bt", "城镇日常Bt", "bossControlBt"]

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


func Run() -> void:
	await process_frame
	for _tid in TREES:
		page.call("OpenPath", DIR + "/" + _tid + ".json")
		for _i in range(4):
			await process_frame
		Verify(_tid)
	print("RESULT: %s (%d/%d)" % ["ALL PASS" if fail == 0 else "FAIL", passCount, passCount + fail])
	quit(0 if fail == 0 else 1)


func Verify(tid: String) -> void:
	var _nodes: Dictionary = page.get("nodes")
	var _sizes: Dictionary = page.get("btCardSizes")
	var _edges: Array = page.get("edges")
	var _children: Dictionary = {}
	for _id in _nodes.keys():
		_children[str(_id)] = []
	for _edge in _edges:
		if not (_edge is Dictionary):
			continue
		var _fromId := str((_edge as Dictionary).get("from", ""))
		var _toId := str((_edge as Dictionary).get("to", ""))
		if _children.has(_fromId) and _nodes.has(_toId):
			(_children[_fromId] as Array).append(_toId)
	var _rects: Dictionary = {}
	var _minPos := Vector2(INF, INF)
	var _maxPos := Vector2(-INF, -INF)
	for _id in _nodes.keys():
		var _p: Vector2 = (_nodes[_id] as Dictionary).get("pos", Vector2.ZERO)
		var _s: Vector2 = _sizes.get(str(_id), Vector2(200, 130))
		_rects[str(_id)] = Rect2(_p, _s)
		_minPos = Vector2(minf(_minPos.x, _p.x), minf(_minPos.y, _p.y))
		_maxPos = Vector2(maxf(_maxPos.x, _p.x + _s.x), maxf(_maxPos.y, _p.y + _s.y))

	# 1) 平级 = 同一行
	var _sameRow := true
	var _badRow := ""
	for _pid in _children.keys():
		var _kids: Array = _children[_pid]
		if _kids.size() < 2:
			continue
		var _y0: float = (_rects[str(_kids[0])] as Rect2).position.y
		for _kid in _kids:
			if absf((_rects[str(_kid)] as Rect2).position.y - _y0) > 0.5:
				_sameRow = false
				_badRow = "%s 的孩子没排在同一行" % _pid
				break
		if not _sameRow:
			break
	Check(_sameRow, "%s %s" % [tid, _badRow])

	# 2) 不重叠
	var _ids: Array = _rects.keys()
	var _overlaps := 0
	for _i in range(_ids.size()):
		for _j in range(_i + 1, _ids.size()):
			if (_rects[_ids[_i]] as Rect2).intersects(_rects[_ids[_j]] as Rect2):
				_overlaps += 1
	Check(_overlaps == 0, "%s 有 %d 处卡片重叠" % [tid, _overlaps])

	# 3) 父在上、孩子在下一行
	var _parentAbove := true
	for _pid in _children.keys():
		var _kids: Array = _children[_pid]
		if _kids.is_empty():
			continue
		var _pb: Rect2 = _rects[str(_pid)]
		for _kid in _kids:
			var _kb: Rect2 = _rects[str(_kid)]
			if _kb.position.y < _pb.end.y:
				_parentAbove = false
				break
		if not _parentAbove:
			break
	Check(_parentAbove, "%s 有孩子没落在父节点下方" % tid)

	var _w := _maxPos.x - _minPos.x
	var _h := _maxPos.y - _minPos.y
	print("%-18s 节点%3d 包围盒 %5.0f×%5.0f (比例 %.2f:1)"
		% [tid, _nodes.size(), _w, _h, _w / maxf(_h, 1.0)])
