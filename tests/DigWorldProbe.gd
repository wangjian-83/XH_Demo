extends Node

## 挖掘端到端探针：真实世界装载后，从 HUD 挖掘按钮走到账本出货；
## 切到下一格验证空格无产出；再验证挖空与刷新。
## 运行：Godot --headless --path <项目> res://tests/DigWorldProbe.tscn --quit-after 5000

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const TEMPLATE_PATH := "res://Assets/Resources/MapData/world.json"
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const FRAME_LIMIT := 30000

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
	var _sim = view.get("loader").get("_sim")
	var _ledger = _sim.DigLedger() if _sim != null else null
	Check(_ledger != null, "世界装载后有挖掘账本")
	if _ledger == null:
		Finish()
		return
	# 模板已配挖掘：先验证真实进图就埋好了点。
	var _realCells: Dictionary = _ledger.GoodsCells()
	Check(not _realCells.is_empty(), "模板配置的挖掘点已进账本（%d）" % _realCells.size())
	if _realCells.is_empty():
		Finish()
		return
	# 再换成一格确定可挖的埋点，走完整的连续挖掘路径。
	var _template: Dictionary = GEN.LoadMap(TEMPLATE_PATH)
	var _rows := DigRowsFor(_template, 1)
	Check(not _rows.is_empty(), "按模板参数生成出挖掘点（%d）" % _rows.size())
	if _rows.is_empty():
		Finish()
		return
	_ledger.setup(_rows, Callable(_sim, "DayNow"))
	# 探针生成的是另一张图，格子未必在当前房间里可挖；找一格可走地面，把主角和有货格都搬过去。
	var _cell := OpenCell()
	Check(_cell.x >= 0, "找到可挖地面（%s）" % str(_cell))
	if _cell.x < 0:
		Finish()
		return
	view.get("inputView").call("TeleportHero", _cell)
	await get_tree().process_frame
	var _firstRow: Dictionary = _rows[0].duplicate(true)
	_firstRow["x"] = _cell.x
	_firstRow["y"] = _cell.y
	_firstRow["hits"] = 1
	_firstRow["loot"] = "starter"
	_firstRow["lootCount"] = 1
	_ledger.setup([_firstRow], Callable(_sim, "DayNow"))
	var _heroCell := _cell
	var _cells: Dictionary = _ledger.GoodsCells()
	Check(not _cells.is_empty(), "账本装入后有货格（%d）" % _cells.size())
	var _goods: Dictionary = _ledger.GoodsAt(_cell)
	Check(not _goods.is_empty(), "有货格带类型数据")
	Check(int(_goods.get("hits", 0)) >= 1, "有货格带挖掘次数")
	Check(str(_goods.get("loot", "")) != "", "有货格带掉落池")

	var _interaction = view.get("loader").get("interaction")
	Check(_interaction != null and _interaction.DigLedger() == _ledger, "交互件拿到同一份账本")
	if _interaction != null:
		_interaction.UpdateHeroCell(_heroCell, false)
		var _goldBefore: int = DataMgr.Instance.GetCurrency("gold")
		var _itemsBefore := ItemCount()
		var _done := false
		# interact_ground 要求目标与主角相邻，而且只启动读条：等这次读条结算完再进下一轮。
		for _i in range(8):
			_interaction.UpdateHeroCell(_cell, false)
			var _hitsBefore := int((_ledger.GoodsAt(_cell).get("hitsDone", 0)))
			_interaction.InteractGround(_cell, _cell, "button")
			var _deadline := Time.get_ticks_msec() + 4000
			while Time.get_ticks_msec() < _deadline:
				await get_tree().process_frame
				if not _ledger.HasGoods(_cell):
					break
				if int((_ledger.GoodsAt(_cell).get("hitsDone", 0))) != _hitsBefore:
					break
			if not _ledger.HasGoods(_cell):
				_done = true
				break
		Check(_done, "连续挖到挖空")
		Check(not _ledger.HasGoods(_cell), "挖空后账本无货")
		for _i in range(4):
			await get_tree().process_frame
		var _goldAfter: int = DataMgr.Instance.GetCurrency("gold")
		var _itemsAfter := ItemCount()
		var _gained: bool = _goldAfter != _goldBefore or _itemsAfter != _itemsBefore
		Check(_gained, "挖空时产出了物品或货币")

		# 空格：找一格没货的邻近地面，挖它不应产出。
		var _emptyCell := _cell + Vector2i(2, 0)
		if not _ledger.HasGoods(_emptyCell):
			var _gold2: int = DataMgr.Instance.GetCurrency("gold")
			var _items2 := ItemCount()
			_interaction.InteractGround(_emptyCell, _emptyCell, "button")
			await get_tree().process_frame
			Check(DataMgr.Instance.GetCurrency("gold") == _gold2 and ItemCount() == _items2,
				"空格挖掘不产出")

		# HUD 真实入口：站在有货格上，面朝空地，按挖掘也要挖到脚下这格。
		_ledger.setup([_firstRow], Callable(_sim, "DayNow"))
		view.get("inputView").call("TeleportHero", _cell)
		await get_tree().process_frame
		view.get("heroView").set("heroFacing", 1)
		var _hudBefore: int = ItemCount()
		var _hudCellEmptied := false
		for _i in range(6):
			view.call("DigGround")
			var _deadlineHud := Time.get_ticks_msec() + 4000
			while Time.get_ticks_msec() < _deadlineHud:
				await get_tree().process_frame
				if not _ledger.HasGoods(_cell):
					break
			if not _ledger.HasGoods(_cell):
				_hudCellEmptied = true
				break
		Check(_hudCellEmptied, "站光晕上按 HUD 挖能挖脚下这格")
		Check(ItemCount() > _hudBefore, "HUD 挖脚下有产出（%d -> %d）" % [_hudBefore, ItemCount()])

		# 掉落提示必须是可读文字，不能把 {id, qty} 字典直接拼上屏。
		var _sampleText: String = _interaction.LootText([{"id": "matStone", "qty": 2}])
		Check(not _sampleText.contains("{") and not _sampleText.contains("id"),
			"掉落提示是文字不是字典（实测 %s）" % _sampleText)
		Check(_sampleText.contains("×"), "掉落提示带数量（实测 %s）" % _sampleText)

		# 日切刷新：把挖空天回拨，模拟跨天。
		var _day: int = _sim.DayNow()
		var _due := _day + maxi(1, int(_goods.get("respawnDays", 1)))
		_ledger.RefreshDue(_due)
		Check(_ledger.HasGoods(_cell) or int(_goods.get("respawnDays", 0)) <= 0,
			"到了刷新天恢复有货")

	# 透视：没有 reveal 时不给光晕；使用透视符后世界光晕应出现。
	var _glow = view.get("DigGlow")
	Check(_glow != null, "世界有挖掘光晕层")
	if _glow != null:
		Check(_glow.call("GlowCount") == 0, "没有透视时不显示光晕")
		var _ready: bool = await UseRevealTalisman()
		Check(_ready, "背包里有透视符并能用掉")
		await get_tree().process_frame
		Check(MetaMgr.Instance.HasBuff("reveal"), "使用后拿到 reveal 增益")
		for _i in range(3):
			await get_tree().process_frame
		Check(_glow.call("GlowCount") > 0, "透视生效后出现光晕（%d）" % int(_glow.call("GlowCount")))
		Check(bool(_glow.visible), "光晕层可见")

	Finish()


## 用一张透视符：优先走角色面板的双击入口，没有库存就直接补一张再点。
func UseRevealTalisman() -> bool:
	var _data = DataMgr.Instance
	if _data.CountItem("透视符") <= 0:
		var _added: Dictionary = _data.AddItem("透视符", 1)
		if not bool(_added.get("ok", false)):
			return false
	var _slots: Array = _data.BagSlots(0)
	for _index in range(_slots.size()):
		var _stack: Dictionary = _slots[_index]
		if _stack.is_empty() or str(_stack.get("defId", "")) != "透视符":
			continue
		var _def: Dictionary = _data.Item("透视符")
		var _view: Variant = UIMgr.Instance.OpenPopup(&"character")
		await get_tree().process_frame
		_view.call("ShowItemDetail", _def, int(_stack.get("qty", 1)))
		_view.call("UseBuffItem", _stack, _def)
		await get_tree().process_frame
		UIMgr.Instance.CloseView(&"character")
		return MetaMgr.Instance.HasBuff("reveal")
	return false


## 用模板参数生成一小张图，只取挖掘点；固定 6 处，避开模板原有 dug 配置干扰。
func DigRowsFor(template: Dictionary, count: int) -> Array:
	var _options := {
		"width": 128, "height": 128, "players": int(template.get("players", 2)),
		"seed": int(template.get("seed", 20261125)),
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"zoneLandCells": 2500, "contentMode": "random",
		"monsterBase": 2, "monsterDensity": 1.0,
		"dig": {"宝藏": {"mode": "fixed", "count": count}},
	}
	var _map: Dictionary = GEN.Generate(_options)
	return _map.get("digCells", [])


## 当前地图里找一格可走地面（非水非山，无物件）。
func OpenCell() -> Vector2i:
	var _map: Dictionary = view.get("loader").get("map")
	var _store = view.get("loader").get("objectStore")
	var _tiles: Array = _map.get("tiles", [])
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	for _y in range(_h):
		for _x in range(_w):
			var _cell := Vector2i(_x, _y)
			if _y >= _tiles.size() or _x >= (_tiles[_y] as Array).size():
				continue
			if not GEN.Walkable(int((_tiles[_y] as Array)[_x])):
				continue
			if _store != null and _store.Has(_cell):
				continue
			return _cell
	return Vector2i(-1, -1)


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
