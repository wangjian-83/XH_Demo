extends Control

## 碎石分区过渡探针：整屏铺满砖石路，用 STONE_SEED 指定区域种子，检查两种石料尺寸的过渡带。
## 运行：STONE_SEED=4.1 Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/StoneBlendProbe.tscn

const SHADER := preload("res://Assets/Resources/Shaders/IsoGround.gdshader")
const TEXTURES := {
	"texGrassPlain": "res://Assets/Resources/Texture/tiles/grassPlain.webp",
	"texGrassTufts": "res://Assets/Resources/Texture/tiles/grassTufts.webp",
	"texGrassFlowers": "res://Assets/Resources/Texture/tiles/grassFlowers.webp",
	"texDirt": "res://Assets/Resources/Texture/world/terrain/dirt.webp",
	"texForest": "res://Assets/Resources/Texture/world/terrain/forest.webp",
	"texRock": "res://Assets/Resources/Texture/world/terrain/rock.webp",
	"texWater": "res://Assets/Resources/Texture/world/terrain/water.webp",
	"texPathDirt": "res://Assets/Resources/Texture/world/terrain/dirtPath.webp",
	"texPathCobble": "res://Assets/Resources/Texture/world/terrain/cobble.webp",
}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _rect := ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _material := ShaderMaterial.new()
	_material.shader = SHADER
	var _image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for _y in range(64):
		for _x in range(64):
			_image.set_pixel(_x, _y, Color(6.0 / 255.0, 0.0, 0.0, 1.0))
	_material.set_shader_parameter("typeMap", ImageTexture.create_from_image(_image))
	_material.set_shader_parameter("map_size", Vector2(64, 64))
	_material.set_shader_parameter("rectSize", Vector2(1280, 720))
	_material.set_shader_parameter("origin_offset", Vector2.ZERO)
	_material.set_shader_parameter("halfW", 44.0)
	_material.set_shader_parameter("halfH", 22.0)
	for _key in TEXTURES.keys():
		_material.set_shader_parameter(str(_key), load(str(TEXTURES[_key])))
	var _forced := OS.get_environment("STONE_SEED")
	_material.set_shader_parameter("regionSeed", 4.1 if _forced.is_empty() else float(_forced))
	_rect.material = _material
	add_child(_rect)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var _shot := get_viewport().get_texture().get_image()
	var _result := _shot.save_png("res://tests/stoneBlend.png")
	print("STONE_BLEND_SAVE ", _result)
	get_tree().quit(0 if _result == OK else 1)
