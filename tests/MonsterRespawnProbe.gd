extends Node

## 刷怪·编辑器字段探针（施工清单第 1 步：编辑器字段）。
## 验证：模板级默认刷新频率 + 必刷/允许清单行覆盖 + 组内怪物行覆盖，写盘口径与回读齐全。
## 只走真实面板实例与真实收集/回填函数（_apply_content_mode_data / _collect_* / _apply_params_to_map），
## 断言落在内存字典上，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterRespawnProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _script: Script = load("res://Addons/RandomMapEditor/MapEditorPanel.gd")
	Check(_script != null, "面板脚本可解析")
	var _packed := load("res://Addons/RandomMapEditor/MapEditorPanel.tscn") as PackedScene
	Check(_packed != null, "面板场景可解析")
	if _packed == null or _script == null:
		Finish()
		return
	var _panel: Node = _packed.instantiate()
	add_child(_panel)
	await get_tree().process_frame

	# 1) 模板级字段：节点在、默认 0 = 不补。
	# 注意：面板打开会读当前地图模板（world.json 可能已带自定义值），
	# 先按"空模板"回读一次，断言的才是字段默认口径。
	_panel.call("ApplyContentModeData", {})
	var _spin := _panel.get_node_or_null("%MonsterRespawnSpin") as SpinBox
	Check(_spin != null, "默认刷新频率输入框存在")
	if _spin == null:
		Finish()
		return
	Check(int(_spin.value) == 0, "默认刷新频率默认 0 = 不补")

	# 2) 回读：模板 JSON 带 monster_respawn_days 能读回；旧模板无字段回 0。
	_panel.call("ApplyContentModeData", {"contentMode": "random", "monsterRespawnDays": 7})
	Check(int(_spin.value) == 7, "monster_respawn_days=7 回读")
	_panel.call("ApplyContentModeData", {})
	Check(int(_spin.value) == 0, "旧模板无字段回 0（不补）")
	_spin.value = 5.0

	# 3) 必刷清单行：覆盖写回；0 = 跟默认不写键。
	var _fixedList := _panel.get_node_or_null("%FixedMonsterList") as VBoxContainer
	if _fixedList != null:
		for _child in _fixedList.get_children():
			_fixedList.remove_child(_child)
			_child.queue_free()
	_panel.call("AddFixedMonsterRow",
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 4,
			"countMin": 1, "countMax": 2, "respawnDays": 3})
	_panel.call("AddFixedMonsterRow",
		{"enemyId": "无面剑主", "levelMin": 7, "levelMax": 7,
			"countMin": 1, "countMax": 1})
	var _fixed: Array = _panel.call("CollectFixedMonsters")
	Check(_fixed.size() == 2, "必刷两行收集")
	if _fixed.size() == 2:
		Check(int((_fixed[0] as Dictionary).get("respawnDays", 0)) == 3,
			"必刷行覆盖 respawn_days=3 写回")
		Check(not (_fixed[1] as Dictionary).has("respawnDays"),
			"必刷行 0 = 跟默认，不写键")

	# 4) 允许清单行：同口径。
	var _rosterList := _panel.get_node_or_null("%MonsterRosterList") as VBoxContainer
	if _rosterList != null:
		for _child in _rosterList.get_children():
			_rosterList.remove_child(_child)
			_child.queue_free()
	_panel.call("AddRosterRow",
		{"enemyId": "麒麟", "levelMin": 3, "levelMax": 6,
			"countMin": 1, "countMax": 2, "respawnDays": 9})
	_panel.call("AddRosterRow",
		{"enemyId": "enemySlime", "levelMin": 1, "levelMax": 2,
			"countMin": 2, "countMax": 4})
	var _roster: Array = _panel.call("CollectMonsterRoster")
	Check(_roster.size() == 2, "允许两行收集")
	if _roster.size() == 2:
		Check(int((_roster[0] as Dictionary).get("respawnDays", 0)) == 9,
			"允许行覆盖 respawn_days=9 写回")
		Check(not (_roster[1] as Dictionary).has("respawnDays"),
			"允许行 0 = 跟默认，不写键")

	# 5) 写盘口径：_apply_params_to_map 落 monster_respawn_days（模板级始终写，含 0）。
	_panel.call("ApplyParamsToMap")
	var _saved: Dictionary = _panel.get("map")
	Check(_saved.has("monsterRespawnDays") and int(_saved.get("monsterRespawnDays", -1)) == 5,
		"写盘字段 monster_respawn_days=5")

	# 6) 整链路：保存出来的字典喂回新面板实例，默认频率与行覆盖原样恢复。
	var _panel2: Node = _packed.instantiate()
	add_child(_panel2)
	await get_tree().process_frame
	_panel2.call("ApplyContentModeData", _saved)
	var _spin2 := _panel2.get_node_or_null("%MonsterRespawnSpin") as SpinBox
	Check(_spin2 != null and int(_spin2.value) == 5, "整链路：默认频率 5 回读")
	var _fixed2: Array = _panel2.call("CollectFixedMonsters")
	Check(_fixed2.size() == 2
		and int((_fixed2[0] as Dictionary).get("respawnDays", 0)) == 3
		and not (_fixed2[1] as Dictionary).has("respawnDays"),
		"整链路：必刷行覆盖原样恢复")
	var _roster2: Array = _panel2.call("CollectMonsterRoster")
	Check(_roster2.size() == 2
		and int((_roster2[0] as Dictionary).get("respawnDays", 0)) == 9,
		"整链路：允许行覆盖原样恢复")

	# 7) 组内怪物行：真实行构建 + 真实 _groups 存储链（元素引用自 _groups）。
	_panel.set("groups", [{"id": "grp_probe", "elements": [
		{"kind": "monster", "enemy": "白泽", "level": 3, "respawnDays": 4},
	]}])
	_panel.set("editingGroupId", "grp_probe")
	var _elements: Array = _panel.call("GroupElementsArray")
	_panel.call("AddGroupElementRow", _elements[0], 0)
	await get_tree().process_frame
	var _groupList := _panel.get_node_or_null("%GroupElementList") as VBoxContainer
	Check(_groupList != null and _groupList.get_child_count() >= 1, "组怪行已构建")
	var _respawnSpin := FindRespawnSpin(_groupList)
	Check(_respawnSpin != null, "组怪行有刷新频率输入框（天）")
	if _respawnSpin != null:
		Check(int(_respawnSpin.value) == 4, "组怪行 respawn_days=4 回填")
		_respawnSpin.value = 6.0
		Check(int(_elements[0].get("respawnDays", -1)) == 6, "组怪行改 6 写回元素")
		_respawnSpin.value = 0.0
		Check(not (_elements[0] as Dictionary).has("respawnDays"),
			"组怪行 0 = 跟默认，元素抹键")
		Check(int(_elements[0].get("level", -1)) == 3, "组怪行等级不受影响")

	# 8) 单区基数（公式怪底数）：默认 2；回读/写盘齐全。
	var _baseSpin := _panel.get_node_or_null("%MonsterBaseSpin") as SpinBox
	Check(_baseSpin != null, "单区基数输入框存在")
	if _baseSpin != null:
		Check(int(_baseSpin.value) == 2, "单区基数默认 2（公式原口径）")
		_panel.call("ApplyContentModeData", {"monsterBase": 5})
		Check(int(_baseSpin.value) == 5, "monster_base=5 回读")
		_panel.call("ApplyContentModeData", {})
		Check(int(_baseSpin.value) == 2, "旧模板无字段回 2")
		_baseSpin.value = 4.0
		_panel.call("ApplyParamsToMap")
		var _baseMap: Dictionary = _panel.get("map")
		Check(int(_baseMap.get("monsterBase", -1)) == 4, "写盘字段 monster_base=4")

	# 9) 遭遇回合上限：默认 0（不限）；回读/写盘齐全。
	var _roundsSpin := _panel.get_node_or_null("%MonsterBattleRoundSpin") as SpinBox
	Check(_roundsSpin != null, "遭遇回合上限输入框存在")
	if _roundsSpin != null:
		Check(int(_roundsSpin.value) == 0, "遭遇回合上限默认 0（不限）")
		_panel.call("ApplyContentModeData", {"monsterBattleRounds": 5})
		Check(int(_roundsSpin.value) == 5, "monster_battle_rounds=5 回读")
		_panel.call("ApplyContentModeData", {})
		Check(int(_roundsSpin.value) == 0, "旧模板无字段回 0（不限）")
		_roundsSpin.value = 3.0
		_panel.call("ApplyParamsToMap")
		var _roundsMap: Dictionary = _panel.get("map")
		Check(int(_roundsMap.get("monsterBattleRounds", -1)) == 3, "写盘字段 monster_battle_rounds=3")

	Finish()


## 在组元素行里找后缀是「天」的那个 SpinBox（刷新频率）；等级框前缀是 Lv，不会撞。
func FindRespawnSpin(root: Node) -> SpinBox:
	if root is SpinBox and (root as SpinBox).suffix == "天":
		return root as SpinBox
	for _child in root.get_children():
		var _found := FindRespawnSpin(_child)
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
