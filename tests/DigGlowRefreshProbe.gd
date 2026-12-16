extends Node

## 透视范围（屏幕视野），跨格刷新，挖空与刷新回来的光晕差量更新。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var passCount := 0
var fail := 0
var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_d: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 40000:
			get_tree().quit(1)
		return
	started = true
	Go()


func Go() -> void:
	await get_tree().create_timer(0.7).timeout
	var _sim = view.get("loader").get("sim")
	var _glow = view.get("DigGlow")
	Check(_sim != null, "sim 可用")
	Check(_glow != null, "光晕层可用")
	if _sim == null or _glow == null:
		Finish()
		return
	var _ledger = _sim.DigLedger()
	Check(_ledger != null, "挖掘账本可用")
	if _ledger == null:
		Finish()
		return
	var _goods: Dictionary = _ledger.GoodsCells()
	Check(not _goods.is_empty(), "地图上有挖掘点（%d 格）" % _goods.size())
	if not _goods.is_empty():
		view.get("InputView").call("ApplyHeroCell", _goods.keys()[0])
		await FramesWait(4)
	# 开透视
	MetaMgr.Instance.AddBuff({"id": "reveal", "name": "透视", "icon": "crystal-eye", "mods": {}}, 600.0)
	await FramesWait(4)
	var _shown: int = _glow.call("GlowCount")
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	var _viewRect := ViewRect()
	var _expected := GoodsInRect(_goods, _viewRect)
	Check(_shown == _expected, "透视只显示视野内有货格（%d vs %d，视野 %s）" % [_shown, _expected, str(_viewRect)])
	# 换到远处有货格：范围应随视野刷新，而不是继续显示旧范围。
	var _farCell: Vector2i = _hero
	var _farDistance := -1.0
	for _rawCell in _goods.keys():
		var _candidate: Vector2i = _rawCell
		var _distance := Vector2(_candidate - _hero).length_squared()
		if _distance > _farDistance:
			_farDistance = _distance
			_farCell = _candidate
	view.get("InputView").call("ApplyHeroCell", _farCell)
	await FramesWait(4)
	var _shownFar: int = _glow.call("GlowCount")
	var _expectedFar := GoodsInRect(_goods, ViewRect())
	Check(_shownFar == _expectedFar, "英雄跨格后按新视野刷新（%d vs %d）" % [_shownFar, _expectedFar])
	view.get("InputView").call("ApplyHeroCell", _hero)
	await FramesWait(4)
	# 挖空一格（按该格需要的次数挖完）：选视野内那格，数量必须立刻少一个。
	var _inView: Dictionary = _ledger.GoodsInRect(ViewRect())
	var _target: Vector2i = _inView.keys()[0]
	var _row: Dictionary = _goods[_target]
	var _need := maxi(1, int(_row.get("hits", 1)))
	var _result: Dictionary = {}
	for _i in range(_need):
		_result = _ledger.Dig(_target)
	Check(bool(_result.get("done", false)), "目标格已挖完（%s）" % str(_result.get("text", "")))
	Check(not _ledger.HasGoods(_target), "账本里这格已无货")
	await FramesWait(6)
	var _after: int = _glow.call("GlowCount")
	print("DG glow before=%d after=%d target=%s" % [_shown, _after, str(_target)])
	Check(_after == _shown - 1, "挖空后光晕少一个（%d → %d）" % [_shown, _after])
	# 真实按钮链路：把英雄移到有货格（脚下格优先），再点「挖掘」按钮
	var _goodsBtn: Dictionary = _ledger.GoodsCells()
	var _targetCell: Vector2i = _goodsBtn.keys()[0]
	# 挖脚下那格：_dig_target_cell 优先 feet，站上去就挖它
	# 与正常流程一致：先真正把英雄挪到该格
	var _inputView = view.get("InputView")
	_inputView.call("ApplyHeroCell", _targetCell)
	await FramesWait(3)
	var _beforeBtn: int = _glow.call("GlowCount")
	var _loader = view.get("loader")
	_targetCell = view.get("HeroView").get("HeroCell")
	print("DG pre hero=%s loaded=%s stun=%s modal=%s" % [str(view.get("HeroView").get("HeroCell")),
		str(view.get("loaded")), str(view.get("HeroView").get("HeroStunUntilMinute")),
		str(UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking())])
	var _needBtn := maxi(1, int(_goodsBtn[_targetCell].get("hits", 1)))
	for _roundI in range(_needBtn + 1):
		_loader.call("DigGround")
		for _i in range(400):
			await get_tree().process_frame
			if not _ledger.HasGoods(_targetCell):
				break
		if not _ledger.HasGoods(_targetCell):
			break
	await FramesWait(4)
	var _afterBtn: int = _glow.call("GlowCount")
	print("DG button before=%d after=%d cell=%s has=%s" % [_beforeBtn, _afterBtn,
		str(_targetCell), str(_ledger.HasGoods(_targetCell))])
	Check(not _ledger.HasGoods(_targetCell), "点挖掘按钮真的挖空了这格")
	Check(_afterBtn < _beforeBtn, "按钮挖完后光晕也跟着减少（%d → %d）" % [_beforeBtn, _afterBtn])
	# 关透视
	MetaMgr.Instance.ClearBuffs()
	await FramesWait(4)
	Check(not bool(_glow.get("visible")), "关掉透视后光晕层隐藏")
	# 隐藏时不该继续重建节点；再挖一格也不会多出光晕
	var _goods2: Dictionary = _ledger.GoodsCells()
	if not _goods2.is_empty():
		var _t2: Vector2i = _goods2.keys()[0]
		for _i in range(maxi(1, int(_goods2[_t2].get("hits", 1)))):
			_ledger.Dig(_t2)
	await FramesWait(3)
	Check(not bool(_glow.get("visible")), "关透视后挖空也不亮")
	# 刷新：选一格会刷新的有货格，把英雄移到格上再验证光晕重新出现。
	MetaMgr.Instance.AddBuff({"id": "reveal", "name": "透视", "icon": "crystal-eye", "mods": {}}, 600.0)
	await FramesWait(4)
	var _goods3: Dictionary = _ledger.GoodsCells()
	var _cell3 := Vector2i(-1, -1)
	for _rawCell in _goods3.keys():
		var _candidate: Vector2i = _rawCell
		if int((_goods3[_candidate] as Dictionary).get("respawnDays", 0)) > 0:
			_cell3 = _candidate
			break
	Check(_cell3.x >= 0, "找到可刷新的有货格")
	if _cell3.x < 0:
		Finish()
		return
	view.get("InputView").call("ApplyHeroCell", _cell3)
	await FramesWait(4)
	var _base: int = _glow.call("GlowCount")
	var _inner: Dictionary = _ledger.get("cells")
	if _inner.has(_cell3):
		(_inner[_cell3] as Dictionary)["respawnDays"] = 1
	var _need3 := maxi(1, int(_goods3[_cell3].get("hits", 1)))
	for _i in range(_need3):
		_ledger.Dig(_cell3)
	await FramesWait(4)
	var _dug: int = _glow.call("GlowCount")
	var _restored: int = _ledger.RefreshDue(_ledger.DayNow() + 1)
	await FramesWait(4)
	var _refreshed: int = _glow.call("GlowCount")
	print("DG base=%d dug=%d restored=%d respawn=%d" % [_base, _dug, _restored, _refreshed])
	Check(_dug < _base, "挖空后光晕减少（%d → %d）" % [_base, _dug])
	Check(_restored >= 1, "日切恢复了 %d 格" % _restored)
	Check(_refreshed > _dug, "刷新回来后光晕重新出现（%d → %d）" % [_dug, _refreshed])
	Finish()


## 当前屏幕视野矩形：直接取 dig 窄 host 的 visible_rect（与运行时代码同源）。
func ViewRect() -> Rect2i:
	var _digView = view.get("dig")
	var _host: Dictionary = _digView.get("host")
	return (_host["visibleRect"] as Callable).call()


func GoodsInRect(goods: Dictionary, rect: Rect2i) -> int:
	var _count := 0
	for _rawCell in goods.keys():
		var _cell: Vector2i = _rawCell
		if rect.has_point(_cell):
			_count += 1
	return _count


func FramesWait(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
