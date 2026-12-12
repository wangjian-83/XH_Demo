extends Node

## 揭雾点亮链路验收（B11）：改名重置把雾层信号改成 CellsRevealed，连接处还写 cells_revealed，
## 连接静默失败 → 物件先挂（未探索隐藏）后再也不点亮。本探针验证修复后的真实链路：
##   ① fog.CellsRevealed 已连到物件层；② 先挂后揭的 token 会被点亮。

var passCount := 0
var fail := 0
var view: Node = null


func _ready() -> void:
	Run.call_deferred()


func Check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL %s" % [label, detail])


func Run() -> void:
	if not await Kernel.Boot():
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < _deadline:
		var _v: Variant = view.get("loaded")
		if _v != null and bool(_v):
			break
		await get_tree().process_frame
	var _v2: Variant = view.get("loaded")
	if _v2 == null or not bool(_v2):
		print("PROBE load timeout")
		get_tree().quit(2)
		return
	await get_tree().create_timer(0.5).timeout
	var _loader = view.get("loader")
	var _objects = view.get("objects")
	var _stream = _loader.get("ObjectStream")
	var _fog = _loader.get("FogLayer")
	var _store = _loader.get("ObjectStore")
	# ① 信号连接已建立
	var _connected: bool = _fog.CellsRevealed.is_connected(Callable(_objects, "OnFogCellsRevealed"))
	Check(_connected, "CellsRevealed_connected", "雾层信号没有连到物件层")
	# ② 找一格"未探索但已挂 token"的物件格：先挂后揭的典型
	var _target := Vector2i(-1, -1)
	for _rawCell in _stream.CellTokens().keys():
		var _cell: Vector2i = _rawCell
		if _fog.IsExplored(_cell):
			continue
		var _tokens: Array = _stream.CellTokens()[_cell]
		var _anyHidden := false
		for _rawT in _tokens:
			if _rawT != null and is_instance_valid(_rawT) and not (_rawT as CanvasItem).visible:
				_anyHidden = true
		if _anyHidden:
			_target = _cell
			break
	if _target.x < 0:
		# 没找到"已挂但隐藏"的格：退而找任意未探索且已挂 token 的格
		for _rawCell in _stream.CellTokens().keys():
			var _cell2: Vector2i = _rawCell
			if not _fog.IsExplored(_cell2) and not (_stream.CellTokens()[_cell2] as Array).is_empty():
				_target = _cell2
				break
	Check(_target.x >= 0, "foundHiddenToken", "没找到先挂后揭的样本格")
	if _target.x >= 0:
		var _before: Array = _stream.CellTokens().get(_target, [])
		var _beforeHidden := 0
		for _rawT in _before:
			if _rawT != null and is_instance_valid(_rawT) and not (_rawT as CanvasItem).visible:
				_beforeHidden += 1
		print("PROBE sample cell=", _target, " tokens=", _before.size(), " hidden=", _beforeHidden)
		# 走真实链路：雾层揭格 → 信号 → 物件层点亮
		_fog.ApplyExplored([_target], false)
		var _afterVisible := 0
		for _rawT in _stream.CellTokens().get(_target, []):
			if _rawT != null and is_instance_valid(_rawT):
				var _token := _rawT as CanvasItem
				if _token.visible and float(_token.get_meta("fadeAlpha", 1.0)) > 0.0:
					_afterVisible += 1
		Check(_afterVisible > 0, "tokenLitAfterReveal",
			"揭雾后仍不可见 cell=%s" % str(_target))
	print("PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
