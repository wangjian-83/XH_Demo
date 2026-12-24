extends Node

## 规则表（关系）数据编辑器探针：
##   1) 关系表已进 DataSchema, 能按单例表加载, 不报读取失败;
##   2) 值轴专用表单能建: 轴行 + 事件行全部是控件(下拉 / 数值 / 删除), 没有 JSON 输入框;
##   3) 改一条轴参数 / 加一条轴 / 加一条事件, 内存数据跟着变并标脏;
##   4) 保存链路写盘回读一致, 真实表不被改动(用临时目录副本)。
## 运行: Godot --headless --path . --script res://tests/DataEditorAxisProbe.gd

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probeAxisEditor"
const TMP_TYPES := "user://probeAxisEditorTypes.json"

var passCount := 0
var fail := 0
var firstFail := ""
var page: Control = null


func _ready() -> void:
	RemoveDir(TMP_DIR)
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	for _file in DirAccess.get_files_at(SRC_DIR):
		if _file.ends_with(".json") and not _file.ends_with(".bak"):
			DirAccess.copy_absolute(SRC_DIR.path_join(_file), TMP_DIR.path_join(_file))
	Run.call_deferred()


func Run() -> void:
	# 1) schema 登记
	var _ids: Array = SCHEMA.TableIds()
	Check(_ids.has("valueAxes") and not _ids.has("needs") and not _ids.has("profileAxes")
		and not _ids.has("memories"),
		"规则库只剩关系与知识（%s）" % str([_ids.has("valueAxes"), _ids.has("needs"),
			_ids.has("profileAxes"), _ids.has("memories")]))
	var _table: Dictionary = SCHEMA.GetTable("valueAxes")
	Check(str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE, "valueAxes 是单例表")
	Check(str(_table.get("editor", "")) == "axis", "valueAxes 走值轴专用表单")
	# 2) 面板加载临时目录副本
	RemoveFile(TMP_TYPES)
	page = PAGE_SCRIPT.new() as Control
	page.set("fieldTypesPath", TMP_TYPES)
	add_child(page)
	await get_tree().process_frame
	page.get("store").baseDir = TMP_DIR
	page.call("LoadStore", "valueAxes")
	await get_tree().process_frame
	Check(page.call("DebugSelectTable", "valueAxes"), "选中 valueAxes 表")
	await get_tree().process_frame
	Check(not page.get("store").loadErrors.has("valueAxes"), "valueAxes 读取无错")
	# 3) 页签：感受 / 行为 二选一显示
	var _tabAxis := FindButton(page.get("formFooter"), "感受维度（参数 · 4）")
	var _tabEvent := FindButton(page.get("formFooter"), "行为（数据 · 7）")
	Check(_tabAxis != null and _tabEvent != null, "底栏有感受/行为两个页签（固定）")
	Check(page.get("ruleTab") == "events", "默认显示行为页")
	Check(FindButton(page.get("formFooter"), "添加行为") != null
		and FindButton(page.get("formFooter"), "添加维度") == null,
		"行为页只显示添加行为, 不显示添加维度")
	# 切到感受页
	(_tabAxis as Button).pressed.emit()
	await get_tree().process_frame
	Check(page.get("ruleTab") == "axis", "点感受页签后切到参数页")
	Check(FindButton(page.get("formFooter"), "添加维度") != null
		and FindButton(page.get("formFooter"), "添加行为") == null,
		"参数页只显示添加维度, 不显示添加行为")
	var _controls := CountControls(page.get("form"))
	Check(int(_controls.get("option", 0)) >= 1, "轴行有方向下拉（%d 个）" % int(_controls.get("option", 0)))
	Check(int(_controls.get("spin", 0)) >= 4, "轴参数与事件数值都是数值框（%d 个）" % int(_controls.get("spin", 0)))
	Check(int(_controls.get("button", 0)) >= 3, "有添加轴/添加事件/删除按钮（%d 个）" % int(_controls.get("button", 0)))
	Check(int(_controls.get("textedit", 0)) == 0 and int(_controls.get("codeedit", 0)) == 0,
		"表单里没有多行 JSON 输入框")
	# 3b) 初始关系页签（只有关系库表有）：仿 F10 三栏图编辑器
	#     左 NPC 列表（点选原NPC）/ 中画布（原NPC 固定节点 + 关系节点, 节点内下拉选 NPC, 自动连线, 可拖拽缩放）
	#     / 右参数面板（点关系节点后逐轴改数值）；选中关系节点按 Del 删除
	var _seedRules: Dictionary = page.get("store").GetData("valueAxes")
	var _seedsDict: Dictionary = _seedRules.get("seeds", {})
	var _seedFirstPair := ""
	var _seedTab := FindButton(page.get("formFooter"), "初始关系（数据 · %d）" % _seedsDict.size())
	Check(_seedTab != null, "底栏有初始关系页签（数据 · %d）" % _seedsDict.size())
	if _seedTab != null:
		(_seedTab as Button).pressed.emit()
		await get_tree().process_frame
		Check(page.get("ruleTab") == "seeds", "点初始关系页签后切到初始关系页")
		var _npcList: ItemList = page.get("seedNpcList")
		var _canvas: Control = page.get("seedCanvas")
		Check(_npcList != null and _canvas != null, "初始关系页有左 NPC 列表与中画布")
		Check(_npcList != null and _npcList.item_count >= 2,
			"左栏纵向列出人物表 NPC（%d 个）" % (_npcList.item_count if _npcList != null else 0))
		# 四类角色范围都进原NPC 候选（受控角色 / NPC / 怪与精英）
		var _metaSeen: Array = []
		if _npcList != null:
			for _i in range(_npcList.item_count):
				_metaSeen.append(str(_npcList.get_item_metadata(_i)))
		var _kindHits := {"player": false, "monster": false}
		for _rawRole in ROLE_SCOPE.Roles():
			var _role: Dictionary = _rawRole
			var _rk := str(_role.get("kind", ""))
			if _kindHits.has(_rk) and _metaSeen.has(str(_role.get("key", ""))):
				_kindHits[_rk] = true
		Check(bool(_kindHits["player"]) and bool(_kindHits["monster"]),
			"原NPC 候选含玩家角色与怪/精英（player=%s monster=%s）"
				% [str(_kindHits["player"]), str(_kindHits["monster"])])
		Check(FindButton(page.get("form"), "添加节点") != null, "面板上有「添加节点」按钮")
		Check(FindButton(page.get("formFooter"), "添加初始关系") == null
			and FindButton(page.get("formFooter"), "添加行为") == null
			and FindButton(page.get("formFooter"), "添加维度") == null,
			"初始关系页底栏不再有添加按钮（添加节点在面板上）")
		var _seedControls := CountControls(page.get("form"))
		Check(int(_seedControls.get("textedit", 0)) == 0 and int(_seedControls.get("codeedit", 0)) == 0,
			"初始关系页没有多行 JSON 输入框")
		# 找一个在 seeds 里已有关系的 NPC 当原NPC
		var _holderPick := ""
		var _targetPick := ""
		for _rawKey in _seedsDict.keys():
			var _pk := str(_rawKey)
			var _sepAt := _pk.find(">")
			if _sepAt > 0:
				_holderPick = _pk.substr(0, _sepAt)
				_targetPick = _pk.substr(_sepAt + 1)
				_seedFirstPair = _pk
				break
		if _npcList != null and not _holderPick.is_empty():
			var _listIndex := -1
			for _i in range(_npcList.item_count):
				if str(_npcList.get_item_metadata(_i)) == _holderPick:
					_listIndex = _i
					break
			Check(_listIndex >= 0, "左栏 NPC 列表里能找到 %s" % _holderPick)
			if _listIndex >= 0:
				_npcList.select(_listIndex)
				_npcList.item_selected.emit(_listIndex)
				await get_tree().process_frame
				await get_tree().process_frame
			Check(page.get("seedNpcId") == _holderPick, "左栏点 NPC → 成为原NPC（%s）" % str(page.get("seedNpcId")))
			Check((page.get("seedPicks") as Dictionary).has(_targetPick),
				"原NPC 的关系节点带 NPC 下拉（%s）" % _targetPick)
			# 画布命中 + 点节点 → 选中, 右栏出现该节点与原NPC 的关系参数
			var _targetRect: Rect2 = page.call("SeedNodeScreenRect", _targetPick)
			Check(page.call("SeedNodeAt", _targetRect.get_center()) == _targetPick, "画布节点命中测试返回关系节点")
			var _click := InputEventMouseButton.new()
			_click.button_index = MOUSE_BUTTON_LEFT
			_click.pressed = true
			_click.position = _targetRect.get_center()
			page.call("OnSeedCanvasInput", _click)
			await get_tree().process_frame
			Check(page.get("seedSelectedTarget") == _targetPick,
				"点关系节点 → 选中（%s）" % str(page.get("seedSelectedTarget")))
			var _detailSpins := CountControls(page.get("seedDetailBox"))
			Check(int(_detailSpins.get("spin", 0)) >= 4,
				"右栏参数面板纵向逐轴数值框（%d 个）" % int(_detailSpins.get("spin", 0)))
			# 改「怨气」→ 落数据
			var _firstRow: Dictionary = _seedsDict[_seedFirstPair]
			var _seedSpin := FindSpinFor(page.get("seedDetailBox"), "怨气")
			Check(_seedSpin != null, "右栏参数面板有「怨气」数值框")
			if _seedSpin != null:
				(_seedSpin as SpinBox).value = 77.0
				Check(is_equal_approx(float(_firstRow.get("grudge", -1.0)), 77.0),
					"改初始关系怨气 → 落进数据（%s）" % str(_firstRow.get("grudge")))
			# 拖拽：关系节点能拖, 原NPC 不能拖
			var _pairKeyFirst := _holderPick + ">" + _targetPick
			var _posBefore: Vector2 = (page.get("seedNodePos") as Dictionary).get(_pairKeyFirst, Vector2.ZERO)
			var _dragDown := InputEventMouseButton.new()
			_dragDown.button_index = MOUSE_BUTTON_LEFT
			_dragDown.pressed = true
			_dragDown.position = _targetRect.get_center()
			page.call("OnSeedCanvasInput", _dragDown)
			var _dragMove := InputEventMouseMotion.new()
			_dragMove.relative = Vector2(30, 20)
			page.call("OnSeedCanvasInput", _dragMove)
			var _dragUp := InputEventMouseButton.new()
			_dragUp.button_index = MOUSE_BUTTON_LEFT
			_dragUp.pressed = false
			_dragUp.position = _targetRect.get_center() + Vector2(30, 20)
			page.call("OnSeedCanvasInput", _dragUp)
			var _posAfter: Vector2 = (page.get("seedNodePos") as Dictionary).get(_pairKeyFirst, Vector2.ZERO)
			Check(not _posAfter.is_equal_approx(_posBefore),
				"关系节点可拖拽（%s → %s）" % [str(_posBefore), str(_posAfter)])
			var _panBefore: Vector2 = page.get("seedPan")
			var _selfRect: Rect2 = page.call("SeedSelfScreenRect")
			var _selfDown := InputEventMouseButton.new()
			_selfDown.button_index = MOUSE_BUTTON_LEFT
			_selfDown.pressed = true
			_selfDown.position = _selfRect.get_center()
			page.call("OnSeedCanvasInput", _selfDown)
			var _selfMove := InputEventMouseMotion.new()
			_selfMove.relative = Vector2(40, 0)
			page.call("OnSeedCanvasInput", _selfMove)
			var _selfUp := InputEventMouseButton.new()
			_selfUp.button_index = MOUSE_BUTTON_LEFT
			_selfUp.pressed = false
			page.call("OnSeedCanvasInput", _selfUp)
			Check((page.get("seedPan") as Vector2).is_equal_approx(_panBefore), "原NPC 节点禁止拖拽（画布不平移）")
			# 中键拖拽：在原NPC 节点上按下也只平移画布, 不动节点
			var _panBeforeMid: Vector2 = page.get("seedPan")
			var _posBeforeMid: Vector2 = (page.get("seedNodePos") as Dictionary).get(_pairKeyFirst, Vector2.ZERO)
			var _midDown := InputEventMouseButton.new()
			_midDown.button_index = MOUSE_BUTTON_MIDDLE
			_midDown.pressed = true
			_midDown.position = _selfRect.get_center()
			page.call("OnSeedCanvasInput", _midDown)
			var _midMove := InputEventMouseMotion.new()
			_midMove.relative = Vector2(-24, 18)
			page.call("OnSeedCanvasInput", _midMove)
			var _midUp := InputEventMouseButton.new()
			_midUp.button_index = MOUSE_BUTTON_MIDDLE
			_midUp.pressed = false
			_midUp.position = _selfRect.get_center() + Vector2(-24, 18)
			page.call("OnSeedCanvasInput", _midUp)
			Check((page.get("seedPan") as Vector2).is_equal_approx(_panBeforeMid + Vector2(-24, 18)),
				"中键拖拽平移画布（%s → %s）" % [str(_panBeforeMid), str(page.get("seedPan"))])
			var _posAfterMid: Vector2 = (page.get("seedNodePos") as Dictionary).get(_pairKeyFirst, Vector2.ZERO)
			Check(_posAfterMid.is_equal_approx(_posBeforeMid), "中键拖拽不移动关系节点")
			var _panAfterMid: Vector2 = page.get("seedPan")
			var _midMove2 := InputEventMouseMotion.new()
			_midMove2.relative = Vector2(10, 10)
			page.call("OnSeedCanvasInput", _midMove2)
			Check((page.get("seedPan") as Vector2).is_equal_approx(_panAfterMid), "中键松开后移动鼠标不再平移")
			# 关系节点下拉换 NPC：键跟着改名, 数据保留, 再换回
			var _pickFirst: OptionButton = (page.get("seedPicks") as Dictionary).get(_targetPick)
			var _unusedId := ""
			var _unusedIdx := -1
			if _pickFirst != null:
				for _i in range(_pickFirst.item_count):
					var _meta := str(_pickFirst.get_item_metadata(_i))
					if _meta != _holderPick and _meta != _targetPick and not _seedsDict.has(_holderPick + ">" + _meta):
						_unusedId = _meta
						_unusedIdx = _i
						break
			Check(_unusedIdx >= 0, "下拉里有未用过的 NPC 可换")
			if _unusedIdx >= 0:
				_pickFirst.select(_unusedIdx)
				_pickFirst.item_selected.emit(_unusedIdx)
				await get_tree().process_frame
				await get_tree().process_frame
				Check(not _seedsDict.has(_pairKeyFirst) and _seedsDict.has(_holderPick + ">" + _unusedId),
					"关系节点下拉换 NPC → 键改名为 %s>%s" % [_holderPick, _unusedId])
				Check(is_equal_approx(float((_seedsDict[_holderPick + ">" + _unusedId] as Dictionary).get("grudge", -1.0)), 77.0),
					"换 NPC 后原数值保留（怨气 77）")
				var _pickBack: OptionButton = (page.get("seedPicks") as Dictionary).get(_unusedId)
				if _pickBack != null:
					for _i in range(_pickBack.item_count):
						if str(_pickBack.get_item_metadata(_i)) == _targetPick:
							_pickBack.select(_i)
							_pickBack.item_selected.emit(_i)
							break
					await get_tree().process_frame
					await get_tree().process_frame
				Check(_seedsDict.has(_pairKeyFirst), "换回原 NPC 后键恢复（%s）" % _pairKeyFirst)
			# 添加节点 → 新增一条空初始关系, 下拉默认取未用 NPC
			var _addNode := FindButton(page.get("form"), "添加节点")
			var _seedCountBefore := _seedsDict.size()
			if _addNode != null:
				_addNode.pressed.emit()
				await get_tree().process_frame
				await get_tree().process_frame
			Check(_seedsDict.size() == _seedCountBefore + 1,
				"点「添加节点」后初始关系 +1（%d → %d）" % [_seedCountBefore, _seedsDict.size()])
			var _addedTarget := str(page.get("seedSelectedTarget"))
			Check(not _addedTarget.is_empty() and _seedsDict.has(_holderPick + ">" + _addedTarget),
				"新加的关系节点自动连到原NPC（%s>%s）" % [_holderPick, _addedTarget])
			Check((page.get("seedPicks") as Dictionary).has(_addedTarget), "新关系节点自带 NPC 下拉")
			# 禁止重复：把新节点的下拉改成已存在的对象 → 拒绝, 数据不变
			var _addedPick: OptionButton = (page.get("seedPicks") as Dictionary).get(_addedTarget)
			if _addedPick != null:
				var _dupCount := _seedsDict.size()
				for _i in range(_addedPick.item_count):
					if str(_addedPick.get_item_metadata(_i)) == _targetPick:
						_addedPick.select(_i)
						_addedPick.item_selected.emit(_i)
						break
				await get_tree().process_frame
				Check(_seedsDict.size() == _dupCount and _seedsDict.has(_holderPick + ">" + _addedTarget),
					"关系节点选重复 NPC 被拒绝（数据不变）")
				# 选原NPC 自己也被拒绝（拒绝后会重建, 重新取下拉）
				_addedPick = (page.get("seedPicks") as Dictionary).get(_addedTarget)
				if _addedPick != null:
					for _i in range(_addedPick.item_count):
						if str(_addedPick.get_item_metadata(_i)) == _holderPick:
							_addedPick.select(_i)
							_addedPick.item_selected.emit(_i)
							break
					await get_tree().process_frame
				Check(_seedsDict.size() == _dupCount and _seedsDict.has(_holderPick + ">" + _addedTarget),
					"关系节点选原NPC 自己被拒绝（数据不变）")
			# Del 删除选中关系节点
			Check(page.get("seedSelectedTarget") == _addedTarget, "删除前选中的仍是新加的关系节点")
			var _delKey := InputEventKey.new()
			_delKey.keycode = KEY_DELETE
			_delKey.physical_keycode = KEY_DELETE
			_delKey.pressed = true
			page.call("_unhandled_key_input", _delKey)
			await get_tree().process_frame
			await get_tree().process_frame
			Check(_seedsDict.size() == _seedCountBefore and not _seedsDict.has(_holderPick + ">" + _addedTarget),
				"选中关系节点按 Del 删除（%d → %d）" % [_seedCountBefore + 1, _seedsDict.size()])
			Check(str(page.get("seedSelectedTarget")).is_empty(), "删除后选中清空")
			Check(not (page.get("seedPicks") as Dictionary).has(_addedTarget), "删除后节点下拉也移除")
		# 切回参数页（后面的步骤继续在参数页上做）
		var _backAxisTab := FindButton(page.get("formFooter"), "感受维度（参数 · 4）")
		Check(_backAxisTab != null, "切回参数页签按钮还在")
		if _backAxisTab != null:
			(_backAxisTab as Button).pressed.emit()
			await get_tree().process_frame
	# 3c) 衰减开关：好感轴默认不衰减（decay=false），打开后落数据，再关回去
	var _decayAff: Dictionary = (page.get("store").GetData("valueAxes").get("axes", {}) as Dictionary).get("affection", {})
	var _decayCheck := FindCheckButton(page.get("form"), "衰减")
	Check(_decayCheck != null, "轴行有衰减开关")
	if _decayCheck != null:
		Check(not bool(_decayAff.get("decay", true)), "好感轴默认不衰减（decay=false）")
		_decayCheck.button_pressed = true
		await get_tree().process_frame
		Check(bool(_decayAff.get("decay", false)), "打开衰减 → decay=true 落数据")
		_decayCheck.button_pressed = false
		await get_tree().process_frame
	# 4) 改数据: 走真实控件链路改「好感」上限, 内存跟着变
	var _rules: Dictionary = page.get("store").GetData("valueAxes")
	var _affection: Dictionary = (_rules.get("axes", {}) as Dictionary).get("affection", {})
	var _beforeMax := float(_affection.get("max", 0.0))
	var _spin := FindSpinFor(page.get("form"), "最大值")
	Check(_spin != null, "找到「最大值」数值框")
	if _spin != null:
		(_spin as SpinBox).value = 120.0
		Check(is_equal_approx(float(_affection.get("max", 0.0)), 120.0),
			"改最大值 100 → 120 落进数据（实际 %s）" % str(_affection.get("max")))
		Check((page.get("dirty") as Dictionary).has("valueAxes"), "改数据后标脏")
	# 5) 加一条轴: 点「添加轴」按钮
	var _axisCount := (_rules.get("axes", {}) as Dictionary).size()
	var _addAxis := FindButton(page.get("formFooter"), "添加维度")
	Check(_addAxis != null, "找到「添加维度」按钮")
	if _addAxis != null:
		(_addAxis as Button).pressed.emit()
		await get_tree().process_frame
		# 弹窗里填中文名并确认
		var _textDialog: AcceptDialog = page.get("textDialog")
		Check(_textDialog != null and _textDialog.visible, "添加维度弹出输入框")
		if _textDialog != null:
			(page.get("textDialogEdit") as LineEdit).text = "体力"
			_textDialog.confirmed.emit()
			await get_tree().process_frame
		Check((_rules.get("axes", {}) as Dictionary).size() == _axisCount + 1,
			"添加维度后维度数 +1（%d → %d）" % [_axisCount, (_rules.get("axes", {}) as Dictionary).size()])
		var _hasLabel := false
		for _rawDef in (_rules.get("axes", {}) as Dictionary).values():
			if _rawDef is Dictionary and str((_rawDef as Dictionary).get("label", "")) == "体力":
				_hasLabel = true
		Check(_hasLabel, "新轴中文名 = 体力（键名自动生成）")
	# 6) 事件增删：先删「重逢」再通过事件下拉加回来（切回行为页）
	var _tabEvent2 := FindButton(page.get("formFooter"), "行为（数据 · 7）")
	Check(_tabEvent2 != null, "切回行为页签按钮还在")
	if _tabEvent2 != null:
		(_tabEvent2 as Button).pressed.emit()
		await get_tree().process_frame
	var _eventCount := (_rules.get("events", {}) as Dictionary).size()
	var _removeEvent := FindEventDeleteButton(page.get("form"), "reunion")
	Check(_removeEvent != null, "找到「重逢」事件的删除按钮")
	if _removeEvent != null:
		(_removeEvent as Button).pressed.emit()
		await get_tree().process_frame
		var _confirm: ConfirmationDialog = page.get("confirmDialog")
		Check(_confirm != null and _confirm.visible, "删除事件弹确认框")
		if _confirm != null:
			_confirm.confirmed.emit()
			await get_tree().process_frame
		Check(not (_rules.get("events", {}) as Dictionary).has("reunion"),
			"删除事件后事件表里没有 reunion")
	var _addEvent := FindButton(page.get("formFooter"), "添加行为")
	Check(_addEvent != null, "找到「添加行为」按钮")
	if _addEvent != null:
		(_addEvent as Button).pressed.emit()
		await get_tree().process_frame
		# 弹窗里从事件下拉选「重逢」并确认
		var _eventDialog: AcceptDialog = page.get("eventPickDialog")
		Check(_eventDialog != null and _eventDialog.visible, "添加行为弹出行为下拉")
		if _eventDialog != null:
			var _pick: OptionButton = page.get("eventPickOption")
			var _found := false
			for _i in range(_pick.item_count):
				if str(_pick.get_item_metadata(_i)) == "reunion":
					_pick.select(_i)
					_found = true
					break
			Check(_found, "事件下拉里能选到「重逢」")
			_eventDialog.confirmed.emit()
			await get_tree().process_frame
		Check((_rules.get("events", {}) as Dictionary).size() == _eventCount,
			"加回行为后行为数回到 %d（实际 %d）" % [_eventCount,
				(_rules.get("events", {}) as Dictionary).size()])
	# 7) 保存链路: 写临时副本并回读
	var _save: Dictionary = page.get("store").SaveTable("valueAxes")
	Check(bool(_save.get("ok", false)), "valueAxes 保存成功（%s）" % str(_save))
	var _saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		TMP_DIR.path_join("valueAxes.json")))
	Check(_saved is Dictionary, "保存后可回读")
	if _saved is Dictionary:
		Check(is_equal_approx(float(((_saved as Dictionary).get("axes", {}) as Dictionary)
			.get("affection", {}).get("max", 0.0)), 120.0), "回读最大值 120")
		if not _seedFirstPair.is_empty() and (_saved as Dictionary).get("seeds", null) is Dictionary:
			var _savedSeedRow: Variant = ((_saved as Dictionary)["seeds"] as Dictionary).get(_seedFirstPair, null)
			Check(_savedSeedRow is Dictionary
				and is_equal_approx(float((_savedSeedRow as Dictionary).get("grudge", -1.0)), 77.0),
				"回读初始关系怨气 77（%s）" % str(_savedSeedRow))
	# 8) 真实表没被改
	var _real: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		SRC_DIR.path_join("valueAxes.json")))
	Check(_real is Dictionary and is_equal_approx(float(((_real as Dictionary).get("axes", {})
		as Dictionary).get("affection", {}).get("max", 0.0)), 100.0),
		"真实 valueAxes.json 未被改动（最大值仍 100）")
	Finish()


func CountControls(node: Node) -> Dictionary:
	var _out := {"spin": 0, "option": 0, "button": 0, "textedit": 0, "codeedit": 0, "line": 0}
	if node == null:
		return _out
	Walk(node, _out)
	return _out


func Walk(node: Node, out: Dictionary) -> void:
	if node is SpinBox:
		out["spin"] = int(out.get("spin", 0)) + 1
	elif node is OptionButton:
		out["option"] = int(out.get("option", 0)) + 1
	elif node is Button:
		out["button"] = int(out.get("button", 0)) + 1
	elif node is TextEdit:
		out["textedit"] = int(out.get("textedit", 0)) + 1
	elif node is CodeEdit:
		out["codeedit"] = int(out.get("codeedit", 0)) + 1
	elif node is LineEdit:
		out["line"] = int(out.get("line", 0)) + 1
	for _child in node.get_children():
		Walk(_child, out)


# 找到标签文字为 labelText 的数值框（标签在同一行容器里紧挨着）
func FindSpinFor(node: Node, labelText: String) -> SpinBox:
	if node == null:
		return null
	if node is HBoxContainer or node is HFlowContainer:
		var _hit := false
		for _child in node.get_children():
			if _child is Label and str((_child as Label).text).strip_edges() == labelText:
				_hit = true
			elif _hit and _child is SpinBox:
				return _child as SpinBox
	for _child in node.get_children():
		var _found := FindSpinFor(_child, labelText)
		if _found != null:
			return _found
	return null


# 找某条事件行的删除按钮（事件下拉选中值为 eventId 的那一行）
func FindEventDeleteButton(node: Node, eventId: String) -> Button:
	if node == null:
		return null
	if node is HBoxContainer:
		var _hit := false
		for _child in node.get_children():
			if _child is OptionButton:
				var _pick := _child as OptionButton
				if _pick.selected >= 0 and str(_pick.get_item_metadata(_pick.selected)) == eventId:
					_hit = true
			elif _hit and _child is Button and str((_child as Button).text) == "删除":
				return _child as Button
	for _child in node.get_children():
		var _found := FindEventDeleteButton(_child, eventId)
		if _found != null:
			return _found
	return null


func FindCheckButton(node: Node, text: String) -> CheckButton:
	if node == null:
		return null
	if node is CheckButton and str((node as CheckButton).text).strip_edges() == text:
		return node as CheckButton
	for _child in node.get_children():
		var _found := FindCheckButton(_child, text)
		if _found != null:
			return _found
	return null


func FindButton(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and str((node as Button).text).strip_edges() == text:
		return node as Button
	for _child in node.get_children():
		var _found := FindButton(_child, text)
		if _found != null:
			return _found
	return null


func RemoveDir(path: String) -> void:
	var _abs := ProjectSettings.globalize_path(path)
	var _dir := DirAccess.open(_abs)
	if _dir == null:
		return
	for _file in _dir.get_files():
		DirAccess.remove_absolute(_abs.path_join(_file))
	DirAccess.remove_absolute(_abs)


func RemoveFile(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		get_tree().quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		get_tree().quit(1)
