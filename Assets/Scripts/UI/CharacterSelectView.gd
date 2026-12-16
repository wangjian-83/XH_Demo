# 选角与场景选择界面 , 先选职业再选存档和地图尺寸 , 最后进游戏 .
extends Control






# 头像格场景 .
const PORTRAIT_CELL_SCENE := preload("res://Assets/Resources/UI/CharacterSelect/PortraitCell.tscn")

# 职业头像配置表 .
const PORTRAIT_DEFINE := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")

# 地图生成器 , 用于写初始地图文件 .
const MAP_GENERATOR := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")


# 职业选择页容器 .
@onready var heroPage: Control = %SelectHero

# 场景选择页容器 .
@onready var scenePage: Control = %SceneSelectPage

# 职业头像格列表 .
@onready var heroBox: VBoxContainer = %CellBox

# 存档头像格列表 .
@onready var saveBox: VBoxContainer = %SaveCellBox

# 场景尺寸格列表 .
@onready var sceneCellBox: HBoxContainer = %SceneCellBox

# 场景说明滚动区 .
@onready var sceneDescScroll: ScrollContainer = %SceneDescScroll

# 场景说明文字 .
@onready var sceneDesc: Label = %SceneDesc

# 场景地图尺寸标题 .
@onready var mapNameLabel: Label = %MapName

# 职业立绘 .
@onready var heroImage: TextureRect = %HeroImage

# 职业说明文字 .
@onready var heroDesc: Label = %DescLabel

# 职业名称 .
@onready var heroName: Label = %HeroName

# 存档显示名称 .
@onready var saveName: Label = %HeroName2

# 存档立绘 .
@onready var saveHeroImage: TextureRect = %HeroImage2

# 返回登录按钮 .
@onready var backButton: Button = %BackButton

# 确认职业按钮 .
@onready var confirmButton: Button = %ConfirmButton

# 新建角色按钮 .
@onready var createHeroButton: Button = %CreateHeroBtn

# 进入场景按钮 .
@onready var enterSceneButton: Button = %EnterSceneBtn

# 返回主界面按钮 .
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



# 连接按钮和单选组信号，建职业格和场景格，按进页参数切页。
func _ready() -> void:
	backButton.pressed.connect(BackToLogin)
	backHomeButton.pressed.connect(BackToLogin)
	createHeroButton.pressed.connect(ShowHeroPage)
	enterSceneButton.pressed.connect(OnEnterGame)
	confirmButton.pressed.connect(OnConfirmPressed)
	heroGroup.pressed.connect(OnHeroPressed)
	saveGroup.pressed.connect(OnSavePressed)
	sceneGroup.pressed.connect(OnScenePressed)
	# 建职业格与场景格 .
	BuildHeroCells()
	BuildSceneCells()
	# 根据进页参数决定默认页。
	var _payload: Dictionary = Kernel.Scene.ConsumePayload()
	ApplyPage(str(_payload.get(ConstDefine.FIELD_SELECT_PAGE, ConstDefine.SELECT_PAGE_HERO)))



# 切到职业页或场景页 , 场景页重建存档格并恢复上次尺寸 .
func ApplyPage(page: String) -> void:
	# 是否切到场景页 .
	var _showScene := page == ConstDefine.SELECT_PAGE_SCENE
	heroPage.visible = not _showScene
	scenePage.visible = _showScene
	if not _showScene:
		return
	# 重建存档格并恢复选中 .
	RebuildSaveCells(pendingSaveId)
	pendingSaveId = ""
	if selectedSceneSize == 0:
		selectedSceneSize = RememberedSceneSize()
	if selectedSceneSize == 0:
		# 没有记住尺寸时选第一格 .
		var _first := sceneCellBox.get_child(0) as Button
		if _first != null:
			_first.button_pressed = true
			OnScenePressed(_first)
		return
	
	# 按记住的尺寸找对应场景格 .
	var _picked: Button = null
	# 遍历场景格匹配尺寸 .
	for _cell in sceneByCell.keys():
		if int((sceneByCell[_cell] as Dictionary).get("size", 0)) == selectedSceneSize:
			_picked = _cell as Button
			break
	if _picked != null:
		_picked.button_pressed = true
		OnScenePressed(_picked)
	else:
		selectedSceneSize = 0
		# 尺寸失效时回退第一格 .
		var _first := sceneCellBox.get_child(0) as Button
		if _first != null:
			_first.button_pressed = true
			OnScenePressed(_first)



# 从存档取上次选的场景尺寸 , 表里不存在时返回 0 .
func RememberedSceneSize() -> int:
	if not Kernel.Saves.IsHydrated():
		return 0
	# 读存档里的场景尺寸 .
	var _saved := int(Kernel.Saves.GetValue("settings/sceneSize", 0))
	if _saved <= 0:
		return 0
	# 确认尺寸仍在场景表内 .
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
	# 记录首个职业格 .
	var _first: Button = null
	# 逐个职业建格 .
	for _hero in HeroPool():
		# 生成职业头像格 .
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
	# 英雄表行集合 .
	var _rows: Array = []
	if not DataMgr.IsLive():
		return _rows
	# 读 heroes 表 .
	var _table: Variant = DataMgr.Instance.Table("heroes")
	if _table is Array:
		_rows = (_table as Array).duplicate()
	elif _table is Dictionary:
		# 字典表按键转成行 .
		for _key in (_table as Dictionary):
			_rows.append((_table as Dictionary)[_key])
	return _rows



# 职业格点击回调 , 更新立绘与说明 .
func OnHeroPressed(cell: Button) -> void:
	# 取格对应的职业定义 .
	var _hero: Dictionary = heroByCell.get(cell, {})
	if _hero.is_empty():
		return
	selectedHero = _hero
	# 取职业头像参数 .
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
	# 新建角色存档条目 .
	var _entry: Dictionary = Kernel.Roster.Create(
		HeroKey(selectedHero), str(selectedHero.get("name", ""))
	)
	pendingSaveId = str(_entry.get("id", ""))
	ApplyPage(ConstDefine.SELECT_PAGE_SCENE)



# 重建存档格 , 选中指定或当前存档 .
func RebuildSaveCells(selectId: String) -> void:
	ClearBox(saveBox)
	saveByCell.clear()
	# 收集已建的存档格 .
	var _cells: Array[Button] = []
	# 逐个存档建格 .
	for _entry in Kernel.Roster.List():
		# 生成存档头像格 .
		var _cell := MakeCell(EntryHeroKey(_entry), saveGroup)
		saveBox.add_child(_cell)
		saveByCell[_cell] = _entry
		_cells.append(_cell)
	# 优先选指定存档 .
	var _targetId := selectId
	if _targetId.is_empty():
		_targetId = Kernel.Roster.CurrentId()
	# 默认回退最后一个存档 .
	var _target: Button = _cells.back() if not _cells.is_empty() else null
	# 找目标存档格 .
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
	# 取格对应的存档条目 .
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
	# 逐个场景尺寸建格 .
	for _row in ScenePool():
		# 读地图边长 .
		var _mapSize := int((_row as Dictionary).get("size", 0))
		if _mapSize <= 0:
			continue
		# 实例化头像格作场景格 .
		var _cell: Button = PORTRAIT_CELL_SCENE.instantiate()
		_cell.custom_minimum_size = Vector2(190, 84)
		_cell.button_group = sceneGroup
		_cell.Setup({})
		# 场景格文字标签 .
		var _label := Label.new()
		# 优先显示场景名 , 否则显示尺寸 .
		var _storyName := str(_row.get("name", ""))
		_label.text = _storyName if not _storyName.is_empty() else "%d * %d" % [_mapSize, _mapSize]
		# 标签铺满格子并居中 .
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
	# 读 scenes 表 .
	var _table: Variant = DataMgr.Instance.Table("scenes")
	# 场景行集合 .
	var _rows: Array = []
	if _table is Array:
		_rows = (_table as Array).duplicate()
	elif _table is Dictionary:
		# 字典表按键转成行 .
		for _key in (_table as Dictionary):
			_rows.append((_table as Dictionary)[_key])
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("size", 0)) < int(b.get("size", 0))
	)
	return _rows



# 场景格点击回调 , 记尺寸并刷新描述 .
func OnScenePressed(cell: Button) -> void:
	# 取格对应的场景定义 .
	var _row: Dictionary = sceneByCell.get(cell, {})
	# 读地图边长 .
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
	# 地图文件保存路径 .
	var _path := "user://scenes/scene_%d.json" % selectedSceneSize
	# 初始地图数据。
	var _sceneDoc := {
		"id": "scene_%d" % selectedSceneSize,
		"width": selectedSceneSize,
		"height": selectedSceneSize,
	}
	if not MAP_GENERATOR.SaveMap(_sceneDoc, _path):
		enterSceneButton.disabled = false
		return
	AdventureMgr.Instance.SetPendingMapPath(_path)
	# 切到世界场景 .
	var _changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_WORLD)
	if not _changed:
		enterSceneButton.disabled = false



# 英雄身份键：有 tag 用 tag，没有就用名字（数据表按 tag 或名称查）。
func HeroKey(hero: Dictionary) -> String:
	# 优先取职业 tag .
	var _tag := str(hero.get("tag", "")).strip_edges()
	if not _tag.is_empty():
		return _tag
	return str(hero.get("name", "")).strip_edges()


# 存档条目的英雄键：hero 留空时从 id（<名称>_<序号>）取名称段。
func EntryHeroKey(entry: Dictionary) -> String:
	# 优先取存档记录的 hero .
	var _hero := str(entry.get("hero", "")).strip_edges()
	if not _hero.is_empty():
		return _hero
	# 从存档 id 拆出职业名 .
	var _id := str(entry.get("id", ""))
	# 找最后的下划线位置 .
	var _cut := _id.rfind("_")
	return _id.substr(0, _cut) if _cut > 0 else _id


# 生成一个职业或存档头像格 .
func MakeCell(heroTag: String, group: ButtonGroup) -> Button:
	# 实例化头像格 .
	var _cell: Button = PORTRAIT_CELL_SCENE.instantiate()
	_cell.button_group = group
	_cell.Setup(PORTRAIT_DEFINE.ForHero(heroTag))
	return _cell



# 把头像配置里的贴图套到目标贴图控件 .
func ApplyArt(target: TextureRect, portrait: Dictionary) -> void:
	# 取头像贴图路径 .
	var _texturePath: String = str(portrait.get("tex", ""))
	if not _texturePath.is_empty():
		target.texture = load(_texturePath)



# 清空容器里的全部子节点 .
func ClearBox(box: Node) -> void:
	# 逐个清理子节点 .
	for _child in box.get_children():
		box.remove_child(_child)
		_child.queue_free()
