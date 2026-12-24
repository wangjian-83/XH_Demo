class_name TerrainReliefStyle
extends RefCounted
## 高地与崖壁视觉样式配置（支持生态预设切换、参数微调与纯字典序列化）。

const DEFAULT_WALL_TEXTURE := "res://Modules/TerrainRelief/textures/cliff_wall.png"

## 样式名（便于存档与调试显示）。
var id := "moss_stone"
## 中文显示名。
var display_name := "青苔凿石"
## 单层高度（世界像素）。
var rise := 102.0
## 崖壁向崖脚外张的 3D 岩坡幅度（格）。
var wall_batter := 0.38
## 崖脚自然过渡带高度（像素）。
var skirt_px := 28.0
## 崖脚接地阴影强度。
var skirt_strength := 0.58
## 有机轮廓自然扭曲幅度（标量场单位）。
var organic_warp := 0.42
## 标量场平滑次数（2 次即可消除所有网格直角与斜边锯齿）。
var organic_blur_passes := 2
## 正面波浪悬挑草沿跨度（像素）。
var organic_lip_px := 40.0
## 背面手绘轮廓边跨度（像素）。
var organic_back_px := 10.0
## 崖壁贴图路径（默认使用手绘凿石青苔立面贴图）。
var wall_texture_path := DEFAULT_WALL_TEXTURE
## 崖壁整体色调调制（用于同一套贴图快速适配不同生态群系）。
var wall_tint := Color(1.0, 1.0, 1.0, 1.0)
## 崖沿墨线颜色。
var ink_color := Color(0.055, 0.043, 0.028, 1.0)


## 内置生态预设列表（任意随机地图/群系直接按名取用）。
static func preset_names() -> PackedStringArray:
	return PackedStringArray(["moss_stone", "canyon_ochre", "highland_jade", "volcanic_basalt"])


## 按预设名构造一套样式配置。
static func preset(preset_id: String) -> TerrainReliefStyle:
	var s := TerrainReliefStyle.new()
	match preset_id:
		"canyon_ochre":
			s.id = "canyon_ochre"
			s.display_name = "黄土丹崖"
			s.rise = 108.0
			s.wall_batter = 0.44
			s.organic_warp = 0.46
			s.organic_lip_px = 34.0
			s.wall_tint = Color(1.08, 0.91, 0.74, 1.0)
			s.ink_color = Color(0.08, 0.048, 0.026, 1.0)
		"highland_jade":
			s.id = "highland_jade"
			s.display_name = "苍翠青岩"
			s.rise = 96.0
			s.wall_batter = 0.36
			s.organic_warp = 0.40
			s.organic_lip_px = 42.0
			s.wall_tint = Color(0.84, 0.96, 0.94, 1.0)
			s.ink_color = Color(0.04, 0.06, 0.05, 1.0)
		"volcanic_basalt":
			s.id = "volcanic_basalt"
			s.display_name = "玄墨断岩"
			s.rise = 114.0
			s.wall_batter = 0.30
			s.organic_warp = 0.48
			s.organic_lip_px = 30.0
			s.wall_tint = Color(0.66, 0.64, 0.66, 1.0)
			s.ink_color = Color(0.03, 0.025, 0.025, 1.0)
		_:
			s.id = "moss_stone"
			s.display_name = "青苔凿石"
	return s


func duplicate_style() -> TerrainReliefStyle:
	return from_dict(to_dict())


## 在当前生态预设基础上施加连续随机微调，使每次随机生成的崖高/坡度/扭曲/石色都有自然差异而不失整体画风。
func apply_random_variation(rng: RandomNumberGenerator, amount := 0.35) -> void:
	var k := clampf(amount, 0.0, 1.0)
	if k <= 0.001:
		return
	rise = clampf(rise * rng.randf_range(1.0 - 0.12 * k, 1.0 + 0.14 * k), 84.0, 128.0)
	wall_batter = clampf(wall_batter + rng.randf_range(-0.08 * k, 0.10 * k), 0.24, 0.54)
	organic_warp = clampf(organic_warp + rng.randf_range(-0.09 * k, 0.11 * k), 0.26, 0.58)
	organic_lip_px = clampf(organic_lip_px + rng.randf_range(-6.0 * k, 6.0 * k), 26.0, 48.0)
	var dr := rng.randf_range(-0.10 * k, 0.10 * k)
	var dg := rng.randf_range(-0.08 * k, 0.08 * k)
	var db := rng.randf_range(-0.10 * k, 0.10 * k)
	wall_tint = Color(
		clampf(wall_tint.r + dr, 0.52, 1.18),
		clampf(wall_tint.g + dg, 0.52, 1.14),
		clampf(wall_tint.b + db, 0.52, 1.14),
		1.0
	)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"rise": rise,
		"wall_batter": wall_batter,
		"skirt_px": skirt_px,
		"skirt_strength": skirt_strength,
		"organic_warp": organic_warp,
		"organic_blur_passes": organic_blur_passes,
		"organic_lip_px": organic_lip_px,
		"organic_back_px": organic_back_px,
		"wall_texture_path": wall_texture_path,
		"wall_tint": [wall_tint.r, wall_tint.g, wall_tint.b],
		"ink_color": [ink_color.r, ink_color.g, ink_color.b],
	}


static func from_dict(d: Dictionary) -> TerrainReliefStyle:
	var s := preset(String(d.get("id", "moss_stone")))
	if d.has("display_name"):
		s.display_name = String(d.display_name)
	if d.has("rise"):
		s.rise = float(d.rise)
	if d.has("wall_batter"):
		s.wall_batter = float(d.wall_batter)
	if d.has("skirt_px"):
		s.skirt_px = float(d.skirt_px)
	if d.has("skirt_strength"):
		s.skirt_strength = float(d.skirt_strength)
	if d.has("organic_warp"):
		s.organic_warp = float(d.organic_warp)
	if d.has("organic_blur_passes"):
		s.organic_blur_passes = int(d.organic_blur_passes)
	if d.has("organic_lip_px"):
		s.organic_lip_px = float(d.organic_lip_px)
	if d.has("organic_back_px"):
		s.organic_back_px = float(d.organic_back_px)
	if d.has("wall_texture_path"):
		s.wall_texture_path = String(d.wall_texture_path)
	var wt: Variant = d.get("wall_tint")
	if wt is Array and wt.size() >= 3:
		s.wall_tint = Color(float(wt[0]), float(wt[1]), float(wt[2]), 1.0)
	var ic: Variant = d.get("ink_color")
	if ic is Array and ic.size() >= 3:
		s.ink_color = Color(float(ic[0]), float(ic[1]), float(ic[2]), 1.0)
	return s
