extends UIView

# 天赋面板：读角色绑定的天赋树，按品质截断档位、按角色等级解锁 。
# 激活结果存回养成存档，并参与英雄属性与技能结算 。

const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")
const TALENT_SCRIPT := preload("res://Assets/Scripts/Data/Talent.gd")

const C_GOLD := ConstDefine.COLOR_GOLD
const C_TEXT := ConstDefine.COLOR_TEXT
const C_MUTED := ConstDefine.COLOR_MUTED
const C_PANEL2 := ConstDefine.COLOR_PANEL_2
const C_BORDER := ConstDefine.COLOR_BORDER
# 点选中的目标（待激活 / 待重置） .
const C_SELECT := Color(0.35, 0.62, 1.0)
# 已激活 .
const C_ACTIVE := Color(0.38, 0.82, 0.45)

# 属性显示名 .
const ATTR_LABELS := {
	"atk": "攻击", "atkPct": "攻击%", "maxHp": "生命", "maxHpPct": "生命%",
	"maxMp": "法力", "def": "防御", "defPct": "防御%", "speed": "速度",
	"speedPct": "速度%", "crit": "暴击", "dodge": "闪避", "critDamage": "暴伤",
	"thorns": "反伤", "skillDamage": "技能伤害",
}
# 比例型属性（按百分比显示） .
const RATIO_KEYS := ["atkPct", "maxHpPct", "defPct", "speedPct", "crit", "dodge", "thorns", "skillDamage"]

@onready var board: Panel = %Board
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]
@onready var heroLabel: Label = %HeroLabel
@onready var tierContent: Control = %TierContent
@onready var closeButton: Button = %CloseButton
@onready var descriptionBox: Panel = %DescriptionBox
@onready var detailBody: Label = %DetailBody
@onready var activateButton: Button = %ActivateButton
@onready var resetButton: Button = %ResetButton

var panelDrag = null

# 当前角色 .
var heroId := "剑客"
# 角色等级（决定档位解锁） .
var heroLevel := 1
# 品质截断的最高档位 .
var qualityCap := 30
# 天赋树档位：[{level, nodeIds, nodes}] .
var tiers: Array = []
# tscn 里的行 .
var rows: Array = []
# 每档已激活节点下标 .
var chosenState: Array = []
# 每档是否已解锁（角色等级 >= 档位等级） .
var unlockedState: Array = []
# 每档的待激活下标（-1 = 未选），允许多档同时待选 .
var pendingByTier: Array = []
# 最后点选的档位（重置目标） .
var lastTier := -1


func OnOpen() -> void:
	closeButton.pressed.connect(func() -> void: Close())
	StyleDescriptionBox()
	StyleActionButtons()
	activateButton.pressed.connect(OnActivate)
	resetButton.pressed.connect(OnReset)
	LoadHeroTalent()
	CollectRows()
	BindCells()
	ApplyTiersToRows()
	RefreshRows()
	ShowFirstChosen()
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(board, board, self, dragStrips)


# 读角色、天赋树与已激活选择 .
func LoadHeroTalent() -> void:
	var _meta = MetaMgr.Instance
	var _data = DataMgr.Instance
	heroId = "剑客"
	if MetaMgr.IsLive():
		var _liveTeam: Array = _meta.Team()
		if not _liveTeam.is_empty():
			heroId = str(_liveTeam[0])
	var _hero: Dictionary = _data.Hero(heroId)
	var _title := str(_hero.get("title", ""))
	var _name := str(_hero.get("name", heroId))
	heroLabel.text = "%s · %s" % [_name, _title] if not _title.is_empty() else _name
	qualityCap = TALENT_SCRIPT.QualityLevelCap(int(float(_hero.get("rarity", 1.0))))
	heroLevel = int(_meta.HeroLevel(heroId)) if MetaMgr.IsLive() else 1
	var _picks: Dictionary = _meta.HeroTalentPicks(heroId) if MetaMgr.IsLive() else {}
	tiers = []
	chosenState = []
	unlockedState = []
	pendingByTier = []
	lastTier = -1
	var _tree: Dictionary = _data.TalentTree(str(_hero.get("talentId", "")))
	for _rawTier in _tree.get("nodes", []):
		var _tier: Dictionary = _rawTier
		var _nodeIds: Array = []
		var _nodes: Array = []
		for _rawId in _tier.get("nodeIds", []):
			var _nodeId := str(_rawId)
			var _node: Dictionary = _data.TalentNode(_nodeId)
			if _node.is_empty():
				continue
			_nodeIds.append(_nodeId)
			_nodes.append(_node)
		if _nodes.is_empty():
			continue
		tiers.append({"level": int(_tier.get("level", 0)), "nodeIds": _nodeIds, "nodes": _nodes})
	tiers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("level", 0)) < int(b.get("level", 0)))
	for _tier in tiers:
		var _tierDict: Dictionary = _tier
		var _pickedId := str(_picks.get(str(int(_tierDict.get("level", 0))), ""))
		chosenState.append((_tierDict.get("nodeIds", []) as Array).find(_pickedId))
		unlockedState.append(int(_tierDict.get("level", 0)) <= heroLevel)
		pendingByTier.append(-1)


# 行与档位对齐：超出品质上限或数据没有的档位整行隐藏 .
func ApplyTiersToRows() -> void:
	for _i in range(rows.size()):
		var _row: Control = rows[_i]
		var _visible := _i < tiers.size() and int((tiers[_i] as Dictionary).get("level", 0)) <= qualityCap
		_row.visible = _visible
		if not _visible:
			continue
		var _badgeLabel := _row.get_node_or_null("Badge/Label") as Label
		if _badgeLabel != null:
			_badgeLabel.text = "Lv %d" % int((tiers[_i] as Dictionary).get("level", 0))


# 收集 tscn 里的行（Row0、Row1…），以后新增行会被自动纳入 .
func CollectRows() -> void:
	rows = []
	for _child in tierContent.get_children():
		if _child is Control and str(_child.name).begins_with("Row"):
			rows.append(_child)
	if not rows.is_empty():
		var _last: Control = rows[rows.size() - 1]
		var _need: float = _last.position.y + _last.size.y + 8.0
		if tierContent.custom_minimum_size.y < _need:
			tierContent.custom_minimum_size.y = _need


func CellsOf(row: Control) -> Array:
	var _cells: Array = []
	for _child in row.get_children():
		if _child is Button and str(_child.name).begins_with("Cell"):
			_cells.append(_child)
	return _cells


# 给每个格子接一次点击 .
func BindCells() -> void:
	for _i in range(rows.size()):
		var _cells := CellsOf(rows[_i])
		for _j in range(_cells.size()):
			var _cell: Button = _cells[_j]
			_cell.focus_mode = Control.FOCUS_NONE
			_cell.pressed.connect(OnCellPressed.bind(_i, _j))


# 按档位/解锁状态刷新所有行 .
func RefreshRows() -> void:
	for _i in range(rows.size()):
		var _row: Control = rows[_i]
		if not _row.visible or _i >= tiers.size():
			continue
		var _tier: Dictionary = tiers[_i]
		var _nodes: Array = _tier.get("nodes", [])
		var _unlocked := bool(unlockedState[_i])
		StyleBadge(_row, _unlocked)
		var _cells := CellsOf(_row)
		for _j in range(_cells.size()):
			var _cell: Button = _cells[_j]
			if _j >= _nodes.size():
				_cell.disabled = true
				SetCellText(_cell, "", "")
				ApplyCellStyle(_cell, C_PANEL2, C_BORDER, Color(1, 1, 1, 0))
				continue
			var _node: Dictionary = _nodes[_j]
			SetCellText(_cell, str(_node.get("name", "")), BonusText(_node.get("bonuses", [])))
			if not _unlocked:
				_cell.disabled = true
				ApplyCellStyle(_cell, C_PANEL2, C_BORDER, Color(C_MUTED.r, C_MUTED.g, C_MUTED.b, 0.6))
				continue
			var _selected := int(pendingByTier[_i]) == _j
			var _active := int(chosenState[_i]) == _j
			_cell.disabled = false
			if _selected:
				ApplyCellStyle(_cell, Color(C_SELECT.r, C_SELECT.g, C_SELECT.b, 0.22), C_SELECT, C_SELECT)
			elif _active:
				ApplyCellStyle(_cell, Color(C_ACTIVE.r, C_ACTIVE.g, C_ACTIVE.b, 0.2), C_ACTIVE, C_ACTIVE)
			else:
				ApplyCellStyle(_cell, C_PANEL2, C_BORDER, C_TEXT)


func StyleBadge(row: Control, active: bool) -> void:
	var _badge := row.get_node_or_null("Badge") as Panel
	if _badge == null:
		return
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.22) if active else C_PANEL2
	_style.border_color = C_GOLD if active else C_BORDER
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(5)
	_badge.add_theme_stylebox_override("panel", _style)
	var _label := _badge.get_node_or_null("Label") as Label
	if _label != null:
		_label.add_theme_color_override("font_color", C_GOLD if active else C_MUTED)


func SetCellText(cell: Button, nameText: String, modsText: String) -> void:
	var _name := cell.get_node_or_null("Name") as Label
	if _name != null:
		_name.text = nameText
	var _mods := cell.get_node_or_null("Mods") as Label
	if _mods != null:
		_mods.text = modsText


# 点选：任何可见且已解锁的候选都可选中；已激活档位点未激活候选只用于查看 .
func OnCellPressed(tierIndex: int, index: int) -> void:
	if tierIndex < 0 or tierIndex >= tiers.size():
		return
	# 等级不足的档位不可选 .
	if not bool(unlockedState[tierIndex]):
		detailBody.text = "该档位尚未解锁：角色等级不足"
		return
	# 上层没选（也没激活）时，下层不能选 .
	if tierIndex > 0:
		var _upperChosen := int(chosenState[tierIndex - 1]) >= 0
		var _upperPending := int(pendingByTier[tierIndex - 1]) >= 0
		if not _upperChosen and not _upperPending:
			detailBody.text = "请先选择上一档"
			return
	var _nodes: Array = (tiers[tierIndex] as Dictionary).get("nodes", [])
	if index < 0 or index >= _nodes.size():
		return
	pendingByTier[tierIndex] = index
	lastTier = tierIndex
	ShowDescription(_nodes[index])
	RefreshRows()


# 激活：按档位顺序提交所有连续待选；上层未激活时不能激活下层 .
func OnActivate() -> void:
	var _committed := 0
	for _i in range(tiers.size()):
		var _tier: Dictionary = tiers[_i]
		if int(_tier.get("level", 0)) > qualityCap:
			break
		if int(chosenState[_i]) >= 0:
			continue
		if not bool(unlockedState[_i]):
			break
		var _pending := int(pendingByTier[_i])
		if _pending < 0:
			break
		var _nodeIds: Array = _tier.get("nodeIds", [])
		if _pending >= _nodeIds.size():
			break
		if not MetaMgr.IsLive():
			detailBody.text = "养成模块未装载"
			return
		MetaMgr.Instance.SetHeroTalentPick(heroId, int(_tier.get("level", 0)), str(_nodeIds[_pending]))
		chosenState[_i] = _pending
		pendingByTier[_i] = -1
		_committed += 1
	if _committed > 0:
		lastTier = -1
		detailBody.text = "已激活 %d 个档位" % _committed
		RefreshRows()
	else:
		detailBody.text = "没有可激活的档位：先选中本档，且上层需已激活"


# 重置：最后点选的正是该档已激活的节点才允许，消耗羽毛物品，仅重置这一档 .
func OnReset() -> void:
	if lastTier < 0 or lastTier >= tiers.size():
		detailBody.text = "先点选要重置的档位"
		return
	if int(chosenState[lastTier]) < 0 or int(pendingByTier[lastTier]) != int(chosenState[lastTier]):
		detailBody.text = "只有点选已激活的节点才能重置该档"
		return
	var _data = DataMgr.Instance
	if _data == null:
		detailBody.text = "数据模块未装载"
		return
	if _data.CountItem("羽毛") < 1:
		detailBody.text = "羽毛不足：重置需要 1 个羽毛"
		return
	if not _data.TakeItem("羽毛", 1):
		detailBody.text = "羽毛不足：重置需要 1 个羽毛"
		return
	if MetaMgr.IsLive():
		MetaMgr.Instance.ClearHeroTalentPick(heroId, int((tiers[lastTier] as Dictionary).get("level", 0)))
	chosenState[lastTier] = -1
	pendingByTier[lastTier] = -1
	lastTier = -1
	detailBody.text = "已重置该档位（消耗羽毛 ×1）"
	RefreshRows()


func ShowFirstChosen() -> void:
	for _i in range(chosenState.size()):
		var _chosen := int(chosenState[_i])
		if _chosen < 0 or _i >= tiers.size():
			continue
		var _nodes: Array = (tiers[_i] as Dictionary).get("nodes", [])
		if _chosen < _nodes.size():
			ShowDescription(_nodes[_chosen])
			return
	detailBody.text = ""


func ShowDescription(node: Dictionary) -> void:
	var _desc := str(node.get("desc", "")).strip_edges()
	detailBody.text = _desc if not _desc.is_empty() else BonusText(node.get("bonuses", []))


# 加成文本：属性 + 数值；技能 = 技能名 + 等级 .
func BonusText(bonuses: Variant) -> String:
	if not (bonuses is Array):
		return ""
	var _parts: Array = []
	for _raw in (bonuses as Array):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("type", "")) == "skill":
			_parts.append("习得 %s Lv.%d" % [str(_entry.get("skillId", "")), int(_entry.get("level", 1))])
			continue
		var _key := str(_entry.get("key", ""))
		var _label := str(ATTR_LABELS.get(_key, _key))
		var _value := float(_entry.get("value", 0.0))
		if _key == "critDamage":
			_parts.append("%s +%.2f" % [_label, _value])
		elif RATIO_KEYS.has(_key):
			_parts.append("%s +%d%%" % [_label, int(round(_value * 100.0))])
		else:
			_parts.append("%s +%d" % [_label, int(round(_value))])
	return "、".join(_parts)


# 描述框底板与边框 .
func StyleDescriptionBox() -> void:
	var _style := StyleBoxFlat.new()
	_style.bg_color = ConstDefine.COLOR_PANEL_2
	_style.border_color = ConstDefine.COLOR_BORDER
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(6)
	descriptionBox.add_theme_stylebox_override("panel", _style)


# 操作按钮边框样式 .
func StyleActionButtons() -> void:
	StyleButton(activateButton)
	StyleButton(resetButton)


func StyleButton(btn: Button) -> void:
	var _normal := StyleBoxFlat.new()
	_normal.bg_color = ConstDefine.COLOR_PANEL
	_normal.border_color = ConstDefine.COLOR_BORDER
	_normal.set_border_width_all(1)
	_normal.set_corner_radius_all(5)
	_normal.content_margin_left = 8
	_normal.content_margin_right = 8
	_normal.content_margin_top = 6
	_normal.content_margin_bottom = 6
	var _hover := _normal.duplicate() as StyleBoxFlat
	_hover.bg_color = ConstDefine.COLOR_BUTTON_HOVER
	_hover.border_color = ConstDefine.COLOR_GOLD
	var _pressed := _normal.duplicate() as StyleBoxFlat
	_pressed.bg_color = ConstDefine.COLOR_BUTTON_PRESSED
	_pressed.border_color = ConstDefine.COLOR_GOLD
	btn.add_theme_stylebox_override("normal", _normal)
	btn.add_theme_stylebox_override("hover", _hover)
	btn.add_theme_stylebox_override("pressed", _pressed)
	btn.add_theme_font_size_override("font_size", 14)


func ApplyCellStyle(cell: Button, bg: Color, border: Color, textColor: Color) -> void:
	var _style := StyleBoxFlat.new()
	_style.bg_color = bg
	_style.border_color = border
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(5)
	cell.add_theme_stylebox_override("normal", _style)
	cell.add_theme_color_override("font_color", textColor)
	cell.add_theme_font_size_override("font_size", 13)
