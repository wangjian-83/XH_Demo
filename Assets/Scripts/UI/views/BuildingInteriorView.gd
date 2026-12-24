extends UIView

# 建筑内景占位视图（类似战斗界面的全屏独立虚拟空间）：按建筑的 insideNpcs 在屋名单刷出屋里 NPC，
# 直到正式内景场景出现前的过渡实现。世界不冻结，NPC 的 AI 继续跑，进屋出屋时名单跟着事件实时刷新。
# Esc 或点返回离开。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

# 标题文字（建筑名）
@onready var titleLabel: Label = %Title
# 副标题（在屋人数）
@onready var subtitleLabel: Label = %Subtitle
# 屋内 NPC 摆放容器
@onready var npcRow: HBoxContainer = %NpcRow
# 空状态提示
@onready var emptyHint: Label = %EmptyHint
# 返回按钮
@onready var backButton: Button = %BackButton
# 场景背景底色
@onready var backdrop: ColorRect = %Backdrop

# 打开时传入的建筑物件（在屋名单的活引用）
var building: Dictionary = {}


# 打开：读建筑物件与在屋名单，摆出屋里的人，并订阅进屋/出屋事件跟随刷新。
func OnOpen() -> void:
	var _raw: Variant = Args.get("building", null)
	building = _raw if _raw is Dictionary else {}
	backButton.pressed.connect(OnBackPressed)
	titleLabel.text = str(building.get("name", "建筑"))
	backdrop.color = Color(0.07, 0.06, 0.05, 1.0)
	Kernel.Events.Subscribe(Topics.NPC_ENTERED_BUILDING, OnNpcInsideChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.NPC_LEFT_BUILDING, OnNpcInsideChanged, 0, false, self)
	FillInside()


# 进屋或出屋事件：是自己这栋楼的就重刷名单，别的楼不管。
func OnNpcInsideChanged(payload: Variant) -> void:
	if not (payload is Dictionary) or building.is_empty():
		return
	var _cell: Array = (payload as Dictionary).get("buildingCell", [])
	var _selfCell: Array = [int(building.get("x", -1)), int(building.get("y", -1))]
	if _cell is Array and (_cell as Array).size() >= 2 \
			and (int((_cell as Array)[0]) != int(_selfCell[0])
				or int((_cell as Array)[1]) != int(_selfCell[1])):
		return
	FillInside()


# 按在屋名单刷新屋内 NPC：id + 名字，名字下面一小字。
func FillInside() -> void:
	for _child in npcRow.get_children():
		npcRow.remove_child(_child)
		_child.queue_free()
	var _inside: Array = building.get("insideNpcs", []) if building.get("insideNpcs", []) is Array else []
	subtitleLabel.text = "在屋 %d 人" % _inside.size()
	emptyHint.visible = _inside.is_empty()
	if _inside.is_empty():
		emptyHint.text = "屋里没有人。"
		return
	var _npcs := GEN.LoadNpcs()
	for _raw in _inside:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _npcId := str(_entry.get("id", ""))
		var _variant := str(_entry.get("variant", ""))
		var _row := GEN.NpcOf(_npcs, _variant) if not _variant.is_empty() else {}
		if _row.is_empty():
			_row = GEN.NpcOf(_npcs, _npcId)
		var _display := str(_entry.get("name", ""))
		if _display.is_empty():
			_display = str(_row.get("name", _npcId))
		AddNpcTile(_display, str(_row.get("portrait", "")))


# 加一个屋内 NPC 卡：立绘图 + 名字。
func AddNpcTile(display: String, portrait: String) -> void:
	var _card := PanelContainer.new()
	_card.custom_minimum_size = Vector2(190, 280)
	npcRow.add_child(_card)
	var _margin := MarginContainer.new()
	_margin.add_theme_constant_override("margin_left", 12)
	_margin.add_theme_constant_override("margin_top", 12)
	_margin.add_theme_constant_override("margin_right", 12)
	_margin.add_theme_constant_override("margin_bottom", 12)
	_card.add_child(_margin)
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_margin.add_child(_box)
	var _art := TextureRect.new()
	_art.custom_minimum_size = Vector2(150, 200)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not portrait.is_empty():
		_art.texture = Kernel.Assets.LoadTexture(portrait)
	_box.add_child(_art)
	var _name := Label.new()
	_name.text = display
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 20)
	_box.add_child(_name)


# 返回：关掉内景界面回到世界。
func OnBackPressed() -> void:
	Close()


# Esc 或返回键关闭。
func OnBack() -> bool:
	Close()
	return true


# 关闭时退订事件，避免界面已关还收消息。
func _exit_tree() -> void:
	Kernel.Events.UnsubscribeOwner(self)
