# 选角与场景选择界面 , 先选职业再选存档和地图尺寸 , 最后进游戏 .
extends Control






# 头像格场景 .
const PORTRAIT_CELL_SCENE := preload("res://Assets/Resources/UI/CharacterSelect/PortraitCell.tscn")

# 职业头像配置表 .
const PORTRAIT_DEFINE := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")

# 地图生成器 , 用于写初始地图文件 .
const MAP_GENERATOR := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")


@onready var heroPage: Control = %SelectHero

@onready var scenePage: Control = %SceneSelectPage

@onready var heroBox: VBoxContainer = %CellBox

@onready var saveBox: VBoxContainer = %SaveCellBox

@onready var sceneCellBox: HBoxContainer = %SceneCellBox

@onready var sceneDescScroll: ScrollContainer = %SceneDescScroll

@onready var sceneDesc: Label = %SceneDesc

@onready var mapNameLabel: Label = %MapName

@onready var heroImage: TextureRect = %HeroImage

@onready var heroDesc: Label = %DescLabel

@onready var heroName: Label = %HeroName

@onready var saveName: Label = %HeroName2

@onready var saveHeroImage: TextureRect = %HeroImage2

@onready var backButton: Button = %BackButton

@onready var confirmButton: Button = %ConfirmButton

@onready var createHeroButton: Button = %CreateHeroBtn

@onready var enterSceneButton: Button = %EnterSceneBtn

@onready var backHomeButton: Button = %BackHomeBtn


# 职业单选组 .
var heroGroup := ButtonGroup.new()

# 存档单选组 .
var saveGroup := ButtonGroup.new()

# 场景单选组 .
var sceneGroup := ButtonGroup.new()

# 职业格到职业定义 .
var heroByCell: Dictionary = {}

# 存档格到存档行 .
var saveByCell: Dictionary = {}

# 场景格到场景定义 .
var sceneByCell: Dictionary = {}

# 当前选中职业定义 .
var selectedHero: Dictionary = {}

# 新建存档后待选中的角色 id .
var pendingSaveId := ""

# 当前选中存档 id .
var selectedSaveId := ""

# 当前选中的地图边长 .
var selectedSceneSize := 0



# 接按钮与单选组信号 , 建职业和场景格 , 按进页载荷切页 .
func _ready() -> void:
	backButton.pressed.connect(BackToLogin)
	backHomeButton.pressed.connect(BackToLogin)
	createHeroButton.pressed.connect(ShowHeroPage)
	enterSceneButton.pressed.connect(OnEnterGame)
	confirmButton.pressed.connect(OnConfirmPressed)
	heroGroup.pressed.connect(OnHeroPressed)
	saveGroup.pressed.connect(OnSavePressed)
	sceneGroup.pressed.connect(OnScenePressed)
	BuildHeroCells()
	BuildSceneCells()
	var _payload: Dictionary = Kernel.Scene.ConsumePayload()
	ApplyPage(str(_payload.get(ConstDefine.FIELD_SELECT_PAGE, ConstDefine.SELECT_PAGE_HERO)))



# 切到职业页或场景页 , 场景页重建存档格并恢复上次尺寸 .
func ApplyPage(page: String) -> void:
	var _showScene := page == ConstDefine.SELECT_PAGE_SCENE
	heroPage.visible = not _showScene
	scenePage.visible = _showScene
	if not _showScene:
		return
	RebuildSaveCells(pendingSaveId)
	pendingSaveId = ""
	if selectedSceneSize == 0:
		selectedSceneSize = RememberedSceneSize()
	if selectedSceneSize == 0:
		var _first := sceneCellBox.get_child(0) as Button
		if _first != null:
			_first.button_pressed = true
			OnScenePressed(_first)
		return
	
	var _picked: Button = null
	for _cell in sceneByCell.keys():
		if int((sceneByCell[_cell] as Dictionary).get("size", 0)) == selectedSceneSize:
			_picked = _cell as Button
			break
	if _picked != null:
		_picked.button_pressed = true
		OnScenePressed(_picked)
	else:
		selectedSceneSize = 0
		var _first := sceneCellBox.get_child(0) as Button
		if _first != null:
			_first.button_pressed = true
			OnScenePressed(_first)



# 从存档取上次选的场景尺寸 , 表里不存在时返回 0 .
func RememberedSceneSize() -> int:
	if not Kernel.Saves.IsHydrated():
		return 0
	var _saved := int(Kernel.Saves.GetValue("settings/sceneSize", 0))
	if _saved <= 0:
		return 0
	for _row in ScenePool():
		if int((_row as Dictionary).get("size", 0)) == _saved:
			return _saved
	return 0



# 切回职业选择页 .
func ShowHeroPage() -> void:
	ApplyPage(ConstDefine.SELECT_PAGE_HERO)



# 返回登录场景 .
func BackToLogin() -> void:
	await Kernel.Scene.ChangeScene(ConstDefine.SCENE_LOGIN)



# 重建职业格并默认选第一个 .
func BuildHeroCells() -> void:
	ClearBox(heroBox)
	heroByCell.clear()
	var _first: Button = null
	for _hero in HeroPool():
		var _cell := MakeCell(HeroKey(_hero), heroGroup)
		heroBox.add_child(_cell)
		heroByCell[_cell] = _hero
		if _first == null:
			_first = _cell
	if _first != null:
		_first.button_pressed = true
		OnHeroPressed(_first)



# 取职业表的所有行 .
func HeroPool() -> Array:
	var _rows: Array = []
	if not DataMgr.IsLive():
		return _rows
	var _table: Variant = DataMgr.Instance.Table("heroes")
	if _table is Array:
		_rows = (_table as Array).duplicate()
	elif _table is Dictionary:
		for _key in (_table as Dictionary):
			_rows.append((_table as Dictionary)[_key])
	return _rows



# 职业格点击回调 , 更新立绘与说明 .
func OnHeroPressed(cell: Button) -> void:
	var _hero: Dictionary = heroByCell.get(cell, {})
	if _hero.is_empty():
		return
	selectedHero = _hero
	var _portrait := PORTRAIT_DEFINE.ForHero(HeroKey(_hero))
	ApplyArt(heroImage, _portrait)
	heroDesc.text = "%s %s\n%s" % [
		str(_hero.get("name", "")), str(_hero.get("title", "")), str(_hero.get("desc", "")),
	]
	heroName.text = str(_hero.get("name", ""))



# 确认职业 , 新建角色存档并切到场景页 .
func OnConfirmPressed() -> void:
	if selectedHero.is_empty():
		return
	var _entry: Dictionary = Kernel.Roster.Create(
		HeroKey(selectedHero), str(selectedHero.get("name", ""))
	)
	pendingSaveId = str(_entry.get("id", ""))
	ApplyPage(ConstDefine.SELECT_PAGE_SCENE)



# 重建存档格 , 选中指定或当前存档 .
func RebuildSaveCells(selectId: String) -> void:
	ClearBox(saveBox)
	saveByCell.clear()
	var _cells: Array[Button] = []
	for _entry in Kernel.Roster.List():
		var _cell := MakeCell(EntryHeroKey(_entry), saveGroup)
		saveBox.add_child(_cell)
		saveByCell[_cell] = _entry
		_cells.append(_cell)
	var _targetId := selectId
	if _targetId.is_empty():
		_targetId = Kernel.Roster.CurrentId()
	var _target: Button = _cells.back() if not _cells.is_empty() else null
	for _cell in _cells:
		if str((saveByCell[_cell] as Dictionary).get("id", "")) == _targetId:
			_target = _cell
			break
	if _target != null:
		_target.button_pressed = true
		OnSavePressed(_target)
	else:
		saveName.text = ""



# 存档格点击回调 , 更新选中 id 与立绘 .
func OnSavePressed(cell: Button) -> void:
	var _entry: Dictionary = saveByCell.get(cell, {})
	if _entry.is_empty():
		return
	selectedSaveId = str(_entry.get("id", ""))
	saveName.text = selectedSaveId
	ApplyArt(saveHeroImage, PORTRAIT_DEFINE.ForHero(EntryHeroKey(_entry)))



# 按地图尺寸表建场景格 .
func BuildSceneCells() -> void:
	ClearBox(sceneCellBox)
	sceneByCell.clear()
	for _row in ScenePool():
		var _mapSize := int((_row as Dictionary).get("size", 0))
		if _mapSize <= 0:
			continue
		var _cell: Button = PORTRAIT_CELL_SCENE.instantiate()
		_cell.custom_minimum_size = Vector2(190, 84)
		_cell.button_group = sceneGroup
		_cell.Setup({})
		var _label := Label.new()
		var _storyName := str(_row.get("name", ""))
		_label.text = _storyName if not _storyName.is_empty() else "%d * %d" % [_mapSize, _mapSize]
		_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", 18)
		_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
		_cell.add_child(_label)
		sceneCellBox.add_child(_cell)
		sceneByCell[_cell] = _row



# 取场景表并按尺寸升序排 .
func ScenePool() -> Array:
	if not DataMgr.IsLive():
		return []
	var _table: Variant = DataMgr.Instance.Table("scenes")
	var _rows: Array = []
	if _table is Array:
		_rows = (_table as Array).duplicate()
	elif _table is Dictionary:
		for _key in (_table as Dictionary):
			_rows.append((_table as Dictionary)[_key])
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("size", 0)) < int(b.get("size", 0))
	)
	return _rows



# 场景格点击回调 , 记尺寸并刷新描述 .
func OnScenePressed(cell: Button) -> void:
	var _row: Dictionary = sceneByCell.get(cell, {})
	var _mapSize := int(_row.get("size", 0))
	if _mapSize <= 0:
		return
	selectedSceneSize = _mapSize
	
	if Kernel.Saves.IsHydrated():
		Kernel.Saves.SetValue("settings/sceneSize", _mapSize)
	mapNameLabel.text = "%d * %d" % [_mapSize, _mapSize]
	sceneDesc.text = str(_row.get("desc", ""))
	sceneDescScroll.scroll_vertical = 0



# 确认进游戏 , 保存角色与场景数据后切到世界场景 .
func OnEnterGame() -> void:
	if selectedSceneSize <= 0 or enterSceneButton.disabled:
		return
	enterSceneButton.disabled = true
	if not selectedSaveId.is_empty():
		Kernel.Roster.Select(selectedSaveId)
	var _path := "user://scenes/scene_%d.json" % selectedSceneSize
	var _sceneDoc := {
		"id": "scene_%d" % selectedSceneSize,
		"width": selectedSceneSize,
		"height": selectedSceneSize,
	}
	if not MAP_GENERATOR.SaveMap(_sceneDoc, _path):
		enterSceneButton.disabled = false
		return
	AdventureMgr.Instance.SetPendingMapPath(_path)
	var _changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_WORLD)
	if not _changed:
		enterSceneButton.disabled = false



# 英雄身份键：tag 优先，留空退名称（数据表按 tag-or-name 索引的同一口径）。
func HeroKey(hero: Dictionary) -> String:
	var _tag := str(hero.get("tag", "")).strip_edges()
	if not _tag.is_empty():
		return _tag
	return str(hero.get("name", "")).strip_edges()


# 存档条目的英雄键：hero 留空时从 id（<名称>_<序号>）取名称段。
func EntryHeroKey(entry: Dictionary) -> String:
	var _hero := str(entry.get("hero", "")).strip_edges()
	if not _hero.is_empty():
		return _hero
	var _id := str(entry.get("id", ""))
	var _cut := _id.rfind("_")
	return _id.substr(0, _cut) if _cut > 0 else _id


# 生成一个职业或存档头像格 .
func MakeCell(heroTag: String, group: ButtonGroup) -> Button:
	var _cell: Button = PORTRAIT_CELL_SCENE.instantiate()
	_cell.button_group = group
	_cell.Setup(PORTRAIT_DEFINE.ForHero(heroTag))
	return _cell



# 把头像配置里的贴图套到目标贴图控件 .
func ApplyArt(target: TextureRect, portrait: Dictionary) -> void:
	var _texturePath: String = str(portrait.get("tex", ""))
	if not _texturePath.is_empty():
		target.texture = load(_texturePath)



# 清空容器里的全部子节点 .
func ClearBox(box: Node) -> void:
	for _child in box.get_children():
		box.remove_child(_child)
		_child.queue_free()
