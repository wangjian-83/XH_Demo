extends Node

## NPC 尺寸对照：主角与世界怪按世界场景实际使用的尺寸并排画出来（脚底对齐）。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/NpcSizePreview.tscn


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bg := ColorRect.new()
	_bg.color = Color(0.22, 0.24, 0.22, 1.0)
	_bg.size = Vector2(1200, 700)
	add_child(_bg)

	var _hero := MakeSprite("art/units/swordsmanMale.webp", Vector2(113.6, 123.2), Vector2(300, 520))
	add_child(_hero)
	var _baize := MakeSprite("art/units/baize.webp", Vector2(184.8, 246.4), Vector2(620, 520))
	add_child(_baize)

	var _label := Label.new()
	_label.position = Vector2(250, 560)
	_label.add_theme_font_size_override("font_size", 22)
	_label.text = "主角 123.2  白泽 246.4（2 倍）"
	add_child(_label)

	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	print("NPCPREVIEW_SAVE ", _image.save_png("res://tests/npcSizeCompare.png"))
	get_tree().quit(0)


func MakeSprite(path: String, box: Vector2, feetCenter: Vector2) -> TextureRect:
	var _sprite := TextureRect.new()
	_sprite.texture = Kernel.Assets.LoadTexture(path)
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.size = box
	_sprite.position = feetCenter - Vector2(box.x * 0.5, box.y)
	return _sprite
