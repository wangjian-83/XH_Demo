extends Node

## 现场探针：山脉 token 是否真的可见、HUD 挖掘按钮真实路径能否出货。
## 运行：Godot --headless --path <项目> res://tests/VisibleProbe.tscn --quit-after 8000

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _map: Dictionary = view.get("loader").get("map")
	var _objects: Array = _map.get("objects", [])
	var _mountains: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mountain":
			_mountains.append(_raw)
	Check(not _mountains.is_empty(), "地图数据有山脉 %d" % _mountains.size())

	# 传送到 5 个不同的山脉密集点，每次统计"真正可见"的 token。
	var _anchors := SampleAnchors(_mountains, 5)
	Check(_anchors.size() >= 3, "取到 %d 个采样点" % _anchors.size())
	for _i in range(_anchors.size()):
		var _target: Vector2i = _anchors[_i]
		view.get("inputView").call("TeleportHero", _target)
		await WaitStream()
		var _stats := TokenStats()
		print("PROBE spot%d %s total=%d mountain=%d visible=%d alpha_ok=%d in_screen=%d" % [
			_i, str(_target), _stats["total"], _stats["mountain"], _stats["mountainVisible"],
			_stats["mountainAlpha"], _stats["mountainInScreen"]])
		Check(_stats["mountainVisible"] > 0, "采样点%d 有可见山脉（%d）" % [_i, _stats["mountainVisible"]])

	# HUD 挖掘真实路径：站在有货格旁边，面朝它，按 HUD 按钮的逻辑挖。
	var _sim = view.get("loader").get("_sim")
	var _ledger = _sim.DigLedger() if _sim != null else null
	Check(_ledger != null, "挖掘账本存在")
	if _ledger != null:
		var _goods: Dictionary = _ledger.GoodsCells()
		Check(not _goods.is_empty(), "有货格 %d" % _goods.size())
		var _targetCell := PickGoodsNear(_goods, Vector2i(view.get("heroView").get("_heroCell")))
		Check(_targetCell.x >= 0, "找到可测的有货格 %s" % str(_targetCell))
		if _targetCell.x >= 0:
			# 站到西侧一格，面朝东。
			var _hero := _targetCell + Vector2i(-1, 0)
			view.get("inputView").call("TeleportHero", _hero)
			await get_tree().process_frame
			view.set("heroFacing", 1)
			view.get("heroView").set("heroFacing", 1)
			var _before: int = ItemCount()
			var _beforeGoods: Dictionary = _ledger.GoodsAt(_targetCell)
			print("PROBE dig before type=%s hits=%s/%s" % [str(_beforeGoods.get("type", "")),
				str(_beforeGoods.get("hitsDone", 0)), str(_beforeGoods.get("hits", 1))])
			# 连挖，走真实 HUD 按钮入口。
			for _i in range(12):
				view.call("DigGround")
				await WaitDig(_ledger, _targetCell, _i)
				if not _ledger.HasGoods(_targetCell):
					break
			afterItems = ItemCount()
			print("PROBE dig after items %d -> %d" % [_before, afterItems])
			Check(not _ledger.HasGoods(_targetCell), "HUD 挖掘能把有货格挖空")

	Finish()


var afterItems := 0


func SampleAnchors(mountains: Array, count: int) -> Array:
	var _counts: Dictionary = {}
	for _raw in mountains:
		var _m: Dictionary = _raw
		var _key := Vector2i(int(_m.get("x", 0)) / 40, int(_m.get("y", 0)) / 40)
		_counts[_key] = int(_counts.get(_key, 0)) + 1
	var _keys: Array = _counts.keys()
	_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return int(_counts[a]) > int(_counts[b]))
	var _out: Array = []
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	for _i in range(mini(count, _keys.size())):
		# 隔着取，避免采样点都挤在同一片
		var _key: Vector2i = _keys[_i * maxi(1, _keys.size() / count)]
		var _cell := _key * 40 + Vector2i(20, 20)
		if _cell.x < _mapW - 4 and _cell.y < _mapH - 4:
			_out.append(_cell)
	return _out


## 统计当前层里山脉 token 的真实可见状态。
func TokenStats() -> Dictionary:
	var _stats := {"total": 0, "mountain": 0, "mountainVisible": 0, "mountainAlpha": 0, "mountainInScreen": 0}
	var _layer: Node2D = view.get("ObjectsLayer")
	if _layer == null:
		return _stats
	var _clip: Control = view.get("MapClip")
	var _viewRect := Rect2(-_clip.size * 0.5, _clip.size * 1.5)
	for _group in _layer.get_children():
		if not (_group is Node2D):
			continue
		var _isMountain := str(_group.name) == "grpMountain"
		for _token in (_group as Node2D).get_children():
			_stats["total"] += 1
			if not _isMountain:
				continue
			_stats["mountain"] += 1
			var _control := _token as Control
			if _control == null:
				continue
			var _alpha := _control.modulate.a * _control.self_modulate.a
			if _control.visible and _control.is_visible_in_tree() and _alpha >= 0.5:
				_stats["mountainVisible"] += 1
			if _alpha >= 0.5:
				_stats["mountainAlpha"] += 1
			if _viewRect.has_point(_control.position):
				_stats["mountainInScreen"] += 1
	return _stats


func PickGoodsNear(goods: Dictionary, center: Vector2i) -> Vector2i:
	var _best := Vector2i(-1, -1)
	var _bestD := 1 << 30
	for _raw in goods.keys():
		var _c: Vector2i = _raw
		var _d := absi(_c.x - center.x) + absi(_c.y - center.y)
		if _d < _bestD:
			_bestD = _d
			_best = _c
	return _best


func WaitStream() -> void:
	var _deadline := Time.get_ticks_msec() + 20000
	var _stream = view.get("loader").get("objectStream")
	while Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		if _stream != null and not bool(_stream.call("IsStreaming")):
			await get_tree().process_frame
			await get_tree().process_frame
			return


func WaitDig(ledger, cell: Vector2i, attempt: int) -> void:
	var _deadline := Time.get_ticks_msec() + 4000
	var _before := int((ledger.GoodsAt(cell).get("hitsDone", 0)))
	while Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		if not ledger.HasGoods(cell):
			return
		if int((ledger.GoodsAt(cell).get("hitsDone", 0))) != _before:
			return


func ItemCount() -> int:
	var _total := 0
	for _stack in DataMgr.Instance.Board():
		if _stack is Dictionary:
			_total += int((_stack as Dictionary).get("qty", 0))
	return _total


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
