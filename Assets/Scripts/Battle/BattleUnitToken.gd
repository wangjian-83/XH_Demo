class_name BattleUnitToken
extends Control

# 战场棋子: 立绘, 名字, 血条, 阵营色条, 位置由棋盘计算 .

# 棋子尺寸 .
const TOKEN_SIZE := Vector2(88, 108)
# 立绘缩放基准 .
const ART_SCALE := 0.8
# 描边缩放 .
const OUTLINE_SCALE := 1.05
# 描边着色器 .
const OUTLINE_SHADER := preload("res://Assets/Resources/Shaders/UnitTargetOutline.gdshader")
# 状态身体着色器 .
const STATUS_BODY_SHADER := preload("res://Assets/Resources/Shaders/UnitStatusBody.gdshader")
# 状态光环着色器 .
const STATUS_AURA_SHADER := preload("res://Assets/Resources/Shaders/UnitStatusAura.gdshader")
# 光环缩放 .
const AURA_SCALE := 1.14
# 身体底色档位 .
const BODY_MODES := {"petrify": 1, "freeze": 2, "frozen": 3, "burn": 4, "paralyze": 5, "poison": 6}
# 动效位 .
const FX_BITS := {"flame": 1, "ember": 2, "arc": 4, "flash": 8, "jitter": 16, "bubble": 32, "shard": 64}
# 身体动效掩码 .
const BODY_FX_MASK := 1 | 2 | 8 | 16 | 32
# 光环动效掩码 .
const AURA_FX_MASK := 1 | 2 | 4 | 64
# 视图逻辑 .
@warning_ignore("shadowed_global_identifier")
# 视图纯计算脚本 .
const BATTLE_VIEW_LOGIC := preload("res://Assets/Scripts/Battle/BattleViewLogic.gd")

# 单位 uid .
var Uid := ""
# 阵营 .
var Side := "blue"
# 描边模式 .
var OutlineMode := ""

# 立绘 .
var sprite: TextureRect
# 描边层 .
var outline: TextureRect
# 状态光环 .
var statusAura: TextureRect
# 身体材质 .
var bodyMaterial: ShaderMaterial
# 光环材质 .
var auraMaterial: ShaderMaterial
# 状态定义缓存 .
var statusDefs: Dictionary = {}
# 名字标签 .
var nameLabel: Label
# 血条底 .
var hpBack: Panel
# 血条填充 .
var hpFill: ColorRect
# 阵营色条 .
var band: ColorRect
# 血条宽 .
var barWidth := TOKEN_SIZE.x - 16.0
# 是否已死 .
var dead := false


# 按单位数据建棋子节点 .
func Setup(unit: Dictionary) -> void:
	custom_minimum_size = TOKEN_SIZE
	size = TOKEN_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Uid = str(unit.get("uid", ""))
	Side = str(unit.get("side", "blue"))
	# 占地尺寸, 缺省 1 乘 1 .
	var _footprint := Vector2i(1, 1)
	# 原始 size 字段 .
	var _rawSize: Variant = unit.get("size", Vector2i(1, 1))
	if _rawSize is Vector2i:
		_footprint = _rawSize
	# 按占地算出立绘与血条布局 .
	var _layout := BATTLE_VIEW_LOGIC.TokenLayout(_footprint, TOKEN_SIZE, ART_SCALE, OUTLINE_SCALE, AURA_SCALE)
	barWidth = float(_layout["barWidth"])
	# 阵营色条 .
	band = ColorRect.new()
	band.position = _layout["bandPos"]
	band.size = _layout["bandSize"]
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	# 立绘图片层 .
	sprite = TextureRect.new()
	sprite.position = _layout["spritePos"]
	sprite.size = _layout["spriteSize"]
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.pivot_offset = _layout["spritePivot"]
	sprite.scale = _layout["spriteScale"]
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 身体状态材质 .
	bodyMaterial = ShaderMaterial.new()
	bodyMaterial.shader = STATUS_BODY_SHADER
	sprite.material = bodyMaterial
	# 描边层, 与立绘同尺寸 .
	outline = TextureRect.new()
	outline.position = _layout["outlinePos"]
	outline.size = sprite.size
	outline.expand_mode = sprite.expand_mode
	outline.stretch_mode = sprite.stretch_mode
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.pivot_offset = _layout["artPivot"]
	outline.scale = _layout["outlineScale"]
	outline.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 描边材质 .
	var _outlineMaterial := ShaderMaterial.new()
	_outlineMaterial.shader = OUTLINE_SHADER
	outline.material = _outlineMaterial
	outline.visible = false
	# 状态光环层 .
	statusAura = TextureRect.new()
	statusAura.position = _layout["outlinePos"]
	statusAura.size = sprite.size
	statusAura.expand_mode = sprite.expand_mode
	statusAura.stretch_mode = sprite.stretch_mode
	statusAura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	statusAura.pivot_offset = _layout["artPivot"]
	statusAura.scale = _layout["auraScale"]
	statusAura.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# 光环材质 .
	auraMaterial = ShaderMaterial.new()
	auraMaterial.shader = STATUS_AURA_SHADER
	auraMaterial.set_shader_parameter("aura_scale", AURA_SCALE)
	statusAura.material = auraMaterial
	statusAura.visible = false
	add_child(statusAura)
	add_child(outline)
	add_child(sprite)
	# 名字标签 .
	nameLabel = Label.new()
	nameLabel.position = _layout["namePos"]
	nameLabel.size = _layout["nameSize"]
	nameLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameLabel.add_theme_font_size_override("font_size", 15)
	nameLabel.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.95))
	nameLabel.add_theme_constant_override("outline_size", 5)
	nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(nameLabel)
	# 血条底 .
	hpBack = Panel.new()
	hpBack.position = _layout["hpBackPos"]
	hpBack.size = _layout["hpBackSize"]
	hpBack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 血条底样式 .
	var _hpStyle := StyleBoxFlat.new()
	_hpStyle.bg_color = Color(0.03, 0.04, 0.05, 0.8)
	_hpStyle.border_color = Color(0, 0, 0, 0.85)
	_hpStyle.set_border_width_all(1)
	_hpStyle.set_corner_radius_all(3)
	hpBack.add_theme_stylebox_override("panel", _hpStyle)
	add_child(hpBack)
	# 血条填充 .
	hpFill = ColorRect.new()
	hpFill.position = _layout["hpFillPos"]
	hpFill.size = _layout["hpFillSize"]
	hpFill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hpBack.add_child(hpFill)
	UpdateFrom(unit)


# 取战斗立绘, 优先专用图 .
func LoadBattleTexture(unit: Dictionary) -> Texture2D:
	# 单位配置的立绘路径 .
	var _spritePath := str(unit.get("sprite", ""))
	# 立绘文件名去掉扩展名 .
	var _base := _spritePath.get_file().get_basename()
	if not _base.is_empty():
		# 优先找战斗专用立绘 .
		var _tokenTexture := Kernel.Assets.LoadTexture("art/units/battle/%s.webp" % _base)
		if _tokenTexture != null:
			return _tokenTexture
	return Kernel.Assets.LoadTexture(_spritePath)


# 按单位数据刷新外观 .
func UpdateFrom(unit: Dictionary) -> void:
	if unit.is_empty():
		return
	band.color = Color("6f9fd8") if Side == "blue" else Color("c86a5c")
	nameLabel.text = str(unit.get("name", ""))
	# 名字本身按阵营上色（蓝方淡蓝 / 红方淡红），Boss 只加金色描边做标识，不改阵营色。
	var _sideNameColor := Color("9fc3ee") if Side == "blue" else Color("ef9c8e")
	# 是否 Boss, 金色描边标识 .
	var _isBoss := bool(unit.get("isBoss", false))
	nameLabel.add_theme_color_override("font_color", _sideNameColor)
	nameLabel.add_theme_color_override("font_outline_color",
		Color("e8c77a") if _isBoss else Color(0.02, 0.02, 0.03, 0.95))
	# 取立绘贴图 .
	var _texture := LoadBattleTexture(unit)
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(unit.get("icon", "skull-mask")))
	sprite.texture = _texture
	# 朝向决定是否水平翻转 .
	sprite.flip_h = int(unit.get("facing", 1)) > 0
	outline.texture = _texture
	outline.flip_h = sprite.flip_h
	statusAura.texture = _texture
	statusAura.flip_h = sprite.flip_h
	ApplyStatusVisuals(unit)
	# 当前血量比例 .
	var _ratio := BATTLE_VIEW_LOGIC.HpRatio(unit)
	hpFill.size = BATTLE_VIEW_LOGIC.HpFillSize(barWidth, _ratio)
	hpFill.color = Color("6cc38d") if Side == "blue" else Color("d86a5c")
	if _ratio <= 0.0:
		SetDead()


# 设置描边模式: 空无, gold 当前, white 悬停, red 目标 .
func SetOutlineMode(mode: String) -> void:
	if outline == null:
		return
	OutlineMode = mode
	outline.visible = not mode.is_empty() and not dead
	if mode.is_empty():
		return
	# 描边材质 .
	var _material := outline.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("line_color", BATTLE_VIEW_LOGIC.OutlineColor(mode))


# 死亡淡出并从棋盘移除 .
func SetDead() -> void:
	if dead:
		return
	dead = true
	OutlineMode = ""
	if outline != null:
		outline.visible = false
	if statusAura != null:
		statusAura.visible = false
	# 血条立刻清空 .
	hpFill.size = Vector2(0, 6)
	# 淡出补间 .
	var _tween := create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.25)
	_tween.tween_callback(queue_free)


# 受击闪白 .
func PlayHit() -> void:
	# 闪白补间 .
	var _tween := create_tween()
	_tween.tween_property(self, "modulate", Color(1.6, 1.2, 0.9, 1.0), 0.06)
	_tween.tween_property(self, "modulate", Color(1, 1, 1, 0.22 if dead else 1.0), 0.18)


# 突进动画 .
func PlayLunge(direction: Vector2) -> void:
	# 突进前的位置 .
	var _origin := position
	# 突进补间 .
	var _tween := create_tween()
	_tween.tween_property(self, "position", _origin + direction * 14.0, 0.08)
	_tween.tween_property(self, "position", _origin, 0.12)


# 底色层互斥, 动效层叠加 .
func ApplyStatusVisuals(unit: Dictionary) -> void:
	if bodyMaterial == null or statusAura == null:
		return
	# 单位当前状态表 .
	var _statuses: Dictionary = unit.get("statuses", {})
	# 收集各状态的视觉描述 .
	var _entries: Array = []
	# 逐个状态查定义 .
	for _rawId in _statuses.keys():
		# 状态定义 .
		var _def := StatusDef(str(_rawId))
		if _def.is_empty():
			continue
		_entries.append({
			"visualBody": str(_def.get("visualBody", "")),
			"visualTint": str(_def.get("visualTint", "")),
			"visualFx": _def.get("visualFx", []),
			"seq": int((_statuses[_rawId] as Dictionary).get("seq", 0)),
		})
	# 汇总底色与动效掩码 .
	var _visuals := BATTLE_VIEW_LOGIC.ResolveStatusVisuals(_entries, BODY_MODES, FX_BITS)
	# 身体底色档位 .
	var _bodyMode := int(_visuals["bodyMode"])
	# 动效位掩码 .
	var _fxMask := int(_visuals["fxMask"])
	bodyMaterial.set_shader_parameter("body_mode", _bodyMode)
	bodyMaterial.set_shader_parameter("tint", _visuals["bodyTint"])
	bodyMaterial.set_shader_parameter("strength", 1.0 if _bodyMode != 0 else 0.0)
	bodyMaterial.set_shader_parameter("fx_mask", _fxMask & BODY_FX_MASK)
	bodyMaterial.set_shader_parameter("phase", StatusPhase())
	auraMaterial.set_shader_parameter("fx_mask", _fxMask & AURA_FX_MASK)
	auraMaterial.set_shader_parameter("phase", StatusPhase())
	statusAura.visible = not dead and (_fxMask & AURA_FX_MASK) != 0


# 本棋子的动画相位 .
func StatusPhase() -> float:
	return BATTLE_VIEW_LOGIC.StatusPhase(Uid)


# 取状态定义, 首次读表缓存 .
func StatusDef(statusId: String) -> Dictionary:
	if statusDefs.is_empty():
		# 数据管理器 .
		var _data = DataMgr.Instance
		if _data == null:
			return {}
		# 逐行建状态索引 .
		for _row in _data.Table("statuses"):
			# 状态表的一行 .
			var _def: Dictionary = _row
			# 优先用 tag 做键 .
			var _key := str(_def.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_def.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = str(_def.get("id", ""))
			statusDefs[_key] = _def
	return statusDefs.get(statusId, {}) as Dictionary
