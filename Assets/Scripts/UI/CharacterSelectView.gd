extends Control

const portraitCellScene := preload("res://Assets/Resources/UI/CharacterSelect/PortraitCell.tscn")
const portraitDefine := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")

@onready var heroPage: Control = %SelectHero
@onready var homePage: Control = %HomePage
@onready var heroBox: VBoxContainer = %CellBox
@onready var saveBox: VBoxContainer = %SaveCellBox
@onready var heroImage: TextureRect = %HeroImage
@onready var heroDesc: Label = %DescLabel
@onready var heroName: Label = %HeroName
@onready var saveName: Label = %HeroName2
@onready var saveHeroImage: TextureRect = %HeroImage2
@onready var roleDescription: Label = %roleDescription
@onready var backButton: Button = %BackButton
@onready var confirmButton: Button = %ConfirmButton
@onready var createHeroButton: Button = %CreateHeroBtn
@onready var enterCampButton: Button = %enterCampButton
@onready var deleteCharacterButton: Button = %deleteCharacterButton
@onready var backHomeButton: Button = %BackHomeBtn

var heroGroup := ButtonGroup.new()
var saveGroup := ButtonGroup.new()
var heroByCell: Dictionary = {}
var saveByCell: Dictionary = {}
var selectedHero: Dictionary = {}
var selectedSaveId := ""
var pendingSaveId := ""
var deletingCharacter := false


func _ready() -> void:
	backButton.pressed.connect(showHome)
	backHomeButton.pressed.connect(backToLogin)
	createHeroButton.pressed.connect(showHeroPage)
	enterCampButton.pressed.connect(enterCamp)
	deleteCharacterButton.pressed.connect(confirmDeleteCharacter)
	confirmButton.pressed.connect(confirmHero)
	heroGroup.pressed.connect(onHeroPressed)
	saveGroup.pressed.connect(onSavePressed)
	buildHeroCells()
	var payload: Dictionary = Kernel.Scene.ConsumePayload()
	pendingSaveId = str(payload.get("characterId", ""))
	showHome()


func showHome() -> void:
	heroPage.visible = false
	homePage.visible = true
	rebuildSaveCells(pendingSaveId)
	pendingSaveId = ""


func showHeroPage() -> void:
	homePage.visible = false
	heroPage.visible = true


func backToLogin() -> void:
	if not deletingCharacter:
		# 回登录页先断开会话长连接, 避免旧会话挂着占线 .
		if is_instance_valid(Kernel) and Kernel.Social != null and Kernel.Social.has_method("DisconnectChat"):
			Kernel.Social.DisconnectChat("returnLogin")
		await Kernel.Scene.ChangeScene(ConstDefine.SCENE_LOGIN)


func confirmHero() -> void:
	if selectedHero.is_empty() or deletingCharacter:
		return
	var entry: Dictionary = Kernel.Roster.Create(heroKey(selectedHero), str(selectedHero.get("name", "")))
	pendingSaveId = str(entry.get("id", ""))
	showHome()


func rebuildSaveCells(selectId: String) -> void:
	clearBox(saveBox)
	saveByCell.clear()
	var cells: Array[Button] = []
	for entry in Kernel.Roster.List():
		var cell := makeCell(entryHeroKey(entry), saveGroup)
		saveBox.add_child(cell)
		saveByCell[cell] = entry
		cells.append(cell)
	var targetId := selectId if not selectId.is_empty() else Kernel.Roster.CurrentId()
	var target: Button = cells.back() if not cells.is_empty() else null
	for cell in cells:
		if str((saveByCell[cell] as Dictionary).get("id", "")) == targetId:
			target = cell
			break
	if target != null:
		target.button_pressed = true
		onSavePressed(target)
	else:
		selectedSaveId = ""
		saveName.text = "暂无角色"
		saveHeroImage.texture = null
		roleDescription.text = "创建角色后，选择角色进入营地。"
		updateRoleButtons()


func onSavePressed(cell: Button) -> void:
	if deletingCharacter:
		return
	var entry: Dictionary = saveByCell.get(cell, {})
	if entry.is_empty():
		return
	selectedSaveId = str(entry.get("id", ""))
	saveName.text = selectedSaveId
	var heroTag := entryHeroKey(entry)
	applyArt(saveHeroImage, portraitDefine.ForHero(heroTag))
	roleDescription.text = "角色 · %s\n职业 · %s\n\n选择进入营地后，可以继续该角色的游戏或选择新场景。" % [selectedSaveId, heroTag]
	updateRoleButtons()


func updateRoleButtons() -> void:
	var hasRole := Kernel.Roster.isUniqueId(selectedSaveId)
	enterCampButton.disabled = deletingCharacter or not hasRole
	deleteCharacterButton.disabled = deletingCharacter or not hasRole


func enterCamp() -> void:
	if deletingCharacter or not Kernel.Roster.isUniqueId(selectedSaveId):
		return
	enterCampButton.disabled = true
	var changed: bool = await Kernel.Scene.ChangeScene(ConstDefine.sceneCamp, {"characterId": selectedSaveId})
	if not changed:
		updateRoleButtons()


func buildHeroCells() -> void:
	clearBox(heroBox)
	heroByCell.clear()
	var first: Button = null
	for hero in heroPool():
		var cell := makeCell(heroKey(hero), heroGroup)
		heroBox.add_child(cell)
		heroByCell[cell] = hero
		if first == null:
			first = cell
	if first != null:
		first.button_pressed = true
		onHeroPressed(first)


func heroPool() -> Array:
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


func heroKey(hero: Dictionary) -> String:
	# 优先取职业 tag .
	var _tag := str(hero.get("tag", "")).strip_edges()
	if not _tag.is_empty():
		return _tag
	return str(hero.get("name", "")).strip_edges()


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


# 生成一个职业或存档头像格 .


func makeCell(heroTag: String, group: ButtonGroup) -> Button:
	# 实例化头像格 .
	var _cell: Button = portraitCellScene.instantiate()
	_cell.button_group = group
	_cell.Setup(portraitDefine.ForHero(heroTag))
	return _cell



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


func onHeroPressed(cell: Button) -> void:
	# 取格对应的职业定义 .
	var _hero: Dictionary = heroByCell.get(cell, {})
	if _hero.is_empty():
		return
	selectedHero = _hero
	# 取职业头像参数 .
	var _portrait := portraitDefine.ForHero(heroKey(_hero))
	applyArt(heroImage, _portrait)
	heroDesc.text = "%s %s\n%s" % [
		str(_hero.get("name", "")), str(_hero.get("title", "")), str(_hero.get("desc", "")),
	]
	heroName.text = str(_hero.get("name", ""))



# 确认职业后在主页选中新角色。


func confirmDeleteCharacter() -> void:
	if deletingCharacter or not Kernel.Roster.isUniqueId(selectedSaveId):
		return
	var targetId := selectedSaveId
	if UIMgr.IsLive():
		UIMgr.Instance.Confirm("删除角色",
			"确定永久删除角色「%s」及其游戏记录和地图吗？此操作无法撤销。" % targetId,
			func() -> void: deleteSelectedCharacter(targetId), Callable(), "删除角色", "取消")


# 删除时锁定主页控件。


func setDeleteBusy(value: bool) -> void:
	deletingCharacter = value
	createHeroButton.disabled = value
	enterCampButton.disabled = value or not Kernel.Roster.isUniqueId(selectedSaveId)
	backHomeButton.disabled = value
	backButton.disabled = value
	for cell in saveByCell:
		(cell as Button).disabled = value
	deleteCharacterButton.disabled = value or not Kernel.Roster.isUniqueId(selectedSaveId)


# 先保存名册删除结果，再清理该角色的独立地图快照。


func deleteSelectedCharacter(id: String) -> void:
	if deletingCharacter or selectedSaveId != id or not Kernel.Roster.isUniqueId(id):
		return
	var uid := Kernel.Account.AuthUid()
	if uid == 0:
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("账号尚未就绪，无法删除角色")
		return
	var rows: Array = Kernel.Roster.List()
	var index := 0
	for i in range(rows.size()):
		if str((rows[i] as Dictionary).get("id", "")) == id:
			index = i
			break
	var backup: Dictionary = Kernel.Saves.Data.duplicate(true)
	setDeleteBusy(true)
	if not Kernel.Roster.deleteCharacter(id):
		setDeleteBusy(false)
		return
	var result: Dictionary = await Kernel.Saves.FlushAsync()
	if not bool(result.get("ok", false)):
		Kernel.Saves.Data = backup
		Kernel.Saves.MarkDirty()
		setDeleteBusy(false)
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("删除未能保存，请稍后重试")
		return
	var snapshotScript = load("res://Assets/Scripts/Adventure/RunSnapshot.gd")
	var cleaned: bool = snapshotScript.removeCharacterRecords(uid, id)
	var exitResumeStore = load("res://Assets/Scripts/Adventure/ExitResumeStore.gd")
	exitResumeStore.clear(uid, id)
	var remaining: Array = Kernel.Roster.List()
	pendingSaveId = str((remaining[mini(index, remaining.size() - 1)] as Dictionary).get("id", "")) if not remaining.is_empty() else ""
	selectedSaveId = ""
	setDeleteBusy(false)
	rebuildSaveCells(pendingSaveId)
	pendingSaveId = ""
	updateRoleButtons()
	if UIMgr.IsLive():
		UIMgr.Instance.Toast("角色及地图记录已删除" if cleaned else "角色已删除，部分本地地图文件清理失败")
