extends Control

const portraitDefine := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")
const portraitCellScene := preload("res://Assets/Resources/UI/CharacterSelect/PortraitCell.tscn")
const mapGenerator := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const runSnapshot := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

@onready var sceneCellBox: HBoxContainer = %SceneCellBox
@onready var sceneDescScroll: ScrollContainer = %SceneDescScroll
@onready var sceneDesc: Label = %SceneDesc
@onready var mapNameLabel: Label = %MapName
@onready var heroImage: TextureRect = %HeroImage2
@onready var heroName: Label = %HeroName2
@onready var enterSceneButton: Button = %EnterSceneBtn
@onready var resumeGameButton: Button = %resumeGameButton
@onready var backHomeButton: Button = %BackHomeBtn
@onready var shopButton: Button = %shopButton

var sceneGroup := ButtonGroup.new()
var sceneByCell: Dictionary = {}
var selectedSaveId := ""
var selectedSceneSize := 0
var selectedRun: Dictionary = {}


func _ready() -> void:
	var payload: Dictionary = Kernel.Scene.ConsumePayload()
	selectedSaveId = str(payload.get("characterId", Kernel.Roster.CurrentId()))
	backHomeButton.pressed.connect(backToHome)
	shopButton.pressed.connect(openShop)
	enterSceneButton.pressed.connect(onEnterGame)
	resumeGameButton.pressed.connect(resumeGame)
	sceneGroup.pressed.connect(onScenePressed)
	if not Kernel.Roster.isUniqueId(selectedSaveId):
		selectedSaveId = ""
		mapNameLabel.text = "请先选择角色"
		sceneDesc.text = "请返回主页选择角色。"
		enterSceneButton.disabled = true
		resumeGameButton.disabled = true
		shopButton.disabled = true
		return
	var entry: Dictionary = Kernel.Roster.EntryOf(selectedSaveId)
	heroName.text = selectedSaveId
	applyArt(heroImage, portraitDefine.ForHero(entryHeroKey(entry)))
	selectedRun = AdventureMgr.Instance.runForCharacter(selectedSaveId)
	buildSceneCells()
	selectedSceneSize = rememberedSceneSize()
	var savedMap: Dictionary = selectedRun.get("map", {})
	var savedSize := int(savedMap.get("width", 0))
	if savedSize > 0:
		selectedSceneSize = savedSize
	var target: Button = null
	for cell in sceneByCell:
		if int((sceneByCell[cell] as Dictionary).get("size", 0)) == selectedSceneSize:
			target = cell as Button
			break
	if target == null and sceneCellBox.get_child_count() > 0:
		target = sceneCellBox.get_child(0) as Button
	if target != null:
		target.button_pressed = true
		onScenePressed(target)
	updateEnterLabel()
	if bool(payload.get("resumeError", false)) and UIMgr.IsLive():
		UIMgr.Instance.Toast("无法恢复该游戏记录，原记录已保留")


func backToHome() -> void:
	await Kernel.Scene.ChangeScene(ConstDefine.SCENE_CHARACTER_SELECT, {"characterId": selectedSaveId})


func openShop() -> void:
	if not UIMgr.IsLive() or not Kernel.Roster.isUniqueId(selectedSaveId):
		return
	if Kernel.Account.AuthUid() == 0:
		UIMgr.Instance.Toast("账号尚未就绪")
		return
	if UIMgr.Instance.IsViewOpen(&"shop"):
		return
	selectedRun = AdventureMgr.Instance.runForCharacter(selectedSaveId)
	var previousData: Dictionary = Kernel.Saves.Data.duplicate(true)
	if not Kernel.Roster.Select(selectedSaveId):
		return
	var ready := false
	if Kernel.Roster.boundCharacterId == selectedSaveId:
		ready = true
	else:
		var state: Dictionary = Kernel.Roster.characterState(selectedSaveId)
		if state.is_empty() and not selectedRun.is_empty():
			state = selectedRun.get("characterState", {}) as Dictionary
		if not state.is_empty():
			ready = Kernel.Roster.restoreCharacterState(selectedSaveId, state)
		else:
			ready = Kernel.Roster.startFreshCharacter(selectedSaveId)
	if not ready:
		Kernel.Saves.Data = previousData
		Kernel.Roster.prepareLoadedCharacters(false)
		Kernel.Saves.MarkDirty()
		UIMgr.Instance.Toast("无法读取该角色的数据")
		return
	var shop = UIMgr.Instance.OpenPopup(&"shop", {"beginChange": beginShopChange, "commitChange": commitShopChange}, true)
	if shop == null:
		Kernel.Saves.Data = previousData
		Kernel.Roster.prepareLoadedCharacters(false)
		Kernel.Saves.MarkDirty()


func beginShopChange() -> Dictionary:
	var state: Dictionary = Kernel.Roster.captureCharacterState(selectedSaveId)
	if not state.is_empty():
		state["sharedCurrencies"] = Kernel.Roster.sharedCurrencies().duplicate(true)
	return state


func commitShopChange(previousState: Dictionary) -> bool:
	var state := Kernel.Roster.captureCharacterState(selectedSaveId)
	if state.is_empty():
		return false
	var saved := true
	if not selectedRun.is_empty():
		var updatedRun := selectedRun.duplicate(true)
		updatedRun["characterState"] = state
		var record = runSnapshot.new(Kernel.Account.AuthUid(), selectedSaveId, true)
		saved = record.Save(updatedRun)
		if saved:
			selectedRun = updatedRun
	if saved:
		saved = Kernel.Roster.saveCharacterState(selectedSaveId, state)
	if not saved:
		var shared: Dictionary = previousState.get("sharedCurrencies", {})
		if not shared.is_empty():
			if DataMgr.IsLive() and DataMgr.Instance.IsFeatherRemote():
				shared = shared.duplicate(true)
				shared["feather"] = DataMgr.Instance.GetCurrency("feather")
			Kernel.Roster.sharedCurrencies().assign(shared)
		Kernel.Roster.restoreCharacterState(selectedSaveId, previousState)
	return saved


func updateEnterLabel() -> void:
	var hasRole := Kernel.Roster.isUniqueId(selectedSaveId)
	resumeGameButton.disabled = not hasRole or selectedRun.is_empty()
	enterSceneButton.disabled = not hasRole or selectedSceneSize <= 0
	enterSceneButton.text = "开始新游戏" if not selectedRun.is_empty() else "进入场景"


func rememberedSceneSize() -> int:
	if not Kernel.Saves.IsHydrated():
		return 0
	# 读存档里的场景尺寸 .
	var _saved := int(Kernel.Saves.GetValue("settings/sceneSize", 0))
	if _saved <= 0:
		return 0
	# 确认尺寸仍在场景表内 .
	for _row in scenePool():
		if int((_row as Dictionary).get("size", 0)) == _saved:
			return _saved
	return 0



# 切回职业选择页 .


func buildSceneCells() -> void:
	clearBox(sceneCellBox)
	sceneByCell.clear()
	# 逐个场景尺寸建格 .
	for _row in scenePool():
		# 读地图边长 .
		var _mapSize := int((_row as Dictionary).get("size", 0))
		if _mapSize <= 0:
			continue
		# 实例化头像格作场景格 .
		var _cell: Button = portraitCellScene.instantiate()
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


func scenePool() -> Array:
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


func onScenePressed(cell: Button) -> void:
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
	updateEnterLabel()


# 根据所选角色是否有记录更新返回游戏和新游戏按钮。


func resumeGame() -> void:
	if resumeGameButton.disabled or selectedSaveId.is_empty():
		return
	var data: Dictionary = AdventureMgr.Instance.runForCharacter(selectedSaveId)
	var previousId := Kernel.Roster.CurrentId()
	var previousState: Dictionary = Kernel.Roster.captureCharacterState(previousId)
	if data.is_empty() or not Kernel.Roster.Select(selectedSaveId):
		selectedRun = {}
		updateEnterLabel()
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("未找到该角色的游戏记录")
		return
	var state: Dictionary = Kernel.Roster.characterState(selectedSaveId)
	if state.is_empty():
		state = data.get("characterState", {})
	if not Kernel.Roster.restoreCharacterState(selectedSaveId, state):
		if not previousId.is_empty():
			Kernel.Roster.Select(previousId)
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("角色记录不完整，无法返回游戏")
		return
	resumeGameButton.disabled = true
	enterSceneButton.disabled = true
	var savedMap: Dictionary = data.get("map", {})
	var scenePath := "user://scenes/scene_%d.json" % int(savedMap.get("width", 0))
	if FileAccess.file_exists(scenePath):
		AdventureMgr.Instance.SetPendingMapPath(scenePath)
	AdventureMgr.Instance.requestResume()
	var changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_WORLD)
	if not changed:
		if not previousId.is_empty() and not previousState.is_empty():
			Kernel.Roster.Select(previousId)
			Kernel.Roster.restoreCharacterState(previousId, previousState)
		AdventureMgr.Instance.takeResumeRequest()
		AdventureMgr.Instance.TakePendingMapPath()
		resumeGameButton.disabled = false
		enterSceneButton.disabled = false


# 确认进游戏 , 保存角色与场景数据后切到世界场景 .


func onEnterGame() -> void:
	if selectedSceneSize <= 0 or enterSceneButton.disabled:
		return
	if not selectedRun.is_empty():
		if UIMgr.IsLive():
			UIMgr.Instance.Confirm("开始新游戏", "开始新游戏将覆盖当前角色保存的地图进度，确定继续吗？",
				func() -> void: enterSelectedScene(true), Callable(), "开始新游戏", "取消")
		return
	await enterSelectedScene(false)


# 保存场景入口配置并进入世界。


func enterSelectedScene(replaceRun: bool) -> void:
	if enterSceneButton.disabled:
		return
	enterSceneButton.disabled = true
	if selectedSaveId.is_empty() or not Kernel.Roster.Select(selectedSaveId):
		enterSceneButton.disabled = false
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("角色编号无效或重复")
		return
	# 地图文件保存路径 .
	var _path := "user://scenes/scene_%d.json" % selectedSceneSize
	# 初始地图数据。
	var _sceneDoc := {
		"id": "scene_%d" % selectedSceneSize,
		"width": selectedSceneSize,
		"height": selectedSceneSize,
	}
	if not mapGenerator.SaveMap(_sceneDoc, _path):
		enterSceneButton.disabled = false
		return
	if replaceRun and Kernel.Roster.characterState(selectedSaveId).is_empty() and not selectedRun.is_empty():
		if not Kernel.Roster.restoreCharacterState(selectedSaveId, selectedRun.get("characterState", {}) as Dictionary):
			enterSceneButton.disabled = false
			return
	if not Kernel.Roster.startFreshCharacter(selectedSaveId):
		enterSceneButton.disabled = false
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("无法初始化所选角色")
		return
	if replaceRun:
		var currentSnapshot = load("res://Assets/Scripts/Adventure/RunSnapshot.gd").forCurrentCharacter(true)
		currentSnapshot.Clear()
	AdventureMgr.Instance.SetPendingMapPath(_path)
	# 切到世界场景 .
	var _changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.SCENE_WORLD)
	if not _changed:
		enterSceneButton.disabled = false
# 存档条目的英雄键：hero 留空时从 id（<名称>_<序号>）取名称段。


func entryHeroKey(entry: Dictionary) -> String:
	# 优先取存档记录的 hero .
	var _hero := str(entry.get("hero", "")).strip_edges()
	if not _hero.is_empty():
		return _hero
	# 从存档 id 拆出职业名 .
	var _id := str(entry.get("id", ""))
	# 找最后的下划线位置 .
	var _cut := _id.rfind("_")
	return _id.substr(0, _cut) if _cut > 0 else _id
# 把头像配置里的贴图套到目标贴图控件 .


func applyArt(target: TextureRect, portrait: Dictionary) -> void:
	# 取头像贴图路径 .
	var _texturePath: String = str(portrait.get("tex", ""))
	if not _texturePath.is_empty():
		target.texture = load(_texturePath)



# 清空容器里的全部子节点 .


func clearBox(box: Node) -> void:
	# 逐个清理子节点 .
	for _child in box.get_children():
		box.remove_child(_child)
		_child.queue_free()


