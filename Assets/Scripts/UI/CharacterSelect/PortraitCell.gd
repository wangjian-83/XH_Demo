extends Button

# 头像格组件, 按钮本体负责单选与选中高亮, 立绘用圆角 shader 遮罩 .

# 头像表现参数脚本 .
const PORTRAIT_DEFINE := preload("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd")


func _ready() -> void:
	toggled.connect(onSelectionChanged)
	mouse_entered.connect(updateHighlight)
	mouse_exited.connect(updateHighlight)
	updateHighlight()


func onSelectionChanged(_pressed: bool) -> void:
	updateHighlight()


func updateHighlight() -> void:
	var selected := button_pressed
	$SelectionFrame.visible = selected
	$SelectionBadge.visible = selected
	$HoverFrame.visible = not selected and is_hovered() and not disabled


# 按表现参数填立绘与遮罩, 空字典留空占位 .
func Setup(portrait: Dictionary) -> void:
	# 取立绘贴图节点 .
	var _art := $Art as TextureRect
	if portrait.is_empty():
		return
	# 贴立绘贴图 .
	var _texturePath: String = str(portrait.get("tex", ""))
	if not _texturePath.is_empty():
		_art.texture = load(_texturePath)
	# 套立绘偏移量 .
	var _offsets: Vector4 = portrait.get("offsets", Vector4.ZERO)
	_art.offset_left = _offsets.x
	_art.offset_top = _offsets.y
	_art.offset_right = _offsets.z
	_art.offset_bottom = _offsets.w
	# 每格独立一份材质, 避免共享 shader 参数 .
	var _material: ShaderMaterial = (_art.material as ShaderMaterial).duplicate()
	_art.material = _material
	_material.set_shader_parameter("clipRect", portrait.get("clip", Vector4.ZERO))
	_material.set_shader_parameter("radius", float(portrait.get("radius", 0.0)))
	_material.set_shader_parameter("texPx", portrait.get("texPx", Vector2.ONE))
