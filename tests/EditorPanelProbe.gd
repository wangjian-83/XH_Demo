extends Node

## 编辑器面板自测：脚本与 tscn 能解析，三档与清单节点在，清单能逐条添加并按等级区间写回。
## 不启动 Godot 编辑器；只做资源加载与节点检查。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/EditorPanelProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _script: Script = load("res://Addons/RandomMapEditor/MapEditorPanel.gd")
	Check(_script != null, "面板脚本可解析")
	var _packed := load("res://Addons/RandomMapEditor/MapEditorPanel.tscn") as PackedScene
	Check(_packed != null, "面板场景可解析")
	if _packed == null:
		Finish()
		return
	var _panel: Node = _packed.instantiate()
	add_child(_panel)
	await get_tree().process_frame
	var _mode := _panel.get_node_or_null("%MonsterModeOption") as OptionButton
	var _block := _panel.get_node_or_null("%FixedMonsterBlock") as VBoxContainer
	var _list := _panel.get_node_or_null("%FixedMonsterList") as VBoxContainer
	var _addButton := _panel.get_node_or_null("%AddFixedMonsterButton") as Button
	var _rosterList := _panel.get_node_or_null("%MonsterRosterList") as VBoxContainer
	var _addRoster := _panel.get_node_or_null("%AddMonsterRosterButton") as Button
	var _rosterBlock := _panel.get_node_or_null("%MonsterRosterBlock") as VBoxContainer
	Check(_mode != null, "三档下拉存在")
	Check(_block != null, "必刷怪区块存在")
	Check(_list != null, "必刷怪清单容器存在")
	Check(_addButton != null, "必刷怪添加按钮存在")
	Check(_rosterList != null, "允许怪清单容器存在")
	Check(_addRoster != null, "允许怪添加按钮存在")
	Check(_rosterBlock != null, "允许怪区块存在")
	# 档位跟随当前地图模板（world.json 的 content_mode 可能被改成 partial/fixed），
	# 三档可见性仍按随机/部分随机/固定逐项验证。
	if _mode != null and _rosterBlock != null and _block != null:
		var _startMode := str(_mode.get_item_metadata(_mode.selected))
		Check(_startMode in ["random", "partial", "fixed"], "档位下拉有有效取值（%s）" % _startMode)
		_panel.call("ApplyContentMode", "random")
		Check(not _rosterBlock.visible, "随机档隐藏允许怪清单")
		Check(not _block.visible, "随机档隐藏必刷怪清单")
		if _rosterBlock != null:
			_panel.call("ApplyContentMode", "partial")
			Check(_rosterBlock.visible, "部分随机档显示允许怪清单")
			Check(_block.visible, "部分随机档显示必刷怪清单")
			_panel.call("ApplyContentMode", "fixed")
			Check(_rosterBlock.visible, "固定档显示允许怪清单")
			_panel.call("ApplyContentMode", "random")
			Check(not _rosterBlock.visible, "切回随机档又收起允许怪清单")
		# 真实下拉路径（用户口径：选"清单必出"的档，下面才出现清单）。
		_mode.select(1)
		_mode.item_selected.emit(1)
		await get_tree().process_frame
		Check(_rosterBlock.visible and _block.visible, "下拉选部分随机 → 两份清单出现")
		_mode.select(2)
		_mode.item_selected.emit(2)
		await get_tree().process_frame
		Check(_rosterBlock.visible and _block.visible, "下拉选固定 → 两份清单仍在")
		_mode.select(0)
		_mode.item_selected.emit(0)
		await get_tree().process_frame
		Check(not _rosterBlock.visible and not _block.visible, "下拉选随机 → 清单收起")

	# 用户要求「怪物生成放到编辑器最下面」：标题必须排在飞鸟区块之后。
	# 场景外层包了 Layout，按节点名找，不写死容器路径。
	var _monsterHeader := _panel.find_child("MonsterHeader", true, false) as Node
	var _birdHeader := _panel.find_child("BirdHeader", true, false) as Node
	Check(_monsterHeader != null and _birdHeader != null
		and _monsterHeader.get_parent() == _birdHeader.get_parent()
		and _monsterHeader.get_index() > _birdHeader.get_index(),
		"怪物生成排在面板最下面（飞鸟之后）")

	# 尺寸设置：大地图按钮已撤（和 X/Y 下拉重复，还把 Params 网格顶偏一位）；
	# 1024 直接进 X/Y 档位，网格前两格回到「标签 + 控件」。
	Check(_panel.get_node_or_null("%BigSizeButton") == null, "大地图按钮已撤")
	var _sizeX := _panel.get_node_or_null("%SizeXOption") as OptionButton
	var _sizeY := _panel.get_node_or_null("%SizeYOption") as OptionButton
	var _has1024 := false
	if _sizeX != null:
		for _i in range(_sizeX.item_count):
			if _sizeX.get_item_id(_i) == 1024:
				_has1024 = true
	Check(_sizeX != null and _sizeY != null and _has1024, "X/Y 尺寸下拉含 1024 档")
	var _params := _panel.get_node_or_null("Scroll/Box/Params")
	if _params != null and _params.get_child_count() >= 2:
		Check((_params.get_child(0) as Node).name == "SizeLabel"
			and (_params.get_child(1) as Node).name == "SizeRow",
			"Params 首格回到「尺寸」标签 + X/Y 控件（网格不再错位）")

	if _mode == null or _block == null or _list == null or _rosterList == null:
		Finish()
		return
	Check(_mode.item_count == 3, "三档共 3 项")
	if _mode.item_count == 3:
		Check(str(_mode.get_item_metadata(0)) == "random", "第一档 random")
		Check(str(_mode.get_item_metadata(1)) == "partial", "第二档 partial")
		Check(str(_mode.get_item_metadata(2)) == "fixed", "第三档 fixed")

	# 必刷怪：逐条添加，等级和数量都按 min~max 区间写回。
	for _child in _list.get_children():
		_list.remove_child(_child)
		_child.queue_free()
	# 真实「+ 必刷怪」按钮：加一行，行内下拉从怪物数据表拉数据，可加多条。
	_addButton.pressed.emit()
	await get_tree().process_frame
	Check(_list.get_child_count() == 1, "必刷怪按钮加一行")
	if _list.get_child_count() == 1:
		var _enemyOpt := FindOptionButton(_list.get_child(0))
		var _enemiesParsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://Assets/Config/data/enemies.json"))
		var _enemiesCount := (_enemiesParsed as Array).size() if _enemiesParsed is Array else 0
		Check(_enemyOpt != null and _enemiesCount > 0 and _enemyOpt.item_count >= _enemiesCount,
			"必刷怪下拉从怪物数据表拿数据（%d 项 / 表 %d 行）" % [
				_enemyOpt.item_count if _enemyOpt != null else 0, _enemiesCount])
		_addButton.pressed.emit()
		await get_tree().process_frame
		Check(_list.get_child_count() == 2, "必刷怪可加多条")
	for _child in _list.get_children():
		_list.remove_child(_child)
		_child.queue_free()
	_panel.call("AddFixedMonsterRow",
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 4,
			"countMin": 2, "countMax": 3})
	Check(_list.get_child_count() == 1, "必刷清单加一行")
	var _out: Array = _panel.call("CollectFixedMonsters")
	Check(_out.size() == 1, "必刷清单收集一行")
	if _out.size() == 1:
		var _row: Dictionary = _out[0]
		Check(str(_row.get("enemyId", "")) == "白泽", "必刷敌人 id 写回")
		Check(int(_row.get("levelMin", 0)) == 2, "必刷等级下限写回")
		Check(int(_row.get("levelMax", 0)) == 4, "必刷等级上限写回")
		Check(int(_row.get("countMin", 0)) == 2, "必刷数量下限写回")
		Check(int(_row.get("countMax", 0)) == 3, "必刷数量上限写回")

	# 旧存档只有 level/count：按 min=max 兼容。
	for _child in _list.get_children():
		_list.remove_child(_child)
		_child.queue_free()
	_panel.call("AddFixedMonsterRow", {"enemyId": "白泽", "level": 3, "count": 2})
	var _legacy: Array = _panel.call("CollectFixedMonsters")
	Check(_legacy.size() == 1
		and int((_legacy[0] as Dictionary).get("levelMin", 0)) == 3
		and int((_legacy[0] as Dictionary).get("levelMax", 0)) == 3
		and int((_legacy[0] as Dictionary).get("countMin", 0)) == 2
		and int((_legacy[0] as Dictionary).get("countMax", 0)) == 2,
		"旧 level/count 字段按 min=max 读回")

	_mode.select(2)
	_panel.call("ApplyContentMode", "fixed")
	Check(_block.visible, "固定档显示必刷清单")
	_panel.call("ApplyParamsToMap")
	var _savedMap: Dictionary = _panel.get("map")
	Check(str(_savedMap.get("contentMode", "")) == "fixed", "写盘字段 content_mode")
	var _savedFixed: Array = _savedMap.get("fixedMonsters", [])
	Check(_savedFixed.size() == 1, "写盘字段 fixed_monsters")
	if _savedFixed.size() == 1:
		Check(int((_savedFixed[0] as Dictionary).get("levelMax", 0)) == 3,
			"写盘字段 fixed_monsters 带等级区间")
		Check(int((_savedFixed[0] as Dictionary).get("countMax", 0)) == 2,
			"写盘字段 fixed_monsters 带数量区间")
	_panel.call("ApplyContentMode", "random")
	Check(not _block.visible, "随机档隐藏必刷清单")

	# 允许怪清单：逐条添加，不再铺全怪勾选；空清单 = 不限。
	for _child in _rosterList.get_children():
		_rosterList.remove_child(_child)
		_child.queue_free()
	Check((_panel.call("CollectMonsterRoster") as Array).is_empty(), "空清单 = 不限")
	_panel.call("AddRosterRow",
		{"enemyId": "麒麟", "levelMin": 3, "levelMax": 6,
			"countMin": 2, "countMax": 4})
	_panel.call("AddRosterRow",
		{"enemyId": "无面剑主", "levelMin": 7, "levelMax": 7,
			"countMin": 1, "countMax": 1})
	Check(_rosterList.get_child_count() == 2, "允许怪清单加两行")
	var _roster: Array = _panel.call("CollectMonsterRoster")
	Check(_roster.size() == 2, "允许怪清单收集两行")
	if _roster.size() == 2:
		var _first: Dictionary = _roster[0]
		Check(str(_first.get("enemyId", "")) == "麒麟", "允许怪 id 写回")
		Check(int(_first.get("levelMin", 0)) == 3, "允许怪等级下限写回")
		Check(int(_first.get("levelMax", 0)) == 6, "允许怪等级上限写回")
		Check(int(_first.get("countMin", 0)) == 2, "允许怪数量下限写回")
		Check(int(_first.get("countMax", 0)) == 4, "允许怪数量上限写回")
	_panel.call("ApplyParamsToMap")
	var _rosterMap: Dictionary = _panel.get("map")
	var _savedRoster: Array = _rosterMap.get("monsterRoster", [])
	Check(_savedRoster.size() == 2, "写盘字段 monster_roster")
	if _savedRoster.size() == 2:
		Check(int((_savedRoster[0] as Dictionary).get("levelMax", 0)) == 6,
			"写盘字段 monster_roster 带等级区间")
		Check(int((_savedRoster[0] as Dictionary).get("countMax", 0)) == 4,
			"写盘字段 monster_roster 带数量区间")

	# 密度：随机档也要能改，写盘要落到 monster_density。
	var _slider := _panel.get_node_or_null("%MonsterDensitySlider") as HSlider
	var _densityValue := _panel.get_node_or_null("%MonsterDensityValue") as Label
	Check(_slider != null, "密度滑条存在")
	if _slider != null:
		Check(_slider.visible, "随机档仍能看到密度滑条")
		_slider.value = 150.0
		_panel.call("UpdateDensityLabel")
		if _densityValue != null:
			Check(_densityValue.text == "150%", "密度标签跟随滑条")
		_panel.call("ApplyParamsToMap")
		var _densityMap: Dictionary = _panel.get("map")
		Check(is_equal_approx(float(_densityMap.get("monsterDensity", -1.0)), 1.5),
			"写盘字段 monster_density")

	# 矿洞两个参数：面板控件存在，默认值，写盘键 mine_per_zone / mine_spacing。
	var _mineCount := _panel.get_node_or_null("%MinePerZoneSpin") as SpinBox
	var _mineGap := _panel.get_node_or_null("%MineSpacingSpin") as SpinBox
	Check(_mineCount != null, "每区矿数控件存在")
	Check(_mineGap != null, "矿洞间距控件存在")
	if _mineCount != null and _mineGap != null:
		Check(int(_mineCount.value) == GEN.MINE_PER_ZONE_DEFAULT,
			"每区矿数默认 %d（实测 %d）" % [GEN.MINE_PER_ZONE_DEFAULT, int(_mineCount.value)])
		Check(int(_mineGap.value) == GEN.MINE_SPACING_DEFAULT,
			"矿洞间距默认 %d（实测 %d）" % [GEN.MINE_SPACING_DEFAULT, int(_mineGap.value)])
		Check(_mineCount.min_value == 0.0, "每区矿数允许 0 = 不出矿")
		Check(_mineGap.min_value == 0.0, "矿洞间距允许 0 = 不限制")
		_mineCount.value = 3.0
		_mineGap.value = 7.0
		_panel.call("ApplyParamsToMap")
		var _mineMap: Dictionary = _panel.get("map")
		Check(int(_mineMap.get("minePerZone", -1)) == 3, "写盘字段 mine_per_zone")
		Check(int(_mineMap.get("mineSpacing", -1)) == 7, "写盘字段 mine_spacing")
		# 旧地图没有这两个键：MapDocument 归一化时按常量默认（不是 0），面板回填也用同一份默认。
		Check(MAP_DOC.NormalizeMineCount(null) == GEN.MINE_PER_ZONE_DEFAULT,
			"缺键归一化按默认每区矿数")
		Check(MAP_DOC.NormalizeMineSpacing(null) == GEN.MINE_SPACING_DEFAULT,
			"缺键归一化按默认矿洞间距")
		Check(MAP_DOC.NormalizeMineCount(-2) == 0 and MAP_DOC.NormalizeMineSpacing(-1) == 0,
			"负数一律按 0（不出矿 / 不限制）")

	# 建筑交互：进入场景可多条（模式+场景下拉+锁），落盘 scenes 数组并保留首条旧字段。
	var _buildingList := _panel.get_node_or_null("%BuildingList") as VBoxContainer
	var _addBuilding := _panel.get_node_or_null("%AddBuildingButton") as Button
	if _buildingList != null and _addBuilding != null:
		for _child in _buildingList.get_children():
			_buildingList.remove_child(_child)
			_child.queue_free()
		_addBuilding.pressed.emit()
		await get_tree().process_frame
		var _bpanel := _buildingList.get_child(0) as PanelContainer
		var _scenesBox: Variant = _bpanel.get_meta("scenesBox", null)
		Check(_scenesBox is VBoxContainer and (_scenesBox as VBoxContainer).get_child_count() == 1,
			"建筑自带一条进入场景")
		var _sceneLine := (_bpanel.get_meta("box") as VBoxContainer).get_child(1) as HBoxContainer
		var _addScene := _sceneLine.get_child(_sceneLine.get_child_count() - 1) as Button
		_addScene.pressed.emit()
		await get_tree().process_frame
		var _sbox := _scenesBox as VBoxContainer
		Check(_sbox != null and _sbox.get_child_count() == 2, "进入场景可加多条（实测 %d）"
			% (_sbox.get_child_count() if _sbox != null else 0))
		if _sbox != null and _sbox.get_child_count() == 2:
			var _firstRow := _sbox.get_child(0) as HBoxContainer
			Check(_firstRow.has_meta("mode") and _firstRow.has_meta("scene") and _firstRow.has_meta("lock"),
				"每条场景带模式/场景/锁")
			var _secondRow := _sbox.get_child(1) as HBoxContainer
			var _secondMode := _secondRow.get_meta("mode") as OptionButton
			_secondMode.select(1)
			_secondMode.item_selected.emit(1)
			await get_tree().process_frame
			Check((_secondRow.get_meta("scene") as OptionButton).item_count >= 1,
				"随机场景档的场景下拉有地图可选")
			(_secondRow.get_meta("lock") as CheckBox).button_pressed = true
		var _rowsOut: Array = _panel.call("CollectBuildingRows")
		Check(_rowsOut.size() == 1 and ((_rowsOut[0] as Dictionary).get("scenes", []) as Array).size() == 2,
			"收集 scenes 数组（两条）")
		if _rowsOut.size() == 1:
			var _entries: Array = (_rowsOut[0] as Dictionary).get("scenes", [])
			if _entries.size() == 2:
				Check(str((_entries[1] as Dictionary).get("mode", "")) == "random"
					and bool((_entries[1] as Dictionary).get("locked", false)),
					"第二条写了 mode=random 且 locked=true")
				Check(str((_rowsOut[0] as Dictionary).get("sceneMode", ""))
					== str((_entries[0] as Dictionary).get("mode", "")),
					"兼容旧字段 scene_mode 取第一条")

	# 宝箱交互：奖励清单空 = 读宝箱表的奖励规则；加了条目 = 覆盖（采集写 rewards，运行时先取它）。
	var _chestList := _panel.get_node_or_null("%ChestList") as VBoxContainer
	var _addChest := _panel.get_node_or_null("%AddChestButton") as Button
	if _chestList != null and _addChest != null:
		for _child in _chestList.get_children():
			_chestList.remove_child(_child)
			_child.queue_free()
		_addChest.pressed.emit()
		await get_tree().process_frame
		Check(_chestList.get_child_count() == 1, "宝箱按钮加一行")
		var _cpanel := _chestList.get_child(0) as PanelContainer
		var _rewardsBox := _cpanel.get_meta("rewardsBox", null) as VBoxContainer
		Check(_rewardsBox != null and _rewardsBox.get_child_count() == 0,
			"宝箱默认不带奖励（读宝箱表）")
		var _chestsParsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://Assets/Config/data/chests.json"))
		var _chestsCount := (_chestsParsed as Array).size() if _chestsParsed is Array else 0
		var _chestOpt := _cpanel.get_meta("chest", null) as OptionButton
		Check(_chestOpt != null and _chestsCount > 0 and _chestOpt.item_count >= _chestsCount,
			"宝箱下拉从宝箱数据表拿数据（%d 项 / 表 %d 行）" % [
				_chestOpt.item_count if _chestOpt != null else 0, _chestsCount])
		var _plainRows: Array = _panel.call("CollectChestRows")
		Check(_plainRows.size() == 1 and not (_plainRows[0] as Dictionary).has("rewards"),
			"奖励空着 → 采集不写 rewards（不覆盖宝箱表）")
		var _chestBox := _cpanel.get_meta("box") as VBoxContainer
		var _rewardLine := _chestBox.get_child(2) as HBoxContainer
		var _addReward := _rewardLine.get_child(_rewardLine.get_child_count() - 1) as Button
		Check(_addReward != null and _addReward.text == "+ 奖励", "奖励区带「+ 奖励」按钮")
		if _addReward != null and _rewardsBox != null:
			_addReward.pressed.emit()
			await get_tree().process_frame
			Check(_rewardsBox.get_child_count() == 1, "点「+ 奖励」加一条")
			var _rewardRow := _rewardsBox.get_child(0) as HBoxContainer
			var _itemOpt := _rewardRow.get_meta("item", null) as OptionButton
			var _itemsParsed: Variant = JSON.parse_string(
				FileAccess.get_file_as_string("res://Assets/Config/data/items.json"))
			var _itemsCount := (_itemsParsed as Array).size() if _itemsParsed is Array else 0
			Check(_itemOpt != null and _itemsCount > 0 and _itemOpt.item_count >= _itemsCount,
				"奖励物品下拉从物品表拿数据（%d 项 / 表 %d 行）" % [
					_itemOpt.item_count if _itemOpt != null else 0, _itemsCount])
			(_rewardRow.get_meta("num") as SpinBox).value = 3.0
			var _overRows: Array = _panel.call("CollectChestRows")
			var _over: Array = (_overRows[0] as Dictionary).get("rewards", [])
			Check(_overRows.size() == 1 and _over.size() == 1
				and str((_over[0] as Dictionary).get("Type", "")) == "item"
				and not str((_over[0] as Dictionary).get("Id", "")).is_empty()
				and int((_over[0] as Dictionary).get("Value", 0)) == 3,
				"奖励按 Type/Id/Value 采集（数量 3）")
			var _removeReward := _rewardRow.get_child(_rewardRow.get_child_count() - 1) as Button
			_removeReward.pressed.emit()
			await get_tree().process_frame
			var _backRows: Array = _panel.call("CollectChestRows")
			Check(_rewardsBox.get_child_count() == 0
				and _backRows.size() == 1 and not (_backRows[0] as Dictionary).has("rewards"),
				"删光奖励 → 采集又回到不写 rewards")
		# 带奖励的行能回填（打开旧图时奖励清单恢复）。
		_panel.call("AddChestRow", {"chestId": "随机宝箱", "count": 2,
			"rewards": [{"Type": "item", "Id": "木材", "Value": 5}]})
		await get_tree().process_frame
		var _filledRows: Array = _panel.call("CollectChestRows")
		var _filled: Array = (_filledRows[1] as Dictionary).get("rewards", []) if _filledRows.size() > 1 else []
		Check(_filledRows.size() == 2 and _filled.size() == 1
			and str((_filled[0] as Dictionary).get("Id", "")) == "木材"
			and int((_filled[0] as Dictionary).get("Value", 0)) == 5,
			"带奖励的宝箱行可回填（木材 ×5）")
	# 组怪物：值下拉从敌人表拉，敌人 tag 可选。
	var _monsterOpt := OptionButton.new()
	_panel.call("FillGroupValueOption", _monsterOpt, "monster")
	var _enemyRows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://Assets/Config/data/enemies.json"))
	var _enemyCount := (_enemyRows as Array).size() if _enemyRows is Array else 0
	Check(_enemyCount > 0 and _monsterOpt.item_count >= _enemyCount,
		"组怪物下拉从敌人表拿数据（%d 项 / 表 %d 行）" % [_monsterOpt.item_count, _enemyCount])
	# 用当前敌人表真实存在的一行 tag 验下拉，不写死旧 tag（enemy_wolf 已被合并/改名）。
	var _firstTag := ""
	if _enemyCount > 0:
		var _er: Dictionary = _enemyRows[0]
		for _k in ["tag", "name", "id"]:
			_firstTag = str(_er.get(_k, "")).strip_edges()
			if not _firstTag.is_empty():
				break
	var _hasTag := false
	for _i in range(_monsterOpt.item_count):
		if str(_monsterOpt.get_item_metadata(_i)) == _firstTag:
			_hasTag = true
	Check(not _firstTag.is_empty() and _hasTag, "敌人身份出现在组怪物下拉（%s）" % _firstTag)
	_monsterOpt.free()

	# 精英页：数据编辑器新增「精英」表，组编辑器从它选队并展开成员。
	Check(not SCHEMA.GetTable("elites").is_empty(), "数据编辑器有精英表")
	var _eliteRows: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://Assets/Config/data/elites.json"))
	Check(_eliteRows is Array and not (_eliteRows as Array).is_empty(), "精英表有测试行")
	var _groups: Array = _panel.get("groups")
	var _eliteCheck := _panel.get("groupEliteCheck") as CheckBox
	var _elitePicker = _panel.get("groupElitePicker")
	Check(_eliteCheck != null and _elitePicker != null, "组编辑器有精英队勾选与精英选择器")
	var _eliteGroup: Dictionary = {}
	for _raw in _groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_enemy_hero_01":
			_eliteGroup = _raw
	# 当前世界模板不一定带测试精英组：从测试组数据文件注入内存再验，不改盘。
	if _eliteGroup.is_empty():
		var _fixture: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://Assets/Resources/MapData/groups.json"))
		if _fixture is Array:
			_panel.call("ApplyGroups", _fixture)
			await get_tree().process_frame
			_groups = _panel.get("groups")
			for _raw in _groups:
				if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_enemy_hero_01":
					_eliteGroup = _raw
	Check(not _eliteGroup.is_empty(), "能载入敌方英雄测试组（模板或测试夹具）")
	if _eliteCheck != null and _elitePicker != null and not _eliteGroup.is_empty():
		_panel.call("LoadGroupIntoEditor", "grp_enemy_hero_01")
		Check(_eliteCheck.button_pressed, "已有精英组自动识别为精英队")
		Check(str(_elitePicker.call("GetCurrent")) == "敌方英雄测试队",
			"精英选择器读回 敌方英雄测试队（%s）" % str(_elitePicker.call("GetCurrent")))
		var _monsters: Array = []
		var _leaders := 0
		for _raw in (_eliteGroup.get("elements", []) as Array):
			if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
				_monsters.append(_raw)
				if bool((_raw as Dictionary).get("teamLeader", false)):
					_leaders += 1
		Check(_monsters.size() == 4, "按精英数据展开 4 名成员（%d）" % _monsters.size())
		Check(_leaders == 1, "只有一名队长（%d）" % _leaders)
		var _okFields := true
		for _raw in _monsters:
			var _member: Dictionary = _raw
			if str(_member.get("teamKind", "")) != "elite" \
					or str(_member.get("teamId", "")) != "敌方英雄测试队" \
					or str(_member.get("engageMode", "")) != "passive":
				_okFields = false
		Check(_okFields, "成员写入精英/队伍/交战字段")
		var _elementList: Node = _panel.get("groupElementList")
		var _rowsVisible := _elementList.get_child_count() if _elementList != null else -1
		Check(_rowsVisible == 0, "精英组的怪物成员行不显示（%d）" % _rowsVisible)
		_eliteCheck.set_pressed_no_signal(false)
		_eliteCheck.toggled.emit(false)
		Check(str(_eliteGroup.get("eliteId", "")) == "", "关掉精英队清掉 elite_id")
		var _left := 0
		for _raw in (_eliteGroup.get("elements", []) as Array):
			if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
				_left += 1
		Check(_left == 0, "关掉精英队清掉怪物成员")
		_eliteCheck.set_pressed_no_signal(true)
		_eliteCheck.toggled.emit(true)
		var _again := 0
		_leaders = 0
		for _raw in (_eliteGroup.get("elements", []) as Array):
			if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
				_again += 1
				if bool((_raw as Dictionary).get("teamLeader", false)):
					_leaders += 1
		Check(_again == 4 and _leaders == 1,
			"重新勾上按精英数据展开（%d 人 / 队长 %d）" % [_again, _leaders])
	Finish()


func FindOptionButton(node: Node) -> OptionButton:
	if node is OptionButton:
		return node
	for _child in node.get_children():
		var _found := FindOptionButton(_child)
		if _found != null:
			return _found
	return null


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