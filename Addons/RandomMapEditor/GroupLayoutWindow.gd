@tool
extends Window

## 组「独立布置」窗口：左侧按数据表分类挑选建筑/场景物体/角色（人物与队伍） ,
## 中间画布自由拖放 , 右侧微调选中部件的组内格坐标与覆盖参数 .
## 所有改动直接写回传入的组定义字典（与 MapEditorPanel.groups 同一引用） , 随地图「保存」落盘 .

signal LayoutEdited
# 用户点「保存布置」：由宿主 MapEditorPanel 把本组数据直接写盘 .
signal SaveRequested

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const PLANNER := preload("res://Assets/Scripts/Adventure/GroupLayoutPlanner.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

const CATALOG_DIR_BUILDINGS := "res://Assets/Config/data/buildings.json"
const CATALOG_RESOURCES := "res://Assets/Config/data/resources.json"
const ROOM_DIR := "res://Assets/Resources/Scene/Room"
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues"
const AI_DIR := "res://Assets/Config/ai"

@onready var canvas: Control = %Canvas
@onready var searchEdit: LineEdit = %SearchEdit
@onready var catalogTabs: TabContainer = %CatalogTabs
@onready var catalogBuildingList: ItemList = %CatalogBuildingList
@onready var catalogSceneList: ItemList = %CatalogSceneList
@onready var catalogHeroList: ItemList = %CatalogHeroList
@onready var catalogNpcList: ItemList = %CatalogNpcList
@onready var groupNameLabel: Label = %GroupNameLabel
@onready var boundsLabel: Label = %BoundsLabel
@onready var hintLabel: Label = %HintLabel
@onready var statusLabel: Label = %StatusLabel
@onready var fitButton: Button = %FitButton
@onready var clearButton: Button = %ClearButton
# 直接保存当前组布局数据到地图模板的按钮 .
@onready var saveButton: Button = %SaveButton
@onready var removeSelectedButton: Button = %RemoveSelectedButton
@onready var closeButton: Button = %CloseButton
@onready var selectedNameLabel: Label = %SelectedNameLabel
@onready var posXSpin: SpinBox = %PosXSpin
@onready var posYSpin: SpinBox = %PosYSpin
@onready var levelSpin: SpinBox = %LevelSpin
@onready var levelRow: HBoxContainer = %LevelRow
@onready var respawnSpin: SpinBox = %RespawnSpin
@onready var respawnRow: HBoxContainer = %RespawnRow
@onready var roomOption: OptionButton = %RoomOption
@onready var roomRow: VBoxContainer = %RoomRow
@onready var aiOption: OptionButton = %AiOption
@onready var aiRow: VBoxContainer = %AiRow
@onready var dialogueOption: OptionButton = %DialogueOption
@onready var dialogueRow: VBoxContainer = %DialogueRow
@onready var attachOption: OptionButton = %AttachOption
@onready var attachRow: VBoxContainer = %AttachRow
@onready var attachFixCheck: CheckBox = %AttachFixCheck
@onready var attachXSpin: SpinBox = %AttachXSpin
@onready var attachYSpin: SpinBox = %AttachYSpin
@onready var attachFixRow: HBoxContainer = %AttachFixRow


#region 状态字段
var groupDef: Dictionary = {}
var shapes: Dictionary = {}
# 四个页签各自保存过滤后的素材模板列表 , 与 ItemList 行号一一对应 .
var tabTemplates: Array = [[], [], [], []]
# 回填选中部件控件时抑制写回回调 , 防止转圈同步 .
var syncingControls := false
# 双击素材列表后点住鼠标：支持直接把列表项拖入画布放置 .

#endregion


func _ready() -> void:
	title = "组独立布置"
	min_size = Vector2i(980, 600)
	close_requested.connect(OnCloseRequested)

	RegisterCatalogRow(catalogBuildingList, 0)
	RegisterCatalogRow(catalogSceneList, 1)
	RegisterCatalogRow(catalogHeroList, 2)
	RegisterCatalogRow(catalogNpcList, 3)

	fitButton.pressed.connect(func() -> void: canvas.FitView())
	clearButton.pressed.connect(OnClearPressed)
	saveButton.pressed.connect(func() -> void: SaveRequested.emit())
	removeSelectedButton.pressed.connect(func() -> void:
		if canvas.selectedIndex >= 0:
			canvas.DeletePart(canvas.selectedIndex))
	closeButton.pressed.connect(OnCloseRequested)

	posXSpin.value_changed.connect(func(_v: float) -> void: ApplyCoordChange())
	posYSpin.value_changed.connect(func(_v: float) -> void: ApplyCoordChange())
	levelSpin.value_changed.connect(func(v: float) -> void:
		if not syncingControls:
			var _el := SelectedElement()
			if not _el.is_empty():
				_el["level"] = maxi(1, int(v))
				canvas.CachePart(canvas.selectedIndex, _el)
				canvas.PartsChanged.emit())
	respawnSpin.value_changed.connect(func(v: float) -> void:
		if not syncingControls:
			var _el := SelectedElement()
			if not _el.is_empty():
				if int(v) > 0:
					_el["respawnDays"] = int(v)
				else:
					_el.erase("respawnDays")
				NotifyEdited())

	roomOption.item_selected.connect(func(_i: int) -> void:
		if not syncingControls:
			var _el := SelectedElement()
			if not _el.is_empty():
				var _scene := str(roomOption.get_item_metadata(roomOption.selected))
				if _scene.is_empty():
					_el.erase("sceneId")
				else:
					_el["sceneId"] = _scene
				NotifyEdited())
	aiOption.item_selected.connect(func(_i: int) -> void:
		if not syncingControls:
			var _el := SelectedElement()
			if not _el.is_empty():
				var _ai := str(aiOption.get_item_metadata(aiOption.selected))
				if _ai.is_empty():
					_el.erase("ai")
				else:
					_el["ai"] = _ai
				NotifyEdited())
	dialogueOption.item_selected.connect(func(_i: int) -> void:
		if not syncingControls:
			var _el := SelectedElement()
			if not _el.is_empty():
				var _dlg := str(dialogueOption.get_item_metadata(dialogueOption.selected))
				if _dlg.is_empty():
					_el.erase("dialogue")
				else:
					_el["dialogue"] = _dlg
				NotifyEdited())
	attachOption.item_selected.connect(func(_i: int) -> void:
		if syncingControls:
			return
		var _el := SelectedElement()
		if _el.is_empty():
			return
		var _npcId := str(attachOption.get_item_metadata(attachOption.selected))
		if _npcId.is_empty():
			_el.erase("npc")
			_el.erase("npcX")
			_el.erase("npcY")
			attachFixCheck.set_pressed_no_signal(false)
		else:
			_el["npc"] = _npcId
		RefreshAttachSubUi()
		canvas.CachePart(canvas.selectedIndex, _el)
		canvas.PartsChanged.emit()
		NotifyEdited())
	attachFixCheck.toggled.connect(func(pressed: bool) -> void:
		if syncingControls:
			return
		var _el := SelectedElement()
		if _el.is_empty():
			return
		if pressed:
			_el["npcX"] = int(attachXSpin.value)
			_el["npcY"] = int(attachYSpin.value)
		else:
			_el.erase("npcX")
			_el.erase("npcY")
		RefreshAttachSubUi()
		canvas.PartsChanged.emit()
		NotifyEdited())
	attachXSpin.value_changed.connect(func(v: float) -> void:
		if not syncingControls and attachFixCheck.button_pressed:
			var _el := SelectedElement()
			if not _el.is_empty():
				_el["npcX"] = int(v)
				NotifyEdited())
	attachYSpin.value_changed.connect(func(v: float) -> void:
		if not syncingControls and attachFixCheck.button_pressed:
			var _el := SelectedElement()
			if not _el.is_empty():
				_el["npcY"] = int(v)
				NotifyEdited())

	canvas.PartsChanged.connect(OnCanvasPartsChanged)
	canvas.SelectionChanged.connect(OnCanvasSelectionChanged)
	canvas.StatusHint.connect(func(text: String) -> void: statusLabel.text = text)
	searchEdit.text_changed.connect(func(_text: String) -> void: FillCatalogs())

	FillExtraOptions()
	RefitInitialSize()


func RefitInitialSize() -> void:
	var _vp := get_viewport()
	if _vp != null and _vp.get_visible_rect().size.x > 800:
		var _vpSize := Vector2i(_vp.get_visible_rect().size)
		size = Vector2i(mini(1240, int(_vpSize.x * 0.88)), mini(780, int(_vpSize.y * 0.88)))
		min_size = Vector2i(mini(980, int(_vpSize.x * 0.85)), mini(600, int(_vpSize.y * 0.8)))


## 打开窗口并绑定组字典（同一引用 , 改动即写回） .
func OpenForGroup(def: Dictionary) -> void:
	PLANNER.ClearCache()
	groupDef = def
	if not (groupDef.get("elements", null) is Array):
		groupDef["elements"] = []
	# 独立布置要求每个部件都有局部坐标 : 对没有 x/y 的旧成员就近排在现有外接框旁 , 打开即规整 .
	EnsureAllElementsPlaced()
	var _enabledText := "已启用" if bool(def.get("fixedLayout", false)) else "未启用（生成仍走普通组规则，需回主面板勾选「独立布置」开关）"
	groupNameLabel.text = "组：%s（%s） · 独立布置：%s" % [str(def.get("name", "")), str(def.get("id", "")), _enabledText]
	shapes = INTERACT_SHAPES.LoadShapes()
	canvas.shapes = shapes
	canvas.SetGroup(groupDef)
	RefitInitialSize()
	FillCatalogs()
	RefreshSummary()
	SyncSelectedPanel(canvas.selectedIndex)
	popup_centered(size)
	# 第一帧后适配视图（控件 size 此时才生效） .
	call_deferred("_fitAfterPopup")


func _fitAfterPopup() -> void:
	if is_instance_valid(canvas) and canvas.is_inside_tree():
		canvas.FitView()


## 从普通组切到独立布置时 , 没填局部坐标的成员按真实占地宽高排成互不重叠的网格 .
func EnsureAllElementsPlaced() -> void:
	var _els: Array = groupDef["elements"]
	var _sh := INTERACT_SHAPES.LoadShapes()
	var _base := Vector2i.ZERO
	var _hasAnyCoord := false
	for _r0 in _els:
		if _r0 is Dictionary and (_r0 as Dictionary).has("x") and (_r0 as Dictionary).has("y"):
			_hasAnyCoord = true
			break
	if _hasAnyCoord:
		var _b := PLANNER.LayoutBounds(groupDef, _sh)
		_base = (_b["rect"] as Rect2i).end + Vector2i(3, 0)

	var _cursorX := _base.x
	var _cursorY := _base.y
	var _rowHeight := 1
	var _rowCount := 0
	for _i in range(_els.size()):
		var _elRaw: Variant = _els[_i]
		if not (_elRaw is Dictionary):
			continue
		var _el: Dictionary = _elRaw
		if not _el.has("x") or not _el.has("y"):
			var _part := PLANNER.DescribePart(_el, _sh)
			if not _part.is_empty() and bool(_part["valid"]):
				var _minX := 0
				var _maxX := 0
				var _minY := 0
				var _maxY := 0
				for _offRaw in (_part["foot"] as Array):
					var _off: Vector2i = _offRaw
					_minX = mini(_minX, _off.x)
					_maxX = maxi(_maxX, _off.x)
					_minY = mini(_minY, _off.y)
					_maxY = maxi(_maxY, _off.y)
				# 抵消负偏移 , 让部件整块占地左上角落在分配框左上角 .
				_el["x"] = _cursorX - _minX
				_el["y"] = _cursorY - _minY
				_rowHeight = maxi(_rowHeight, _maxY - _minY + 1)
				_cursorX += maxi(_maxX - _minX + 1, 2) + 2
				_rowCount += 1
				if _rowCount % 6 == 0:
					_cursorX = _base.x
					_cursorY += _rowHeight + 2
					_rowHeight = 1
			else:
				_el["x"] = _cursorX
				_el["y"] = _cursorY
				_cursorX += 3


func RegisterCatalogRow(list: ItemList, tabIndex: int) -> void:
	list.item_selected.connect(func(_idx: int) -> void:
		PickFromCatalog(tabIndex, list.get_selected_items()))
	# 原生拖拽：拖起列表项时直接打包成 groupLayoutTemplate , 由画布 _can_drop_data/_drop_data 接放 .
	list.set_drag_forwarding(
		func(atPosition: Vector2) -> Variant:
			var _rowIdx := list.get_item_at_position(atPosition, true)
			if _rowIdx < 0 or _rowIdx >= (tabTemplates[tabIndex] as Array).size():
				return null
			var _tpl: Dictionary = (tabTemplates[tabIndex] as Array)[_rowIdx]
			var _preview := Label.new()
			_preview.text = str(_tpl.get("_label", "部件"))
			list.set_drag_preview(_preview)
			return {"type": "groupLayoutTemplate", "template": _tpl},
		func(_atPosition: Vector2, _data: Variant) -> bool: return false,
		func(_atPosition: Vector2, _data: Variant) -> void: pass)


func PickFromCatalog(tabIndex: int, selectedItems: PackedInt32Array) -> void:
	if selectedItems.is_empty():
		return
	var _templates: Array = tabTemplates[tabIndex] if tabIndex >= 0 and tabIndex < tabTemplates.size() else []
	var _idx := selectedItems[0]
	if _idx < 0 or _idx >= _templates.size():
		return
	# 单击选中素材设为「待放置模板」 , 到画布上点击左键放置（连点连续放 , 右键取消） .
	canvas.SetPending(_templates[_idx])
	statusLabel.text = "已选素材「%s」：在画布上左键点击放置（可连续放多个，右键或 Esc 取消）" % str((_templates[_idx] as Dictionary).get("_label", "部件"))


func FillExtraOptions() -> void:
	FillDropdown(roomOption, "", "（读建筑数据）")
	var _roomDir := DirAccess.open(ROOM_DIR)
	if _roomDir != null:
		for _f in _roomDir.get_files():
			if _f.get_extension().to_lower() == "tscn":
				AddOptionItem(roomOption, _f.get_basename(), ROOM_DIR.path_join(_f))

	FillDropdown(aiOption, "", "（读角色数据）")
	for _f2 in JsonFileNames(AI_DIR, ".json"):
		AddOptionItem(aiOption, _f2.get_basename(), _f2.get_basename())

	FillDropdown(dialogueOption, "", "（读角色数据）")
	var _dlgDir := DirAccess.open(DIALOGUE_DIR)
	if _dlgDir != null:
		for _sub in _dlgDir.get_directories():
			ScanDialoguesInto(DIALOGUE_DIR.path_join(_sub), dialogueOption)
		for _file in _dlgDir.get_files():
			if _file.ends_with(".json"):
				AddOptionItem(dialogueOption, _file.get_basename(), _file.get_basename())

	FillDropdown(attachOption, "", "（无附加）")
	for _npcRaw in PLANNER.ReadJsonArray(PLANNER.NPCS_PATH):
		if _npcRaw is Dictionary:
			var _id := str(int((_npcRaw as Dictionary).get("id", 0))) if (_npcRaw as Dictionary).get("id", 0) is float else str((_npcRaw as Dictionary).get("id", ""))
			AddOptionItem(attachOption, str((_npcRaw as Dictionary).get("name", _id)), _id)


func JsonFileNames(dirPath: String, suffix: String) -> Array:
	var _out: Array = []
	var _d := DirAccess.open(dirPath)
	if _d == null:
		return _out
	for _f in _d.get_files():
		if _f.ends_with(suffix):
			_out.append(_f)
	return _out


func ScanDialoguesInto(path: String, option: OptionButton) -> void:
	var _d := DirAccess.open(path)
	if _d == null:
		return
	for _file in _d.get_files():
		if _file.ends_with(".json"):
			AddOptionItem(option, _file.get_basename(), _file.get_basename())


func FillDropdown(option: OptionButton, value: String, label: String) -> void:
	option.clear()
	AddOptionItem(option, label, value)


func AddOptionItem(option: OptionButton, label: String, value: String) -> void:
	var _idx := option.item_count
	option.add_item(label, _idx)
	option.set_item_metadata(_idx, value)


func SelectOptionByValue(option: OptionButton, value: String) -> void:
	for _i in range(option.item_count):
		if str(option.get_item_metadata(_i)) == value:
			option.select(_i)
			return
	option.select(0)


func FillCatalogs() -> void:
	var _filter := searchEdit.text.strip_edges()
	for _i in range(tabTemplates.size()):
		tabTemplates[_i] = []

	# 页签 0：建筑（buildings.json）+ 资源表矿洞行 + 景物表树/灌木等 .
	var _buildList := catalogBuildingList
	_buildList.clear()
	for _bRaw in PLANNER.ReadJsonArray(PLANNER.BUILDINGS_PATH):
		if not (_bRaw is Dictionary):
			continue
		var _row: Dictionary = _bRaw
		var _name := str(_row.get("name", ""))
		if not _filter.is_empty() and not _name.contains(_filter):
			continue
		var _variant := str(_row.get("variant", ""))
		if _variant.is_empty() and PLANNER.TownOwnerOfBuilding(_row).is_empty():
			continue
		var _keyForTpl := _variant
		if PLANNER.TownOwnerOfBuilding(_row) == "blue" and _variant.is_empty():
			# 府衙 variant 为空 , 用建筑表 name 作为匹配键 , DescribePart 能查回这一行 .
			_keyForTpl = _name
		AppendCatalogItem(0, _buildList, {
			"kind": "building", "variant": _keyForTpl, "_label": _name,
			"_art": str(_row.get("sprite", "")), "_iconText": "建",
		}, _name)
	# 资源表里的矿洞行（可直接摆矿） .
	for _rRaw in PLANNER.ReadJsonArray(PLANNER.RESOURCES_PATH):
		if _rRaw is Dictionary and str((_rRaw as Dictionary).get("kind", "")) == "mine":
			var _rn := str((_rRaw as Dictionary).get("name", "矿洞"))
			if _filter.is_empty() or _rn.contains(_filter):
				AppendCatalogItem(0, _buildList, {
					"kind": "building", "variant": _rn, "_label": _rn + "（矿）", "_art": str((_rRaw as Dictionary).get("sprite", "")), "_iconText": "矿",
				}, _rn + "（矿）")
	# 也允许直接摆原生树/灌木/山石景（与组原下拉同源 PROPS 中未被建筑表覆盖的键） .
	for _pRaw in MODEL_PROPS():
		if _pRaw is Dictionary:
			var _pk := str((_pRaw as Dictionary).get("key", ""))
			var _pn := str((_pRaw as Dictionary).get("name", _pk))
			if PLANNER.FindRow(PLANNER.ReadJsonArray(PLANNER.BUILDINGS_PATH), _pk).is_empty() \
					and (_filter.is_empty() or _pn.contains(_filter)):
				AppendCatalogItem(0, _buildList, {
					"kind": "building", "variant": _pk, "_label": _pn, "_art": "art/world/props/%s.webp" % _pk, "_iconText": "景",
				}, _pn)

	# 页签 1：场景物体（sceneObjects.json , 含山脉/山丘/石堆/单石/假山/石阵/山石/石丛） .
	catalogSceneList.clear()
	for _sRaw in PLANNER.ReadJsonArray(PLANNER.SCENE_OBJECTS_PATH):
		if not (_sRaw is Dictionary):
			continue
		var _sr: Dictionary = _sRaw
		var _sn := str(_sr.get("name", ""))
		if not _filter.is_empty() and not _sn.contains(_filter):
			continue
		var _wk := str(_sr.get("worldKey", ""))
		AppendCatalogItem(1, catalogSceneList, {
			"kind": "building", "worldKey": _wk, "_label": _sn, "_art": str(_sr.get("sprite", "")), "_iconText": "物",
		}, _sn)

	# 页签 2：角色（heroes.json , heroSingle=true 标记为角色表单体野怪） .
	catalogHeroList.clear()
	for _hRaw in PLANNER.ReadJsonArray(PLANNER.HEROES_PATH):
		if not (_hRaw is Dictionary):
			continue
		var _hr: Dictionary = _hRaw
		var _hn := str(_hr.get("name", ""))
		if not _filter.is_empty() and not _hn.contains(_filter):
			continue
		AppendCatalogItem(2, catalogHeroList, {
			"kind": "monster", "enemy": PLANNER.HeroIdentity(_hr), "heroSingle": true,
			"level": maxi(1, int(_hr.get("level", 1))), "_label": _hn,
			"_art": str(_hr.get("sprite", "")), "_iconText": "角",
		}, "%s（Lv.%d）" % [_hn, maxi(1, int(_hr.get("level", 1)))])

	# 页签 3：人物与队伍（npcs.json + enemies.json 队伍 , 兼容老组成员） .
	catalogNpcList.clear()
	for _nRaw in PLANNER.ReadJsonArray(PLANNER.NPCS_PATH):
		if _nRaw is Dictionary:
			var _nn := str((_nRaw as Dictionary).get("name", ""))
			if _filter.is_empty() or _nn.contains(_filter):
				var _nid := str((_nRaw as Dictionary).get("id", ""))
				AppendCatalogItem(3, catalogNpcList, {
					"kind": "npc", "npc": _nid, "_label": _nn,
					"_art": str((_nRaw as Dictionary).get("portrait", "")), "_iconText": "人",
				}, "人物：" + _nn)
	for _eRaw in PLANNER.ReadJsonArray(PLANNER.ENEMIES_PATH):
		if _eRaw is Dictionary:
			var _en := str((_eRaw as Dictionary).get("name", ""))
			if _filter.is_empty() or _en.contains(_filter):
				var _eid := str((_eRaw as Dictionary).get("tag", "")).strip_edges()
				if _eid.is_empty():
					_eid = _en if not _en.is_empty() else str((_eRaw as Dictionary).get("id", ""))
				AppendCatalogItem(3, catalogNpcList, {
					"kind": "monster", "enemy": _eid, "level": 4, "_label": _en + "（队伍）",
					"_art": "", "_iconText": "队",
				}, "队伍：" + _en)


func MODEL_PROPS() -> Array:
	return GEN.ADVENTURE_MODEL_DEFINE.PROPS


func AppendCatalogItem(tabIndex: int, list: ItemList, template: Dictionary, displayText: String) -> void:
	var _tex: Texture2D = canvas.LoadTex(str(template.get("_art", "")))
	if _tex != null:
		var _img := _tex.get_image()
		if _img != null:
			_img = _img.duplicate()
			_img.resize(28, 28, Image.INTERPOLATE_LANCZOS)
			list.add_item(displayText, ImageTexture.create_from_image(_img))
			list.set_item_metadata(list.item_count - 1, tabIndex)
		else:
			list.add_item(displayText)
	else:
		list.add_item(displayText)
	tabTemplates[tabIndex].append(template)


func OnClearPressed() -> void:
	if groupDef.is_empty():
		return
	# 不弹原生确认框阻断测试与批量操作 , 但清空是不可逆的 , 给一次点击确认（再次点击 3 秒内确认） .
	var _now := Time.get_ticks_msec()
	if has_meta("clearArmedAt") and _now - int(get_meta("clearArmedAt")) < 3000:
		(groupDef["elements"] as Array).clear()
		remove_meta("clearArmedAt")
		clearButton.text = "清空组内"
		canvas.RebuildCaches()
		canvas.SelectPart(-1)
		NotifyEdited()
		RefreshSummary()
	else:
		set_meta("clearArmedAt", _now)
		clearButton.text = "再点一次确认清空"
		get_tree().create_timer(3.2).timeout.connect(func() -> void:
			if is_instance_valid(self) and is_inside_tree() and has_meta("clearArmedAt"):
				remove_meta("clearArmedAt")
				clearButton.text = "清空组内")


func OnCanvasPartsChanged() -> void:
	# 拖动结束或增删后重算部件描述缓存（数据引用未变 , 更新坐标后不需要重刷立绘缓存） .
	RefreshSummary()
	NotifyEdited()


func OnCanvasSelectionChanged(index: int) -> void:
	SyncSelectedPanel(index)


func SelectedElement() -> Dictionary:
	var _els: Variant = groupDef.get("elements", [])
	if not (_els is Array) or canvas.selectedIndex < 0 or canvas.selectedIndex >= (_els as Array).size():
		return {}
	if not (_els[canvas.selectedIndex] is Dictionary):
		return {}
	return _els[canvas.selectedIndex]


func SyncSelectedPanel(index: int) -> void:
	syncingControls = true
	var _el := SelectedElement()
	var _has := not _el.is_empty() and index >= 0
	selectedNameLabel.text = "选中部件：未选中" if not _has else "选中部件：" + str(canvas.partCache.get(index, {}).get("name", "部件"))
	var _pType := str(canvas.partCache.get(index, {}).get("type", "")) if _has else ""
	var _isProp := _pType == "prop" or _pType == "town" or _pType == "mine"
	var _isMonster := _pType == "monster"
	var _isNpc := _pType == "npc"

	posXSpin.set_value_no_signal(float(int(_el.get("x", 0))))
	posYSpin.set_value_no_signal(float(int(_el.get("y", 0))))
	levelSpin.set_value_no_signal(float(maxi(1, int(_el.get("level", 1)))))
	respawnSpin.set_value_no_signal(float(maxi(0, int(_el.get("respawnDays", 0)))))
	levelRow.visible = _has and _isMonster
	respawnRow.visible = _has and _isMonster
	roomRow.visible = _has and _isProp
	SelectOptionByValue(roomOption, str(_el.get("sceneId", "")))
	aiRow.visible = _has and _isNpc
	SelectOptionByValue(aiOption, str(_el.get("ai", "")))
	dialogueRow.visible = _has and _isNpc
	SelectOptionByValue(dialogueOption, str(_el.get("dialogue", "")))
	attachRow.visible = _has and _isProp and _pType != "mine"
	SelectOptionByValue(attachOption, str(_el.get("npc", "")))
	RefreshAttachSubUi()
	removeSelectedButton.disabled = not _has
	syncingControls = false


func RefreshAttachSubUi() -> void:
	var _el := SelectedElement()
	var _hasAttach := not str(_el.get("npc", "")).is_empty()
	attachFixCheck.visible = _hasAttach
	attachFixCheck.text = "定位附加"
	attachFixRow.visible = _hasAttach and attachFixCheck.button_pressed
	attachXSpin.set_value_no_signal(float(int(_el.get("npcX", 0))))
	attachYSpin.set_value_no_signal(float(int(_el.get("npcY", 0))))
	if not _hasAttach:
		attachFixRow.visible = false


func ApplyCoordChange() -> void:
	if syncingControls:
		return
	var _el := SelectedElement()
	if _el.is_empty():
		return
	_el["x"] = int(posXSpin.value)
	_el["y"] = int(posYSpin.value)
	canvas.queue_redraw()
	RefreshSummary()
	NotifyEdited()


func RefreshSummary() -> void:
	if groupDef.is_empty():
		return
	var _sh := shapes if not shapes.is_empty() else INTERACT_SHAPES.LoadShapes()
	var _b := PLANNER.LayoutBounds(groupDef, _sh)
	var _rect: Rect2i = _b["rect"]
	var _conflictCount := 0
	# 简单统计占地重叠格数给提示（真实冲突格由画布红色高亮显示） .
	var _seen: Dictionary = {}
	for _raw in (groupDef["elements"] as Array):
		if not (_raw is Dictionary):
			continue
		var _el: Dictionary = _raw
		var _p := PLANNER.DescribePart(_el, _sh)
		if not bool(_p["valid"]) or not _el.has("x") or not _el.has("y"):
			continue
		var _base := Vector2i(int(_el["x"]), int(_el["y"]))
		var _own: Dictionary = {_base: true}
		for _off in (_p["foot"] as Array):
			_own[_base + (_off as Vector2i)] = true
		for _cRaw in _own.keys():
			if _seen.has(_cRaw):
				_conflictCount += 1
			_seen[_cRaw] = true

	var _kindText := "按外接矩形随机找空地整组落图"
	if bool(groupDef.get("fixed", false)):
		_kindText = "钉在地图固定坐标 (%d, %d)（外接框左上角）" % [int(groupDef.get("x", 0)), int(groupDef.get("y", 0))]
	if _rect.size.x <= 0 or _rect.size.y <= 0:
		boundsLabel.text = "组外接边界：空（从左侧拖入或点击素材后点画布放置）\n落图方式：" + _kindText
	else:
		boundsLabel.text = "组外接边界：%d×%d 格  X[%d ~ %d]  Y[%d ~ %d]  部件 %d 个\n落图方式：%s" % [
			_rect.size.x, _rect.size.y, _rect.position.x, _rect.end.x - 1,
			_rect.position.y, _rect.end.y - 1, int(_b["count"]), _kindText]
	if _conflictCount > 0:
		statusLabel.text = "注意：有 %d 个格子与其他部件占地重叠（红格高亮处），重叠的部件可能无法全部落图，请错开一格。" % _conflictCount


func NotifyEdited() -> void:
	LayoutEdited.emit()


func OnCloseRequested() -> void:
	canvas.ClearPending()
	hide()


## 宿主写盘完成后把结果显示在窗口底部状态条 .
func NotifySaveResult(ok: bool, text: String) -> void:
	if statusLabel != null:
		statusLabel.text = text
	saveButton.text = "已保存 ✓" if ok else "保存布置"
