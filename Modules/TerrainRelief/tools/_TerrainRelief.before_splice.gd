extends Node2D
## 地形起伏模块：在大地图上做出 台地 / 悬崖 / 石阶 / 山坡。
##
## 整个模块都在 Modules/TerrainRelief/ 里，不依赖项目其它脚本，删掉这个文件夹即可清理干净。
##
## 快速上手:
##     var relief := preload("res://Modules/TerrainRelief/TerrainRelief.gd").new()
##     objects_layer.add_child(relief)              # 和物件同一个坐标系，节点位置保持 (0, 0)
##     relief.setup(Vector2i(map_w, map_h))         # 格子尺寸默认就是大地图的 176 x 88
##     relief.bind_ground(ground_material)          # 可选：台顶沿用大地图地面的观感
##     relief.set_level(Vector2i(10, 8), 2)         # 抬到第 2 层（每层 88 像素）
##     relief.make_ramp(Vector2i(11, 8), relief.RAMP_LOW_X, true)   # 石阶；最后一个参数 false 是山坡
##     relief.rebuild()
##
## 数据模型:
##   · 每格一个整数层级 level（0 = 原地面，每层高 rise = 88 像素）。
##   · 每格可带一个坡道码 ramp：0 = 平的；1..4 表示低边在哪一侧（跨一格正好升降一层）；
##     再按位或 RAMP_STAIR (8) 就是石阶，否则是山坡。
##         RAMP_LOW_X  = 1  低边在 +x（向 -x 方向爬升）      RAMP_HIGH_X = 2  高边在 +x
##         RAMP_LOW_Y  = 3  低边在 +y（向 -y 方向爬升）      RAMP_HIGH_Y = 4  高边在 +y
##   · 坡道格的高侧邻格必须是 level 层的平地，低侧邻格必须是 level - 1 层的平地，
##     make_ramp() 会检查；之后改了邻格，set_level() 会自动把不再成立的坡道修平。
##
## 渲染:
##   层级数据变成 台顶 + 朝镜头的两个崖壁面 + 崖脚投影，按“远近”切成若干排序条带，
##   每个条带一个 MeshInstance2D，条带节点的 y 就是它的排序键（和物件用同一把尺子：脚底 y）。
##   让条带和物件按 y 一起排序，崖壁就能正确挡住后面的树、台面上的东西也能盖在崖壁上。
##
##   接法一（项目大地图现在的做法）: 物件层按脚底 y 排序后发 z_index，
##       把 relief.band_nodes() 也当作排序项（y 取节点的 position.y）即可。
##   接法二（Godot 自带 Y 排序）: 把本节点放进一个 y_sort_enabled 的物件层，
##       物件节点的 y 用 relief.sort_y() 来定。
##
## 坐标:
##   连续格坐标 p = (fx, fy)：整数是格心，±0.5 是格边，和 WorldLogic.CellCenter 同一套。
##   surface_pos(p) = 该点地表的屏幕位置；sort_y(p) = 站在该点的物件该用的排序 y。

signal rebuilt

const SHADER: Shader = preload("res://Modules/TerrainRelief/TerrainRelief.gdshader")
const WALL_TEXTURE_PATH := "res://Modules/TerrainRelief/textures/cliff_wall.png"

const RAMP_NONE := 0
const RAMP_LOW_X := 1
const RAMP_HIGH_X := 2
const RAMP_LOW_Y := 3
const RAMP_HIGH_Y := 4
const RAMP_STAIR := 8

# 顶点色不用来上色，只用 0 / 1 两个值告诉着色器这是哪种面（见 TerrainRelief.gdshader 开头）：
#   r = 1 崖壁 / 崖脚投影带（r = 0 是台顶）；g = 1 表示 +y 面（否则是 +x 面）
const COL_TOP := Color(0.0, 0.0, 0.0, 1.0)
const COL_WALL_X := Color(1.0, 0.0, 0.0, 1.0)
const COL_WALL_Y := Color(1.0, 1.0, 0.0, 1.0)

# 与 IsoGround.gdshader 同名的地方参数，bind_ground() 时整批拷贝过来。
const GROUND_PARAMS: PackedStringArray = [
	"type_map", "map_size",
	"tex_grass_plain", "tex_grass_tufts", "tex_grass_flowers",
	"tex_dirt", "tex_forest", "tex_rock", "tex_water",
	"tex_path_dirt", "tex_path_cobble", "tex_ruin", "tex_lava",
	"tex_cells", "blend_radius", "warp_amount", "brightness", "region_seed",
]

# 坡道码 -> 高边在哪一侧
const HIGH_SIDE: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
# 坡道码 -> 反方向的坡道码
const OPPOSITE: Array[int] = [0, 2, 1, 4, 3]

## 一格的屏幕尺寸（大地图是 176 x 88）
var tile := Vector2(176.0, 88.0)
## 每升一层抬高的像素
var rise := 88.0
## 崖脚投影带的高度（像素）
var skirt_px := 16.0
## 崖壁贴图；留空则自动加载 textures/cliff_wall.png
var wall_texture: Texture2D

var map_size := Vector2i.ZERO
var relief_material: ShaderMaterial

var half_w := 88.0
var half_h := 44.0
var origin := Vector2.ZERO

# 每格一个整数：低 8 位是层级，高 8 位是坡道码（这样转成字节流就是着色器要的贴图格式）
var _cells := PackedInt32Array()
var _bands_root: Node2D
var _data_tex: ImageTexture
var _dirty := false


# 归集到同一个排序条带的顶点
class _Bucket:
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()


func _ready() -> void:
	_ensure_resources()
	if _dirty:
		rebuild()


# ---------------------------------------------------------------------------
# 初始化
# ---------------------------------------------------------------------------
## 按地图尺寸分配数据。tile / rise 用默认值就是大地图的规格。
func setup(size: Vector2i, tile_size := Vector2(176.0, 88.0), level_rise := 88.0) -> void:
	map_size = Vector2i(maxi(size.x, 0), maxi(size.y, 0))
	tile = tile_size
	half_w = tile.x * 0.5
	half_h = tile.y * 0.5
	rise = level_rise
	origin = Vector2(map_size.y * half_w, half_h)
	_cells.resize(map_size.x * map_size.y)
	_cells.fill(0)
	_ensure_resources()
	_apply_uniforms()
	rebuild()


## 让台顶沿用大地图地面的观感：把地面材质（IsoGround）的参数拷到本模块的材质上。
func bind_ground(ground_material: ShaderMaterial) -> void:
	_ensure_resources()
	if ground_material == null:
		return
	for name in GROUND_PARAMS:
		var value: Variant = ground_material.get_shader_parameter(name)
		if value != null:
			relief_material.set_shader_parameter(name, value)


## 直接给一张地表类型图（R 通道 = 地形 id / 255，和 IsoGround 的 type_map 一样）。
func set_type_map(tex: Texture2D, size: Vector2i) -> void:
	_ensure_resources()
	relief_material.set_shader_parameter("type_map", tex)
	relief_material.set_shader_parameter("map_size", Vector2(size))


func set_wall_texture(tex: Texture2D) -> void:
	wall_texture = tex
	_ensure_resources()
	relief_material.set_shader_parameter("wall_tex", tex)
	if tex != null:
		relief_material.set_shader_parameter("wall_tex_size", Vector2(tex.get_width(), tex.get_height()))


## 项目里导入过的资源直接 load；没导入过（比如命令行直接跑）、或者导入时没带 mipmap，
## 就读文件自己建贴图（崖壁贴图缩小时要靠 mipmap 才不发闪）。
static func load_texture(path: String) -> Texture2D:
	if FileAccess.file_exists(path + ".import"):
		var tex: Variant = ResourceLoader.load(path, "Texture2D")
		if tex is Texture2D and (not tex.has_method("has_mipmaps") or tex.call("has_mipmaps")):
			return tex
	var abs_path := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		push_warning("TerrainRelief: 找不到贴图 " + path)
		return null
	var img := Image.load_from_file(abs_path)
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ensure_resources() -> void:
	if relief_material != null:
		return
	relief_material = ShaderMaterial.new()
	relief_material.shader = SHADER
	if wall_texture == null:
		wall_texture = load_texture(WALL_TEXTURE_PATH)
	if wall_texture != null:
		relief_material.set_shader_parameter("wall_tex", wall_texture)
		relief_material.set_shader_parameter("wall_tex_size", Vector2(wall_texture.get_width(), wall_texture.get_height()))
	_bands_root = Node2D.new()
	_bands_root.name = "Bands"
	_bands_root.y_sort_enabled = true
	add_child(_bands_root)
	y_sort_enabled = true


func _apply_uniforms() -> void:
	relief_material.set_shader_parameter("half_w", half_w)
	relief_material.set_shader_parameter("half_h", half_h)
	relief_material.set_shader_parameter("rise", rise)
	relief_material.set_shader_parameter("origin_offset", origin)
	relief_material.set_shader_parameter("skirt_px", skirt_px)


# ---------------------------------------------------------------------------
# 数据读写
# ---------------------------------------------------------------------------
func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_size.x and cell.y < map_size.y


func get_level(cell: Vector2i) -> int:
	if not in_bounds(cell):
		return 0
	return _cells[cell.y * map_size.x + cell.x] & 255


## 0 = 平地；否则是 1..4，可能带 RAMP_STAIR 位。
func get_ramp(cell: Vector2i) -> int:
	if not in_bounds(cell):
		return 0
	return (_cells[cell.y * map_size.x + cell.x] >> 8) & 255


func is_ramp(cell: Vector2i) -> bool:
	return get_ramp(cell) & 7 != 0


func is_stair(cell: Vector2i) -> bool:
	return get_ramp(cell) & RAMP_STAIR != 0


## 这一格地表最低处的层级（坡道比 level 低一层）。
func low_level(cell: Vector2i) -> int:
	return get_level(cell) - 1 if is_ramp(cell) else get_level(cell)


## 设置层级（小于 0 按 0 算）。降到 0 或没要求保留时坡道会被清掉，
## 周围因此不再成立的坡道会被自动修正。改完要调 rebuild()。
func set_level(cell: Vector2i, level: int, keep_ramp := false) -> void:
	if not in_bounds(cell):
		return
	var lv := clampi(level, 0, 255)
	var rp := get_ramp(cell) if keep_ramp and lv > 0 else 0
	_cells[cell.y * map_size.x + cell.x] = lv | (rp << 8)
	_repair_around(cell)


## 抬升 / 降低若干层（负数是降低）。
func raise_cell(cell: Vector2i, delta: int) -> void:
	set_level(cell, get_level(cell) + delta)


## 把一格变成坡道。要求高边那侧的邻格是 level 层平地、低边那侧是 level - 1 层平地。
func make_ramp(cell: Vector2i, dir: int, stair: bool) -> bool:
	if not in_bounds(cell) or dir < RAMP_LOW_X or dir > RAMP_HIGH_Y:
		return false
	var hi := cell + HIGH_SIDE[dir]
	var lo := cell - HIGH_SIDE[dir]
	if not in_bounds(hi) or not in_bounds(lo):
		return false
	if is_ramp(hi) or is_ramp(lo):
		return false
	var lv := get_level(hi)
	if get_level(lo) != lv - 1:
		return false
	_cells[cell.y * map_size.x + cell.x] = lv | ((dir | (RAMP_STAIR if stair else 0)) << 8)
	return true


## 自动找方向做坡道：这一格两侧相对的邻格正好差一层就行（先试 x 方向再试 y 方向）。
## 返回用掉的方向，0 表示做不了。
func auto_ramp(cell: Vector2i, stair: bool) -> int:
	for dir in range(RAMP_LOW_X, RAMP_HIGH_Y + 1):
		if make_ramp(cell, dir, stair):
			return dir
	return 0


func clear_ramp(cell: Vector2i) -> void:
	set_level(cell, low_level(cell))


func clear() -> void:
	_cells.fill(0)
	rebuild()


## 全图最高层数（0 = 整张图都是平地）。
func max_level() -> int:
	var top := 0
	for value in _cells:
		top = maxi(top, value & 255)
	return top


func to_dict() -> Dictionary:
	return {
		"size": [map_size.x, map_size.y],
		"tile": [tile.x, tile.y],
		"rise": rise,
		"cells": Marshalls.raw_to_base64(_cells.to_byte_array()),
	}


func from_dict(data: Dictionary) -> void:
	var size: Array = data.get("size", [0, 0])
	var tile_v: Array = data.get("tile", [176.0, 88.0])
	setup(Vector2i(int(size[0]), int(size[1])), Vector2(float(tile_v[0]), float(tile_v[1])), float(data.get("rise", 88.0)))
	var raw: PackedByteArray = Marshalls.base64_to_raw(String(data.get("cells", "")))
	if not raw.is_empty():
		_cells = PackedInt32Array(raw)
	_cells.resize(map_size.x * map_size.y)
	rebuild()


# 坡道是否仍然成立：两侧邻格都是平地，且高侧 = level、低侧 = level - 1。
func _ramp_ok(cell: Vector2i) -> bool:
	var rp := get_ramp(cell) & 7
	if rp == 0:
		return true
	var side := HIGH_SIDE[rp]
	var hi := cell + side
	var lo := cell - side
	if not in_bounds(hi) or not in_bounds(lo):
		return false
	if is_ramp(hi) or is_ramp(lo):
		return false
	return get_level(hi) == get_level(cell) and get_level(lo) == get_level(cell) - 1


# 把一格坡道改成和两侧邻格相符的样子；实在对不上就压平。
func _refit_ramp(cell: Vector2i) -> bool:
	var rp := get_ramp(cell) & 7
	if rp == 0 or _ramp_ok(cell):
		return false
	var stair := is_stair(cell)
	var side := HIGH_SIDE[rp]
	var hi := cell + side
	var lo := cell - side
	var lv_hi := get_level(hi) if in_bounds(hi) and not is_ramp(hi) else -1
	var lv_lo := get_level(lo) if in_bounds(lo) and not is_ramp(lo) else -1
	var i := cell.y * map_size.x + cell.x
	if lv_hi >= 0 and lv_lo >= 0:
		if lv_hi == lv_lo + 1:
			_cells[i] = lv_hi | ((rp | (RAMP_STAIR if stair else 0)) << 8)
			return true
		if lv_lo == lv_hi + 1:
			_cells[i] = lv_lo | ((OPPOSITE[rp] | (RAMP_STAIR if stair else 0)) << 8)
			return true
		if lv_hi == lv_lo:
			_cells[i] = lv_hi
			return true
	_cells[i] = clampi(get_level(cell) - 1, 0, 255)
	return true


# 某格层级变了之后，把它自己和周围一圈坡道修到成立为止。
func _repair_around(cell: Vector2i) -> void:
	var ring: Array[Vector2i] = [
		cell, cell + Vector2i(1, 0), cell + Vector2i(-1, 0), cell + Vector2i(0, 1), cell + Vector2i(0, -1),
	]
	for _pass in range(8):
		var changed := false
		for c in ring:
			if _refit_ramp(c):
				changed = true
		if not changed:
			break


# ---------------------------------------------------------------------------
# 高度与行走
# ---------------------------------------------------------------------------
## 格子 cell 的表面在点 p 处的高度（世界像素）。p 可以落在 cell 的边上。
func surface_height(cell: Vector2i, p: Vector2) -> float:
	var rp := get_ramp(cell) & 7
	var lv := get_level(cell)
	if rp == 0:
		return lv * rise
	var mid := (lv - 0.5) * rise
	var d := p - Vector2(cell)
	match rp:
		RAMP_LOW_X:
			return mid - rise * d.x
		RAMP_HIGH_X:
			return mid + rise * d.x
		RAMP_LOW_Y:
			return mid - rise * d.y
		_:
			return mid + rise * d.y


## 连续格坐标 p 处的地表高度（世界像素）。地图之外是 0。
func height_at(p: Vector2) -> float:
	var cell := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	if not in_bounds(cell):
		return 0.0
	return surface_height(cell, p)


## 点 p（连续格坐标）处地表的屏幕位置。z = 0 时与 WorldLogic.CellCenter 的整数格结果一致。
func surface_pos(p: Vector2) -> Vector2:
	return Vector2(
		(p.x - p.y) * half_w + origin.x,
		(p.x + p.y) * half_h + half_h - height_at(p)
	)


## 不计高度时点 p 的屏幕位置（原来的地面位置）。
func natural_pos(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * half_w + origin.x, (p.x + p.y) * half_h + half_h)


## 站在点 p 上的物件该用的排序 y。平地上的结果和“脚底 y”只差 0.25 像素，
## 所以原来按脚底 y 排序的平地物件不用改。
func sort_y(p: Vector2) -> float:
	return (p.x + p.y) * half_h + height_at(p) * 0.5 + half_h - 0.25


## 排序节点的位置：x 是地表屏幕 x，y 是排序键（立绘作为它的子节点，往下挪到地表）。
func anchor_pos(p: Vector2) -> Vector2:
	var sp := surface_pos(p)
	return Vector2(sp.x, sort_y(p))


## 立绘挂在排序节点下时要往下挪的量（地表屏幕 y - 排序键）。
func anchor_offset(p: Vector2) -> float:
	return surface_pos(p).y - sort_y(p)


## 能不能从 from 走到 to（四向或斜向）。接不上的高差就是崖壁，走不过去。
func can_step(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not in_bounds(to_cell):
		return false
	var d := to_cell - from_cell
	if d == Vector2i.ZERO:
		return true
	if absi(d.x) + absi(d.y) == 1:
		return in_bounds(from_cell) and _edge_continuous(from_cell, to_cell)
	if absi(d.x) == 1 and absi(d.y) == 1:
		# 斜穿：和项目一样，只要有一侧的直角路径连得上就算能走
		var m1 := Vector2i(from_cell.x + d.x, from_cell.y)
		var m2 := Vector2i(from_cell.x, from_cell.y + d.y)
		var ok1: bool = in_bounds(from_cell) and in_bounds(m1) \
			and _edge_continuous(from_cell, m1) and _edge_continuous(m1, to_cell)
		var ok2: bool = in_bounds(from_cell) and in_bounds(m2) \
			and _edge_continuous(from_cell, m2) and _edge_continuous(m2, to_cell)
		return ok1 or ok2
	return false


# 两个相邻格共享边两端的表面高度都相等（容差半像素），才算连在一起。
func _edge_continuous(a: Vector2i, b: Vector2i) -> bool:
	var d := b - a
	var c1: Vector2
	var c2: Vector2
	if d.x != 0:
		c1 = Vector2(a.x + d.x * 0.5, a.y - 0.5)
		c2 = Vector2(a.x + d.x * 0.5, a.y + 0.5)
	else:
		c1 = Vector2(a.x - 0.5, a.y + d.y * 0.5)
		c2 = Vector2(a.x + 0.5, a.y + d.y * 0.5)
	return absf(surface_height(a, c1) - surface_height(b, c1)) < 0.5 \
		and absf(surface_height(a, c2) - surface_height(b, c2)) < 0.5


# ---------------------------------------------------------------------------
# 网格构建
# ---------------------------------------------------------------------------
## 所有排序条带节点，按排序键从小到大。每个节点的 position.y 就是它的排序键。
func band_nodes() -> Array[Node2D]:
	var out: Array[Node2D] = []
	if _bands_root == null:
		return out
	for child in _bands_root.get_children():
		if child is Node2D:
			out.append(child)
	out.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.position.y < b.position.y)
	return out


## 把层级数据重新生成网格。数据改了之后调用。
func rebuild() -> void:
	if map_size.x <= 0 or map_size.y <= 0:
		return
	if not is_inside_tree():
		_dirty = true
		if relief_material == null:
			_ensure_resources()
		return
	_dirty = false
	_ensure_resources()
	_upload_data()
	for child in _bands_root.get_children():
		_bands_root.remove_child(child)
		child.queue_free()
	var buckets: Dictionary = {}
	for cy in range(map_size.y):
		for cx in range(map_size.x):
			_emit_cell(Vector2i(cx, cy), buckets)
	for key in buckets:
		var bucket: _Bucket = buckets[key]
		if bucket.idx.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bucket.verts
		arrays[Mesh.ARRAY_TEX_UV] = bucket.uvs
		arrays[Mesh.ARRAY_COLOR] = bucket.cols
		arrays[Mesh.ARRAY_INDEX] = bucket.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance2D.new()
		node.name = "Band_%d" % key
		node.mesh = mesh
		node.material = relief_material
		node.position = Vector2(0.0, float(key) * 0.25)
		_bands_root.add_child(node)
	rebuilt.emit()


func _upload_data() -> void:
	var w := maxi(map_size.x, 1)
	var h := maxi(map_size.y, 1)
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, _cells.to_byte_array())
	if _data_tex == null or _data_tex.get_width() != w or _data_tex.get_height() != h:
		_data_tex = ImageTexture.create_from_image(img)
		relief_material.set_shader_parameter("relief_map", _data_tex)
	else:
		_data_tex.update(img)
	relief_material.set_shader_parameter("relief_size", Vector2(map_size))


# 屏幕位置：世界 x 的原点在地图左边缘（origin.x），y 的原点与 CellCenter 一致。
func _screen(fx: float, fy: float, z: float) -> Vector2:
	return Vector2((fx - fy) * half_w + origin.x, (fx + fy) * half_h + half_h - z)


func _neighbor_z(cell: Vector2i, p: Vector2) -> float:
	return surface_height(cell, p) if in_bounds(cell) else 0.0


func _key(y: float) -> int:
	return roundi(y * 4.0)


func _bucket(buckets: Dictionary, key: int) -> _Bucket:
	var bucket: _Bucket = buckets.get(key)
	if bucket == null:
		bucket = _Bucket.new()
		buckets[key] = bucket
	return bucket


# 往条带里加一个凸多边形（顶点按顺序绕一圈），从 0 号顶点扇形三角化。
func _poly(bucket: _Bucket, col: Color, band_y: float, pts: PackedVector2Array, uvs: PackedVector2Array) -> void:
	var base := bucket.verts.size()
	for k in pts.size():
		bucket.verts.append(pts[k] - Vector2(0.0, band_y))
		bucket.uvs.append(uvs[k])
		bucket.cols.append(col)
	for k in range(1, pts.size() - 1):
		bucket.idx.append(base)
		bucket.idx.append(base + k)
		bucket.idx.append(base + k + 1)


# 一格的台顶 + 两个朝镜头的崖壁面 + 崖脚投影。
# 四个角：T 上 (x-,y-)、R 右 (x+,y-)、B 下 (x+,y+)、L 左 (x-,y+)。
func _emit_cell(c: Vector2i, buckets: Dictionary) -> void:
	var lv := get_level(c)
	if lv <= 0:
		return
	var rp := get_ramp(c) & 7
	var x0 := float(c.x) - 0.5
	var x1 := float(c.x) + 0.5
	var y0 := float(c.y) - 0.5
	var y1 := float(c.y) + 0.5
	var sigma := float(c.x + c.y)
	var z_t := surface_height(c, Vector2(x0, y0))
	var z_r := surface_height(c, Vector2(x1, y0))
	var z_b := surface_height(c, Vector2(x1, y1))
	var z_l := surface_height(c, Vector2(x0, y1))

	# 台顶。坡道按低一层归入条带，保证站在坡上的物件排在它前面。
	var level_key := float(lv) if rp == 0 else float(lv - 1)
	var top_y := half_h * sigma + level_key * rise * 0.5 + half_h - 0.5
	_poly(_bucket(buckets, _key(top_y)), COL_TOP, top_y,
		PackedVector2Array([
			_screen(x0, y0, z_t), _screen(x1, y0, z_r), _screen(x1, y1, z_b), _screen(x0, y1, z_l),
		]),
		PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]))

	# +x 面：邻格 (x+1, y)，沿崖方向是 fy，两端是 R 角和 B 角
	var nx := c + Vector2i(1, 0)
	_emit_face(buckets, false, sigma,
		Vector2(y0, z_r), Vector2(y1, z_b),
		_neighbor_z(nx, Vector2(x1, y0)), _neighbor_z(nx, Vector2(x1, y1)),
		Vector2(x1, y0), Vector2(x1, y1))

	# +y 面：邻格 (x, y+1)，沿崖方向是 fx，两端是 L 角和 B 角
	var ny := c + Vector2i(0, 1)
	_emit_face(buckets, true, sigma,
		Vector2(x0, z_l), Vector2(x1, z_b),
		_neighbor_z(ny, Vector2(x0, y1)), _neighbor_z(ny, Vector2(x1, y1)),
		Vector2(x0, y1), Vector2(x1, y1))


# 一个崖壁面：两端各自的（沿崖横向坐标, 顶高）、对应的底高、两端的格坐标。
# 面本身和它的崖脚投影进同一个条带。
func _emit_face(buckets: Dictionary, is_y: bool, sigma: float, s0: Vector2, s1: Vector2,
		zb0: float, zb1: float, p0: Vector2, p1: Vector2) -> void:
	var h0 := s0.y - zb0
	var h1 := s1.y - zb1
	if h0 <= 0.0 and h1 <= 0.0:
		return
	# 条带键：取崖脚最低处的邻格，保证崖脚前面那一格上的物件一定排在本面之后
	var zb_min := minf(zb0 if h0 > 0.0 else s0.y, zb1 if h1 > 0.0 else s1.y)
	var wall_y := half_h * (sigma + 1.0) + zb_min * 0.5 + half_h - 0.75
	var bucket := _bucket(buckets, _key(wall_y))
	var col := COL_WALL_Y if is_y else COL_WALL_X
	var t0 := _screen(p0.x, p0.y, s0.y)
	var t1 := _screen(p1.x, p1.y, s1.y)
	var b0 := _screen(p0.x, p0.y, zb0)
	var b1 := _screen(p1.x, p1.y, zb1)
	_poly(bucket, col, wall_y,
		PackedVector2Array([t0, t1, b1, b0]),
		PackedVector2Array([s0, s1, Vector2(s1.x, zb1), Vector2(s0.x, zb0)]))
	_poly(bucket, col, wall_y,
		PackedVector2Array([b0, b1, b1 + Vector2(0.0, skirt_px), b0 + Vector2(0.0, skirt_px)]),
		PackedVector2Array([
			Vector2(s0.x, zb0), Vector2(s1.x, zb1),
			Vector2(s1.x, zb1 - skirt_px), Vector2(s0.x, zb0 - skirt_px),
		]))
