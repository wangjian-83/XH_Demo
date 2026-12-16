extends Node

## b-stream 流式层序 / 取还配对探针（机械验证，不跑断言库）：
## 启动 Kernel → 加载 WorldView.tscn → 等 _loaded → 把英雄沿 8 个方向移动 10 次，每次停稳后断言：
##  1) objects_layer 里参与层序的节点（Control 立绘 + fish_fx 鱼跳）按 z_index 升序后，
##     逐对比较 _resort_sprites 同一把键（下沿 Y 升序，同 Y 中心 X 降序），且 z 允许 i+2 连续；
##  2) 取还配对：流式矩形内 _stream_cells 与 stream_rect() 一致；_cell_tokens 只落在矩形内，
##     属于 _stream_cells；已探索且有 spec/debris/树 的格必须有 token；Control token 父层正确，
##     无孤儿，无重复。
## 移动 10 次都通过才算 PASS。120 秒看门狗，结束时 quit。用法：
##   Godot --headless --path . res://tests/StreamOrderProbe.tscn
## 2026-11-14 口径更新（刷怪定案第 6 步拆雾 + 分组世界适配）：
##   层序枚举改走流式件 order_children()（token 在 grp_<type> 容器里）；父层断言接受类型组；
##   未探索锚点允许挂 token 但必须不可见；z 不再要求 i+2 连续（不可见 token 占 z），改验单调。
## 已知历史欠账（用 git stash 基线复核过，与刷怪改动无关，待专项排查）：
##   1) 孤儿 Control：hero 尺寸，随英雄移动，不在 _cell_tokens/_follower_units——疑似队员
##      token 或旧英雄 token 泄漏；
##   2) 键顺序错：英雄横穿等 Y 下沿物件时，增量重排的脏键检测出现错位。
## 这两条让 ten_moves 保持红——不要为了让它变绿而弱化断言。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const LOAD_DEADLINE_MS := 60000
const MOVE_DEADLINE_MS := 15000
const FISH_IDLE_DEADLINE_MS := 5000
const WATCHDOG_SECONDS := 120.0
const MOVES := 10
const ORDER_Z_BASE := 2
const ORDER_Z_CAP := 4096

const DIRECTIONS := [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]

var passCount := 0
var fail := 0
var skip := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "bstreamOrderProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return

	var _packed := load(WORLD_SCENE) as PackedScene
	Check(_packed != null, "worldScene")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _loadDeadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _loadDeadline:
		await get_tree().process_frame
	var _loaded := bool(_view.get("loaded"))
	Check(_loaded, "worldLoaded")
	if not _loaded:
		Finish()
		return

	var _stream: Variant = _view.get("loader").get("ObjectStream")
	var _fog: Variant = _view.get("FogLayer")
	var _fish: Variant = _view.get("loader").get("FishLayer")
	var _objectsLayer: Variant = _view.get("ObjectsLayer")
	Check(_stream != null and is_instance_valid(_stream), "objectStream")
	Check(_fog != null and is_instance_valid(_fog), "fogLayer")
	Check(_objectsLayer != null and is_instance_valid(_objectsLayer), "ObjectsLayer")
	if _stream == null or not is_instance_valid(_stream):
		Finish()
		return
	if _fog == null or not is_instance_valid(_fog) or _objectsLayer == null or not is_instance_valid(_objectsLayer):
		Finish()
		return

	for _i in 3:
		await get_tree().process_frame
	await WaitFishIdle(_fish)
	await WaitStreamIdle(_stream)
	var _baselineOrder := CheckOrder(_view)
	Check(_baselineOrder.is_empty(), "baselineOrder", _baselineOrder)
	var _baselinePair := CheckPairing(_view)
	Check(bool(_baselinePair["ok"]), "baselinePairing", str(_baselinePair.get("detail", "")))

	var _passedMoves := 0
	for _moveIndex in MOVES:
		var _label := "move_%d" % (_moveIndex + 1)
		var _target := FindTarget(_view, _moveIndex)
		var _usedTeleport := false
		if _target.x < 0:
			# 任务允许直接设置 _hero_cell + _update_streaming：路径难找时用 _teleport_hero 兜底。
			_target = FindTeleportTarget(_view)
			if _target.x < 0:
				Check(false, _label + "_target", "英雄周围找不到可走格")
				continue
			_usedTeleport = true
			_view.get("InputView").call("TeleportHero", _target)
		else:
			_view.call("MoveHeroTo", _target)
		var _arrived := await WaitArrival(_view, _target)
		var _heroAfter: Vector2i = _view.get("HeroView").get("HeroCell")
		Check(_arrived, _label + "_arrive",
			"target=%s hero=%s moving=%s teleport=%s" % [
				str(_target), str(_heroAfter), str(_view.get("HeroView").get("moving")), str(_usedTeleport)])
		if not _arrived:
			continue
		# 每次等一两帧再查（也把鱼窝重铺收尾等掉，免得 z=0 的新鱼节点干扰层序判定）。
		await get_tree().process_frame
		await get_tree().process_frame
		await WaitFishIdle(_fish)
		await WaitStreamIdle(_stream)
		var _orderBad := CheckOrder(_view)
		Check(_orderBad.is_empty(), _label + "_order", _orderBad)
		var _pairResult := CheckPairing(_view)
		Check(bool(_pairResult["ok"]), _label + "pairing", str(_pairResult.get("detail", "")))
		if _orderBad.is_empty() and bool(_pairResult["ok"]):
			_passedMoves += 1

	Check(_passedMoves == MOVES, "tenMoves", "10 次移动只有 %d 次通过" % _passedMoves)
	Finish()


## 选一个 1..6 格内，A* 能走到的目标：方向按 move_index 轮转，距离优先 2..4。
func FindTarget(view: Node, moveIndex: int) -> Vector2i:
	var _grid: AStarGrid2D = view.get("loader").get("grid")
	var _mapW := int(view.get("loader").get("MapW"))
	var _mapH := int(view.get("loader").get("MapH"))
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	var _prefer := 2 + (moveIndex % 3)
	var _distances := [_prefer, _prefer + 1, 1, 5, 6]
	for _offset in range(DIRECTIONS.size()):
		var _dir: Vector2i = DIRECTIONS[(moveIndex + _offset) % DIRECTIONS.size()]
		for _rawDist in _distances:
			var _cell := _hero + _dir * int(_rawDist)
			if not WORLD_LOGIC.InBounds(_cell, _mapW, _mapH):
				continue
			if _grid.is_point_solid(_cell):
				continue
			var _path: Array = view.call("FindPath", _hero, _cell)
			if _path.size() >= 2 and _path.size() <= 20:
				return _cell
	return Vector2i(-1, -1)


## 兜底：英雄周围一圈圈找一个非实心格（_teleport_hero 不走寻路）。
func FindTeleportTarget(view: Node) -> Vector2i:
	var _grid: AStarGrid2D = view.get("loader").get("grid")
	var _mapW := int(view.get("loader").get("MapW"))
	var _mapH := int(view.get("loader").get("MapH"))
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	for _radius in range(1, 10):
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := _hero + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cell, _mapW, _mapH):
					continue
				if _grid.is_point_solid(_cell):
					continue
				return _cell
	return Vector2i(-1, -1)


func WaitArrival(view: Node, target: Vector2i) -> bool:
	var _deadline := Time.get_ticks_msec() + MOVE_DEADLINE_MS
	await get_tree().process_frame
	while Time.get_ticks_msec() < _deadline:
		if not bool(view.get("HeroView").get("moving")):
			break
		await get_tree().process_frame
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	return not bool(view.get("HeroView").get("moving")) and _hero == target


## 鱼窝重铺任务收尾后再查层序：phase 4 逐个落窝时会临时挂 z=0 的鱼节点。
func WaitFishIdle(fish: Variant) -> void:
	if fish == null or not is_instance_valid(fish):
		return
	# 鱼窝重铺现为同步完成；这里给渲染层几帧收尾即可（旧 fishPhase 字段已不存在）。
	for _i in range(3):
		await get_tree().process_frame


## 换窗差集分帧消化完再断言：配对规则要求 stream_cells 与矩形一致，半途查会假报。
func WaitStreamIdle(stream: Variant) -> void:
	if stream == null or not is_instance_valid(stream):
		return
	var _guard := 0
	while bool(stream.call("IsStreaming")) and _guard < 600:
		_guard += 1
		await get_tree().process_frame


## 层序：按 z 升序排好后检查键单调（下沿 Y 升序，同 Y 中心 X 降序）。
## 活跃窗拆雾（刷怪定案第 6 步）后未探索 token 也占 z（挂着不可见），可见子集的 z
## 不再从 2 连续，所以不再验 z=i+2 连续，改验：z 在 [base, cap] 内 + 键单调。
func CheckOrder(view: Node) -> String:
	var _stream: Variant = view.get("loader").get("ObjectStream")
	var _layer: Variant = view.get("ObjectsLayer")
	if _layer == null or not is_instance_valid(_layer):
		return "objects_layer 无效"
	# 11-11 类型分组后 token 挂在 grp_<type> 容器里：拍平枚举走流式件自己的 order_children
	# （生产路径），不再翻 objects_layer 直挂子节点。
	var _children: Array = []
	if _stream != null and is_instance_valid(_stream) and _stream.has_method("OrderChildren"):
		_children = _stream.call("OrderChildren")
	else:
		_children = (_layer as Node).get_children()
	var _entries: Array = []
	for _raw in _children:
		var _child := _raw as Node
		if _child == null:
			continue
		if _child is Control:
			var _token := _child as Control
			# 池里回收的隐藏 token 不参与画面层序；只检查可见立绘。
			if not _token.visible:
				continue
			_entries.append([
				_token.z_index,
				Vector2(_token.position.y + _token.size.y, _token.position.x + _token.size.x * 0.5),
				_child,
			])
		elif _child is Node2D and _child.has_meta("fishFx"):
			var _fx := _child as Node2D
			if not _fx.visible:
				continue
			_entries.append([_fx.z_index, Vector2(_fx.position.y, _fx.position.x), _child])
	if _entries.size() < 2:
		return ""
	if _entries.size() > ORDER_Z_CAP - ORDER_Z_BASE:
		print("PROBE note: 层序节点 %d 个超出 z 空间，跳过本次 z 连续判定" % _entries.size())
		return ""
	_entries.sort_custom(func(_a: Array, _b: Array) -> bool: return int(_a[0]) < int(_b[0]))
	for _i in range(_entries.size()):
		var _actual := int((_entries[_i] as Array)[0])
		if _actual < ORDER_Z_BASE or _actual > ORDER_Z_CAP:
			return "z 越界：第 %d 个 z=%d，应在 [%d, %d]；%s" % [
				_i, _actual, ORDER_Z_BASE, ORDER_Z_CAP, NodeLabel((_entries[_i] as Array)[2] as Node)]
	for _i in range(_entries.size() - 1):
		var _a: Array = _entries[_i]
		var _b: Array = _entries[_i + 1]
		var _aKey: Vector2 = _a[1]
		var _bKey: Vector2 = _b[1]
		if int(_b[0]) > int(_a[0]) and KeyBefore(_bKey, _aKey):
			return "键顺序错：z=%d %s key(Y=%.2f X=%.2f) 排到了 z=%d %s key(Y=%.2f X=%.2f) 前面" % [
				int(_b[0]), NodeLabel(_b[2] as Node), _bKey.x, _bKey.y,
				int(_a[0]), NodeLabel(_a[2] as Node), _aKey.x, _aKey.y]
	return ""


## 与 _resort_sprites 同口径：key=Vector2(下沿 Y, 中心 X)；Y 升序，同 Y 时 X 降序。
func KeyBefore(a: Vector2, b: Vector2) -> bool:
	if not is_equal_approx(a.x, b.x):
		return a.x < b.x
	return a.y > b.y


## 取还配对：stream_cells == rect；token 只落在 rect 内且属于 stream_cells；有内容必挂 token；
## token 父层正确，无孤儿。返回 {ok, detail}。
func CheckPairing(view: Node) -> Dictionary:
	var _stream: Variant = view.get("loader").get("ObjectStream")
	var _fog: Variant = view.get("FogLayer")
	var _layer: Variant = view.get("ObjectsLayer")
	if _stream == null or not is_instance_valid(_stream):
		return PairFail("_object_stream 无效")
	if _fog == null or not is_instance_valid(_fog):
		return PairFail("_fog_layer 无效")
	if _layer == null or not is_instance_valid(_layer):
		return PairFail("objects_layer 无效")
	var _objectsLayer := _layer as Node2D
	var _rect: Rect2i = _stream.StreamRect()
	var _cells: Dictionary = _stream.StreamCells()
	var _tokens: Dictionary = _stream.CellTokens()
	var _specs: Dictionary = _stream.Specs()
	var _debris: Dictionary = _stream.get("debris")
	var _hasTreeQuery: bool = _stream.has_method("HasTreeAt")

	var _rectCells: Dictionary = {}
	for _y in range(_rect.position.y, _rect.position.y + _rect.size.y):
		for _x in range(_rect.position.x, _rect.position.x + _rect.size.x):
			_rectCells[Vector2i(_x, _y)] = true
	if _cells.size() != _rectCells.size():
		return PairFail("stream_cells=%d 与 rect=%s 的格数 %d 不一致，第一处：%s" % [
			_cells.size(), str(_rect), _rectCells.size(), FirstKeyDiff(_cells, _rectCells)])
	for _rawCell in _cells.keys():
		var _cell: Vector2i = _rawCell
		if not _rectCells.has(_cell):
			return PairFail("矩形外 stream_cell=%s（rect=%s）" % [str(_cell), str(_rect)])

	# 新规则：token 仍挂在锚点，但锚点未探索时，只要它 footprint 内任一格已探索，
	# 就允许挂（山体露出已探索区的那一角）。所以 token 可以在矩形外/未探索锚点，
	# 但必须有“矩形内，已探索”的占地格撑着；完全没露出的仍不许挂。
	var _cover: Dictionary = _stream.get("coverAnchors")
	var _anchorExposed: Dictionary = {}
	var _anchorCoverInRect: Dictionary = {}
	for _rawCover in _cover.keys():
		var _coverCell: Vector2i = _rawCover
		if not bool(_fog.call("IsExplored", _coverCell)):
			continue
		for _rawAnchor in _cover[_rawCover]:
			var _anchor: Vector2i = _rawAnchor
			_anchorExposed[_anchor] = true
			if _rectCells.has(_coverCell):
				_anchorCoverInRect[_anchor] = true
	for _rawCell in _tokens.keys():
		var _cell: Vector2i = _rawCell
		# 拆雾口径（刷怪定案第 6 步）：token 由窗口驱动挂着，雾只决定可见——
		# 不可见的 token 可以在窗外，可以未探索；**可见**的才必须有已探索依据。
		var _anyVisible := TokenCellVisible(_tokens, _cell)
		if not _rectCells.has(_cell):
			if _anyVisible and not (_anchorExposed.has(_cell) and _anchorCoverInRect.has(_cell)):
				return PairFail("矩形外 token 锚点=%s 可见但没有矩形内已探索占地格（rect=%s）" % [
					str(_cell), str(_rect)])
			continue
		if not _cells.has(_cell):
			return PairFail("token 格=%s 不在 stream_cells" % str(_cell))
		if _anyVisible and not bool(_fog.call("IsExplored", _cell)) and not _anchorExposed.has(_cell):
			return PairFail("token 锚点=%s 未探索却可见" % str(_cell))

	# 已探索且应有立绘的格必须有 token（懒树模式下用 has_tree_at 补判树格）。
	for _rawCell in _rectCells.keys():
		var _cell: Vector2i = _rawCell
		if not bool(_fog.call("IsExplored", _cell)):
			continue
		var _hasContent := _specs.has(_cell) or _debris.has(_cell)
		if not _hasContent and _hasTreeQuery:
			_hasContent = bool(_stream.call("HasTreeAt", _cell))
		if _hasContent and not _tokens.has(_cell):
			return PairFail("缺 token：格=%s explored=true spec=%s debris=%s tree=%s" % [
				str(_cell), str(_specs.has(_cell)), str(_debris.has(_cell)), str(_hasContent)])

	var _active: Dictionary = {}
	var _tokenTotal := 0
	for _rawCell in _tokens.keys():
		var _arr: Array = _tokens[_rawCell]
		_tokenTotal += _arr.size()
		for _rawToken in _arr:
			var _token := _rawToken as Control
			if _token == null or not is_instance_valid(_token):
				return PairFail("格=%s 有失效 token" % str(_rawCell))
			var _parent: Node = _token.get_parent()
			if _parent != _objectsLayer and (_parent == null or _parent.get_parent() != _objectsLayer):
				# 11-11 类型分组后 token 父层是 grp_<type> 容器（objects_layer 的子节点），
				# 英雄 token 等仍直挂 objects_layer：两层都算对。
				return PairFail("格=%s token 父层=%s（应为 objects_layer 或其类型组）" % [
					str(_rawCell), str(_token.get_parent())])
			_active[_token] = true
	if _active.size() != _tokenTotal:
		return PairFail("cell_tokens 条目 %d 个但去重后只有 %d 个节点（重复挂）" % [
			_tokenTotal, _active.size()])

	# 排除集：英雄 token + 队伍分离的队员 token（_follower_units）——它们不归流式格管。
	var _hero: Variant = view.get("HeroView").get("HeroToken")
	var _known: Dictionary = {}
	if _hero != null and is_instance_valid(_hero):
		_known[_hero] = true
	var _followers: Variant = view.get("team").get("followerUnits")
	if _followers is Dictionary:
		for _rawUnit in (_followers as Dictionary).values():
			var _unit: Dictionary = _rawUnit if _rawUnit is Dictionary else {}
			var _followerToken: Variant = _unit.get("token")
			if _followerToken != null and is_instance_valid(_followerToken):
				_known[_followerToken] = true
	for _raw in _objectsLayer.get_children():
		var _child := _raw as Node
		if not (_child is Control):
			continue
		if _known.has(_child):
			continue
		if not _active.has(_child):
			return PairFail("孤儿 Control token=%s 不在 _cell_tokens（z=%d）" % [
				NodeLabel(_child), (_child as CanvasItem).z_index])
	return {"ok": true, "detail": ""}


func PairFail(detail: String) -> Dictionary:
	return {"ok": false, "detail": detail}


## 这一格挂的 token 里有没有可见的（拆雾口径：未探索格的 token 必须全不可见）。
func TokenCellVisible(tokens: Dictionary, cell: Vector2i) -> bool:
	for _rawToken in tokens.get(cell, []):
		var _token := _rawToken as Control
		if _token != null and is_instance_valid(_token) and _token.visible:
			return true
	return false


func FirstKeyDiff(a: Dictionary, b: Dictionary) -> String:
	for _raw in a.keys():
		if not b.has(_raw):
			return "多出 %s" % str(_raw)
	for _raw in b.keys():
		if not a.has(_raw):
			return "缺少 %s" % str(_raw)
	return "无键差异"


func NodeLabel(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return "<freed>"
	if node is Control:
		var _token := node as Control
		return "%s(pos=%.1f,%.1f size=%.1f,%.1f z=%d visible=%s)" % [
			str(_token.name), _token.position.x, _token.position.y,
			_token.size.x, _token.size.y, _token.z_index, str(_token.visible)]
	if node is Node2D:
		var _fx := node as Node2D
		return "%s(pos=%.1f,%.1f z=%d)" % [
			str(_fx.name), _fx.position.x, _fx.position.y, _fx.z_index]
	return str(node.name)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func SkipCheck(label: String, reason: String) -> void:
	skip += 1
	print("PROBE %s SKIP: %s" % [label, reason])


func ArmWatchdog() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL: %.0f 秒未结束（世界加载/移动卡住）" % WATCHDOG_SECONDS)
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	if skip > 0:
		print("PROBE skipped: %d" % skip)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
