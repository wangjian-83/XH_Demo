extends Node

## 组编辑面板探针（组库全量落组版）：headless 实例化 MapEditorPanel.tscn，验证
##   1) 组块节点齐全（遮挡块默认收起；占地一行字接线；「本图引用」UI 已撤）；
##   2) 组库装载 → 下拉/成员行，元素归一化（旧 dx/dy/fixed/width/height 剥掉）；
##   3) 盒子语义 UI：占地随成员自动算（加成员变大、删成员缩回），随机落位写进文案；
##   4) 固定位置开关：勾上显示 X/Y 并写 def.fixed/x/y，取消抹掉并隐藏；
##   5) 建筑行附加NPC下拉：首项（无附加）、选定写 element.npc、切 NPC 行重置；
##   6) 加/删成员行与 elements 同步、新建/删除组全程不崩；
##   7) 成员级定位：行内「定位」开关勾上写 element.x/y（组框内局部坐标）、X/Y 显示并可改，
##      取消抹掉隐藏——不勾 = 生成时盒内随机。

const PANEL_SCENE := preload("res://Addons/RandomMapEditor/MapEditorPanel.tscn")
## 组容量行尾的村庄规则提示（2026-11-24，面板常量的一部分）。
const CAPACITY_TAIL := "\n≥3 栋主建筑 = 村庄，盒内不刷野怪、怪物成员不刷；3 栋以下的野外组可带附加怪。"

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)


func Run() -> void:
	var _packed := load("res://Addons/RandomMapEditor/MapEditorPanel.tscn") as PackedScene
	Check(_packed != null, "面板 tscn 可加载")
	if _packed == null:
		Finish()
		return
	var _panel: Control = _packed.instantiate()
	add_child(_panel)
	await get_tree().process_frame

	Check(_panel.get_node_or_null("%GroupToggle") != null, "GroupToggle 节点存在")
	Check(_panel.get_node_or_null("%GroupBody") != null
		and not (_panel.get_node_or_null("%GroupBody") as VBoxContainer).visible,
		"组块默认收起（遮挡）")
	Check(_panel.get_node_or_null("%GroupSpawnList") == null
		and _panel.get_node_or_null("%AddGroupSpawnButton") == null, "本图引用 UI 已撤（组库即生成配置）")
	Check(_panel.get_node_or_null("%GroupFixCheck") != null
		and _panel.get_node_or_null("%GroupFixX") != null
		and _panel.get_node_or_null("%GroupFixY") != null, "固定位置开关与 X/Y 输入框都在")
	# X/Y 可见性跟当前选中组的「固定位置」开关走（当前模板第一组可能本身就是固定组）。
	var _firstDef: Dictionary = _panel.call("GroupDef", str(_panel.get("editingGroupId")))
	var _firstFixed := bool(_firstDef.get("fixed", false))
	Check(bool((_panel.get_node_or_null("%GroupFixX") as Control).visible) == _firstFixed
		and bool((_panel.get_node_or_null("%GroupFixY") as Control).visible) == _firstFixed,
		"X/Y 可见性跟随所选组的固定开关（fixed=%s）" % str(_firstFixed))
	Check(_panel.get_node_or_null("%GroupElementList") != null, "成员列表在")
	Check(_panel.groupCapacity != null
		and _panel.groupCapacity.get_parent() != null
		and _panel.groupCapacity.get_index() == _panel.groupElementList.get_index() - 1,
		"占地一行字由代码接进面板、插在成员列表上方")
	Check(_panel.get_node_or_null("%GroupWidthSpin") == null
		and _panel.get_node_or_null("%GroupHeightSpin") == null,
		"宽高输入框已撤（尺寸自动算）")

	# 组库装载：内容无关（样例可被用户删改），只要求至少一组且编辑器装载成功。
	Check(_panel.groupSelect.item_count >= 1, "组下拉有 %d 项" % _panel.groupSelect.item_count)
	var _groupId: String = _panel.SelectedGroupId()
	Check(not _groupId.is_empty() and _panel.GroupDef(_groupId).size() > 0,
		"首个组已选中并装载（%s）" % _groupId)
	_panel.LoadGroupIntoEditor(_groupId)
	await get_tree().process_frame
	var _def: Dictionary = _panel.GroupDef(_groupId)
	var _elements: Array = _def.get("elements", [])
	var _elementRows := 0
	for _child in _panel.groupElementList.get_children():
		if _child is Control and _child.has_meta("elementIndex"):
			_elementRows += 1
	Check(_elementRows == _elements.size(), "成员行 %d 条 = elements %d" % [_elementRows, _elements.size()])
	var _stale := 0
	for _raw in _elements:
		if _raw is Dictionary and ((_raw as Dictionary).has("dx") or (_raw as Dictionary).has("dy")
				or (_raw as Dictionary).has("fixed") or (_raw as Dictionary).has("width")
				or (_raw as Dictionary).has("height")):
			_stale += 1
	Check(_stale == 0 and not (_def.has("width") or _def.has("height")),
		"装载归一化：旧 dx/dy/fixed/width/height 已剥掉")

	# 盒子自动尺寸：占地 = Gen.GroupBoxSize（与生成器同一口径），一行字如实展示。
	var _box0: Vector2i = _panel.GEN.GroupBoxSize(_def, _panel.groupShapes)
	Check(str(_panel.groupCapacity.text)
		== ("成员 %d · 占地 %d×%d（随成员自动；定位成员按组框内局部坐标落位，其余盒内随机）" % [_elements.size(), _box0.x, _box0.y]) + CAPACITY_TAIL,
		"占地一行字正确（%s）" % str(_panel.groupCapacity.text))

	# 固定位置开关：勾上 → X/Y 显示并写 def.fixed；改 X/Y → 写进组定义；取消 → 全抹掉。
	var _fixCheck: CheckBox = _panel.get_node("%GroupFixCheck")
	var _fixX: SpinBox = _panel.get_node("%GroupFixX")
	var _fixY: SpinBox = _panel.get_node("%GroupFixY")
	_fixCheck.button_pressed = true
	await get_tree().process_frame
	Check(bool(_def.get("fixed", false)) and _fixX.visible and _fixY.visible,
		"勾固定位置 → X/Y 显示、def.fixed=true")
	_fixX.value = 12.0
	_fixY.value = 34.0
	await get_tree().process_frame
	Check(int(_def.get("x", -1)) == 12 and int(_def.get("y", -1)) == 34, "X/Y 写进组定义")
	_fixCheck.button_pressed = false
	await get_tree().process_frame
	Check(not bool(_def.get("fixed", false)) and not _def.has("x") and not _def.has("y")
		and not _fixX.visible and not _fixY.visible, "取消固定 → x/y 抹掉、X/Y 隐藏")

	# 加/删成员：加 → elements 与行各 +1、占地一行字跟着变大；删 → 全部缩回。
	var _members0 := _elements.size()
	_panel.AddGroupElementMember()
	await get_tree().process_frame
	Check(_elements.size() == _members0 + 1, "加成员 → elements +1（实测 %d）" % _elements.size())
	var _rows1 := 0
	for _child in _panel.groupElementList.get_children():
		if _child is Control and _child.has_meta("elementIndex"):
			_rows1 += 1
	Check(_rows1 == _members0 + 1, "加成员 → 行跟着长（实测 %d）" % _rows1)
	# 新成员默认「任意」（对象为 null，生成时随机挑）；行下拉首项就是它。
	var _newRow: Control = null
	for _child in _panel.groupElementList.get_children():
		if _child is Control and int(_child.get_meta("elementIndex", -1)) == _elements.size() - 1:
			_newRow = _child
	var _anyDefault := false
	var _anyOptionFirst := false
	if _newRow != null:
		# 行结构：VBox（主行 HBox + 建筑附加子行）；下拉都在主行里。
		for _grandchild in _newRow.get_child(0).get_children():
			if _grandchild is OptionButton and _grandchild.item_count > 0 \
					and str(_grandchild.get_item_metadata(0)) == "":
				_anyOptionFirst = true
				_anyDefault = _grandchild.selected == 0
	Check(_anyOptionFirst, "对象下拉首项是「任意」（空元数据）")
	Check(_anyDefault, "新成员默认选「任意」")
	var _box1: Vector2i = _panel.GEN.GroupBoxSize(_def, _panel.groupShapes)
	Check(str(_panel.groupCapacity.text)
		== ("成员 %d · 占地 %d×%d（随成员自动；定位成员按组框内局部坐标落位，其余盒内随机）" % [_elements.size(), _box1.x, _box1.y]) + CAPACITY_TAIL,
		"占地一行字随成员更新（%s）" % str(_panel.groupCapacity.text))
	_panel.RemoveGroupElement(_elements.size() - 1)
	await get_tree().process_frame
	Check(_elements.size() == _members0
		and str(_panel.groupCapacity.text)
			== ("成员 %d · 占地 %d×%d（随成员自动；定位成员按组框内局部坐标落位，其余盒内随机）" % [_elements.size(), _box0.x, _box0.y]) + CAPACITY_TAIL,
		"删成员 → elements 回落、占地缩回（%s）" % str(_panel.groupCapacity.text))

	# 附加NPC + 房间（建筑行专属）：建筑行四个下拉（种类/对象/附加NPC/房间），首项都读数据；
	# 选附加写 element.npc、子行出现并可定位（npc_x/npc_y）；取消附加 → 定位抹掉、子行收起；
	# 选房间写 element.scene_id、回首项抹掉。切 NPC 行时对象重置为「任意」、不继承附加与房间。
	_panel.AddGroupElementMember()
	await get_tree().process_frame
	var _newIndex := _elements.size() - 1
	var _bRow := FindElementRow(_panel, _newIndex)
	if _bRow == null:
		Check(false, "新建筑行可找到")
	else:
		var _opts: Array = []
		for _grandchild in _bRow.get_child(0).get_children():
			if _grandchild is OptionButton:
				_opts.append(_grandchild)
		Check(_opts.size() == 4, "建筑行四下拉（种类/对象/附加NPC/房间）")
		if _opts.size() == 4:
			var _attachOpt: OptionButton = _opts[2]
			var _roomOpt: OptionButton = _opts[3]
			Check(_attachOpt.item_count >= 1 and str(_attachOpt.get_item_metadata(0)) == "",
				"附加NPC下拉首项（无附加）")
			Check(_roomOpt.item_count >= 1 and str(_roomOpt.get_item_metadata(0)) == "",
				"房间下拉首项（读建筑数据）")
			if _attachOpt.item_count > 1:
				_attachOpt.select(1)
				_attachOpt.item_selected.emit(1)
				var _last: Dictionary = _elements[_newIndex]
				Check(str(_last.get("npc", "")) == str(_attachOpt.get_item_metadata(1)),
					"选附加NPC → 写进建筑元素 npc 字段")
				# 附加NPC定位子行：选了附加就显示；勾上写 npc_x/npc_y（组框内局部坐标）。
				var _subRow: Control = _bRow.get_child(1) if _bRow.get_child_count() > 1 else null
				Check(_subRow != null and _subRow.visible, "选附加NPC → 附加定位子行显示")
				if _subRow != null:
					var _aFix: CheckBox = null
					var _aSpins: Array = []
					for _sc in _subRow.get_children():
						if _sc is CheckBox:
							_aFix = _sc
						elif _sc is SpinBox:
							_aSpins.append(_sc)
					Check(_aFix != null and _aSpins.size() == 2, "附加定位子行带开关与 X/Y")
					Check(_aFix != null and not bool(_aFix.button_pressed)
						and not (_aSpins[0] as Control).visible, "附加NPC默认贴建筑（不勾、X/Y 隐藏）")
					_aFix.button_pressed = true
					await get_tree().process_frame
					Check(_elements[_newIndex].has("npcX") and _elements[_newIndex].has("npcY")
						and (_aSpins[0] as Control).visible, "勾附加定位 → element 写 npc_x/npc_y")
					(_aSpins[0] as SpinBox).value = 6.0
					(_aSpins[1] as SpinBox).value = 1.0
					await get_tree().process_frame
					Check(int(_elements[_newIndex].get("npcX", -1)) == 6
						and int(_elements[_newIndex].get("npcY", -1)) == 1,
						"附加局部坐标写进元素（6,1）")
					# 取消附加：定位字段一并抹掉、子行收起。
					_attachOpt.select(0)
					_attachOpt.item_selected.emit(0)
					await get_tree().process_frame
					var _cleared: Dictionary = _elements[_newIndex]
					Check(not _cleared.has("npc") and not _cleared.has("npcX")
						and not _cleared.has("npcY") and _subRow.visible == false,
						"取消附加 → npc/npc_x/npc_y 抹掉、子行收起")
			if _roomOpt.item_count > 1:
				_roomOpt.select(1)
				_roomOpt.item_selected.emit(1)
				await get_tree().process_frame
				Check(str(_elements[_newIndex].get("sceneId", "")).ends_with("RoomDefault.tscn"),
					"选房间 → element 写 scene_id")
				_roomOpt.select(0)
				_roomOpt.item_selected.emit(0)
				await get_tree().process_frame
				Check(not _elements[_newIndex].has("sceneId"),
					"房间回首项 → scene_id 抹掉（读建筑数据）")
		_panel.SetGroupElementKind(_newIndex, "npc")
		await get_tree().process_frame
		var _flipped: Dictionary = _elements[_newIndex]
		Check(str(_flipped.get("kind", "")) == "npc" and str(_flipped.get("npc", "")) == ""
			and not _flipped.has("variant") and not _flipped.has("sceneId"),
			"建筑→NPC：对象重置为「任意」、不继承附加与房间")
		var _npcRow := FindElementRow(_panel, _newIndex)
		var _npcOpts: Array = []
		if _npcRow != null:
			for _grandchild in _npcRow.get_child(0).get_children():
				if _grandchild is OptionButton:
					_npcOpts.append(_grandchild)
		Check(_npcOpts.size() == 4, "NPC 行四下拉（种类/对象/AI/事件）")
		if _npcOpts.size() == 4:
			var _aiOpt: OptionButton = _npcOpts[2]
			var _dlgOpt: OptionButton = _npcOpts[3]
			Check(_aiOpt.item_count >= 1 and str(_aiOpt.get_item_metadata(0)) == ""
				and _aiOpt.item_count > 1, "AI 下拉首项（读角色数据）、有树可选")
			Check(_dlgOpt.item_count >= 1 and str(_dlgOpt.get_item_metadata(0)) == ""
				and _dlgOpt.item_count > 1, "事件下拉首项（读角色数据）、有对话可选")
			_aiOpt.select(1)
			_aiOpt.item_selected.emit(1)
			_dlgOpt.select(1)
			_dlgOpt.item_selected.emit(1)
			await get_tree().process_frame
			Check(str(_elements[_newIndex].get("ai", "")) == str(_aiOpt.get_item_metadata(1))
				and str(_elements[_newIndex].get("dialogue", "")) == str(_dlgOpt.get_item_metadata(1)),
				"选 AI/事件 → 写进元素")
			_aiOpt.select(0)
			_aiOpt.item_selected.emit(0)
			_dlgOpt.select(0)
			_dlgOpt.item_selected.emit(0)
			await get_tree().process_frame
			Check(not _elements[_newIndex].has("ai") and not _elements[_newIndex].has("dialogue"),
				"AI/事件回首项 → 抹掉（读角色数据）")
	_panel.RemoveGroupElement(_newIndex)
	await get_tree().process_frame
	Check(_elements.size() == _members0, "附加NPC测试成员已删，elements 回落")

	# 成员级定位（组框内局部坐标）：新行默认不勾（盒内随机、X/Y 隐藏）；
	# 勾上 → element 写 x/y、X/Y 显示；改 X → 写进元素；取消 → x/y 抹掉、X/Y 隐藏。
	_panel.AddGroupElementMember()
	await get_tree().process_frame
	var _localIndex := _elements.size() - 1
	var _lRow := FindElementRow(_panel, _localIndex)
	if _lRow == null:
		Check(false, "局部定位测试行可找到")
	else:
		var _fixBtn: CheckBox = null
		var _spins: Array = []
		# 只扫主行（get_child(0)）：建筑行的附加定位子行有自己的一套，别混进来。
		for _grandchild in _lRow.get_child(0).get_children():
			if _grandchild is CheckBox:
				_fixBtn = _grandchild
			elif _grandchild is SpinBox:
				_spins.append(_grandchild)
		Check(_fixBtn != null and _spins.size() == 2, "成员行带定位开关与 X/Y 输入框")
		Check(_fixBtn != null and not bool(_fixBtn.button_pressed)
			and (_spins[0] as Control).visible == false and (_spins[1] as Control).visible == false,
			"新成员默认盒内随机（不勾、X/Y 隐藏）")
		if _fixBtn != null and _spins.size() == 2:
			_fixBtn.button_pressed = true
			await get_tree().process_frame
			var _lelem: Dictionary = _elements[_localIndex]
			Check(_lelem.has("x") and _lelem.has("y") and (_spins[0] as Control).visible
				and (_spins[1] as Control).visible, "勾定位 → element 写 x/y、X/Y 显示")
			(_spins[0] as SpinBox).value = 3.0
			(_spins[1] as SpinBox).value = 5.0
			await get_tree().process_frame
			Check(int(_elements[_localIndex].get("x", -1)) == 3
				and int(_elements[_localIndex].get("y", -1)) == 5, "局部 X/Y 写进元素（3,5）")
			_fixBtn.button_pressed = false
			await get_tree().process_frame
			var _lelem2: Dictionary = _elements[_localIndex]
			Check(not _lelem2.has("x") and not _lelem2.has("y")
				and not (_spins[0] as Control).visible and not (_spins[1] as Control).visible,
				"取消定位 → x/y 抹掉、X/Y 隐藏（回到盒内随机）")
	_panel.RemoveGroupElement(_localIndex)
	await get_tree().process_frame
	Check(_elements.size() == _members0, "局部定位测试成员已删，elements 回落")

	# 新建组：id 唯一、自动选中、成员清空；删除后回原组。
	_panel.OnGroupNew()
	await get_tree().process_frame
	var _newId: String = _panel.SelectedGroupId()
	Check(not _newId.is_empty() and _newId != _groupId
		and _panel.GroupDef(_newId).size() > 0, "新建组生效（%s）" % _newId)
	Check(_panel.groupElementList.get_child_count() == 0, "新建组成员清空")
	_panel.OnGroupDelete()
	await get_tree().process_frame
	Check(_panel.GroupDef(_newId).is_empty(), "删除组生效")
	Check((_panel.GroupDef(_groupId).get("elements", []) as Array).size() == _elements.size(),
		"原组未受波及")

	# 折叠开关：点一下展开，再点收起。
	var _toggle: Button = _panel.get_node("%GroupToggle")
	_toggle.emit_signal("pressed")
	await get_tree().process_frame
	Check((_panel.get_node("%GroupBody") as VBoxContainer).visible, "折叠开关可展开")
	_toggle.emit_signal("pressed")
	await get_tree().process_frame
	Check(not (_panel.get_node("%GroupBody") as VBoxContainer).visible, "折叠开关可收起")

	_panel.queue_free()
	Finish()


func FindElementRow(panel: Control, index: int) -> Control:
	for _child in panel.groupElementList.get_children():
		if _child is Control and _child.has_meta("elementIndex") \
				and int(_child.get_meta("elementIndex")) == index:
			return _child
	return null


func Finish() -> void:
	print("PROBE npc_group_panel done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)
