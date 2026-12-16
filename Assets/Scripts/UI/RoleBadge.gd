extends Control

# 左上角主角名片, 只读队伍第一位, 显示姓名与等级, 队伍变化时刷新 .

# 角色头像工具 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 阶位取色工具 .
const ITEM_GRADE := preload("res://Assets/Scripts/UI/ItemGrade.gd")

# 头像框 .
@onready var avatar: Panel = $Avatar
# 名字条 .
@onready var nameBar: PanelContainer = $NameBar
# 等级条 .
@onready var levelBar: PanelContainer = $LevelBar
# 名字标签 .
@onready var nameLabel: Label = %Name
# 等级标签 .
@onready var levelLabel: Label = %Level
# 头像贴图 .
@onready var portrait: TextureRect = %Portrait

# 三种框的原始样式, 刷稀有度时只换边色 .
var baseStyles: Dictionary = {}


# 订阅角色变化并缓存原始样式 .
func _ready() -> void:
	# 内核节点 .
	var _kernel := get_node_or_null("/root/Kernel")
	if _kernel != null and _kernel.Events != null:
		_kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	# 缓存三种框的原始样式 .
	for _bar in [avatar, nameBar, levelBar]:
		# 当前面板样式 .
		var _style: StyleBox = _bar.get_theme_stylebox("panel")
		if _style != null:
			baseStyles[_bar] = _style.duplicate()
	Refresh()


# 角色变化时刷新 .
func OnProfileChanged(_payload: Variant) -> void:
	Refresh()


# 重读队伍首位并刷新名片内容 .
func Refresh() -> void:
	# 队伍首位英雄 id .
	var _heroId := ""
	if MetaMgr.IsLive():
		# 当前队伍列表 .
		var _team: Array = MetaMgr.Instance.Team()
		if not _team.is_empty():
			_heroId = str(_team[0])
	# 默认显示名 .
	var _heroName := "领主"
	# 英雄称号 .
	var _heroTitle := ""
	# 默认等级 .
	var _level := 1
	portrait.texture = null
	# 先把三种框还原成原始样式 .
	for _bar in [avatar, nameBar, levelBar]:
		# 缓存的原始样式 .
		var _baseStyle: StyleBox = baseStyles.get(_bar)
		if _baseStyle != null:
			_bar.add_theme_stylebox_override("panel", _baseStyle.duplicate())
	if not _heroId.is_empty():
		if DataMgr.IsLive():
			# 英雄基础数据 .
			var _base: Dictionary = DataMgr.Instance.Hero(_heroId)
			_heroName = str(_base.get("name", _heroName))
			_heroTitle = str(_base.get("title", ""))
			# 角色头像贴图 .
			var _portraitTexture: Texture2D = HERO_PORTRAIT.Texture(Kernel.Assets, _base)
			if _portraitTexture == null:
				_portraitTexture = Kernel.Assets.LoadIcon(str(_base.get("icon", "knight-banner")))
			portrait.texture = _portraitTexture
			# 稀有度对应的边框色 .
			var _gradeColor := ITEM_GRADE.RarityColor(_base)
			# 三种框统一套稀有度边色 .
			for _bar in [avatar, nameBar, levelBar]:
				ITEM_GRADE.ApplyPanelBorder(_bar, _gradeColor)
		# 英雄当前等级 .
		var _heroLevel := int(MetaMgr.Instance.HeroLevel(_heroId))
		if _heroLevel > 0:
			_level = _heroLevel
	nameLabel.text = _heroName
	# 下条是称号加等级, 没称号只显示等级 .
	levelLabel.text = ("%s · Lv.%d" % [_heroTitle, _level]) if not _heroTitle.is_empty() \
		else ("Lv.%d" % _level)
