class_name TerrainReliefData
extends RefCounted
## 高地起伏纯数据与查询层（无 Node2D/场景树依赖，可在后台线程随机生成、序列化存档，也可直接交给 TerrainRelief 渲染）。
## 负责：格层级/坡道存储、大地图局部包围盒亚格标量场加速、连续高度查询、通行判定与语义分区（台顶/缓坡/崖壁禁区/崖脚点缀区）。

const MATH := preload("res://Modules/TerrainRelief/core/ReliefMath.gd")
const STYLE_CLS := preload("res://Modules/TerrainRelief/core/ReliefStyle.gd")

# 坡道位定义（与着色器 reliefMap 编码保持完全一致）。
const RAMP_NONE := 0
const RAMP_LOW_X := 1
const RAMP_HIGH_X := 2
const RAMP_LOW_Y := 3
const RAMP_HIGH_Y := 4
const RAMP_STAIR := 8
const SLOPE_INDEX_MASK := 48
const MAX_SLOPE_STEPS := 4
const SOFT_FLAG := 1 << 16

# 语义分区编码（供大地图随机摆物件、刷怪、铺路时防穿模）。
const ZONE_FLAT_LOW := 0       # 平地空旷区
const ZONE_CLIFF_BLOCKED := 1  # 崖壁与外张岩脚禁摆区
const ZONE_CLIFF_FOOT := 2     # 崖脚外侧安全点缀区（适合摆灌木/石块做自然过渡）
const ZONE_PASS := 3           # 自然缓坡过渡通道（可走、适合铺土路、禁堵物件）
const ZONE_PLATEAU_TOP := 4    # 高地台顶安全平地区（适合摆树/建筑/NPC/怪/宝箱）

# 坡道码 -> 高边方向。
const HIGH_SIDE: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
# 亚格细分倍率（2 表示每格 2x2 亚格）。
const ORGANIC_SUB := 2
# 局部包围盒外扩格数（容纳高斯平滑 + 扭曲 + 缓坡口）。
const REGION_PAD := 3

var map_size := Vector2i.ZERO
var tile := Vector2(176.0, 88.0)
var half_w := 88.0
var half_h := 44.0
var origin := Vector2.ZERO
var style: TerrainReliefStyle = STYLE_CLS.preset("moss_stone")
var organic_contours := true
var seed_value := 0

# 每格一个整数：低 8 位层级，8..15 位坡道码，第 16 位土坡标记。
var cells := PackedInt32Array()
# 自然缓坡过渡口：{low: Vector2, high: Vector2, width: float, taper: float, level: int}。
var passes: Array[Dictionary] = []

# 局部包围盒标量场缓存：lv -> Array[{rect: Rect2i, nx: int, ny: int, values: PackedFloat32Array}]。
var layer_regions: Dictionary = {}
var active_passes: Array[Dictionary] = []
var cached_max_level := 0
var _fields_dirty := true
var _has_slope_cells := false


func setup(size: Vector2i, tile_size := Vector2(176.0, 88.0), level_rise := -1.0) -> void:
	map_size = Vector2i(maxi(size.x, 0), maxi(size.y, 0))
	tile = tile_size
	half_w = tile.x * 0.5
	half_h = tile.y * 0.5
	origin = Vector2(map_size.y * half_w, half_h)
	if level_rise > 0.0:
		style.rise = level_rise
	cells.resize(map_size.x * map_size.y)
	cells.fill(0)
	passes.clear()
	invalidate_fields()


func clear() -> void:
	cells.fill(0)
	passes.clear()
	_has_slope_cells = false
	invalidate_fields()


func invalidate_fields() -> void:
	_fields_dirty = true
	layer_regions.clear()
	active_passes.clear()
	cached_max_level = 0


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < map_size.x and c.y < map_size.y


func get_level(c: Vector2i) -> int:
	if not in_bounds(c):
		return 0
	return cells[c.y * map_size.x + c.x] & 255


func set_level_raw(c: Vector2i, lv: int, keep_ramp := false) -> void:
	if not in_bounds(c):
		return
	var clv := clampi(lv, 0, 255)
	var rp := get_ramp(c) if keep_ramp and clv > 0 else 0
	cells[c.y * map_size.x + c.x] = clv | (rp << 8)
	if (rp & 7) != 0 and (rp & RAMP_STAIR) == 0:
		_has_slope_cells = true
	_fields_dirty = true


func get_ramp(c: Vector2i) -> int:
	if not in_bounds(c):
		return 0
	return (cells[c.y * map_size.x + c.x] >> 8) & 255


func is_ramp(c: Vector2i) -> bool:
	return (get_ramp(c) & 7) != 0


func is_stair(c: Vector2i) -> bool:
	return (get_ramp(c) & RAMP_STAIR) != 0


func is_slope(c: Vector2i) -> bool:
	var code := get_ramp(c)
	return (code & 7) != 0 and (code & RAMP_STAIR) == 0


func slope_index(c: Vector2i) -> int:
	return (get_ramp(c) >> 4) & 3


func slope_steps(c: Vector2i) -> int:
	return ((get_ramp(c) >> 6) & 3) + 1


func max_level() -> int:
	var top := 0
	for v in cells:
		top = maxi(top, v & 255)
	return top


func add_pass(low_pt: Vector2, high_pt: Vector2, width := 2.4, taper := 2.4, level := 1) -> void:
	if low_pt.distance_to(high_pt) < 0.25:
		return
	passes.append({
		"low": low_pt,
		"high": high_pt,
		"width": maxf(width, 0.8),
		"taper": maxf(taper, 0.5),
		"level": maxi(level, 1),
	})
	_fields_dirty = true


func clear_passes() -> void:
	passes.clear()
	_fields_dirty = true


## 合并显式缓坡口与格子山坡，统一参与标量场与高度计算。
func collect_active_passes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ps in passes:
		out.append(ps)
	if not _has_slope_cells:
		return out
	var visited := {}
	for cy in range(map_size.y):
		for cx in range(map_size.x):
			var c := Vector2i(cx, cy)
			if visited.has(c) or not is_slope(c) or slope_index(c) != 0:
				continue
			var dir := get_ramp(c) & 7
			var lv := get_level(c)
			var steps := slope_steps(c)
			var side := Vector2(HIGH_SIDE[dir])
			var perp := Vector2(-side.y, side.x)
			var run: Array[Vector2i] = [c]
			visited[c] = true
			for sgn in [-1, 1]:
				var k := 1
				while true:
					var q := c + Vector2i(roundi(perp.x * float(sgn * k)), roundi(perp.y * float(sgn * k)))
					if not in_bounds(q) or visited.has(q) or not is_slope(q):
						break
					if (get_ramp(q) & 7) != dir or get_level(q) != lv or slope_index(q) != 0 or slope_steps(q) != steps:
						break
					visited[q] = true
					run.append(q)
					k += 1
			var mid_foot := Vector2.ZERO
			for q in run:
				mid_foot += Vector2(q)
			mid_foot /= float(run.size())
			out.append({
				"low": mid_foot - side * 0.55,
				"high": mid_foot + side * (float(steps) - 0.15),
				"width": maxf(float(run.size()) + 0.6, 1.8),
				"taper": 1.6,
				"level": lv,
			})
	return out


## 按高地实际连通区域的局部包围盒构建亚格平滑标量场（空平地零计算、零内存，适配 512x512 大地图）。
func rebuild_fields(include_passes := true) -> void:
	layer_regions.clear()
	cached_max_level = max_level()
	active_passes.clear()
	if include_passes:
		active_passes = collect_active_passes()
	_fields_dirty = false
	if cached_max_level <= 0 or not organic_contours:
		return

	var sub := ORGANIC_SUB
	var step := 1.0 / float(sub)
	var seed_off := float(absi(seed_value) % 97) * 0.13
	var blur_passes := maxi(style.organic_blur_passes, 0)
	var warp := style.organic_warp

	for lv in range(1, cached_max_level + 1):
		var rects := _layer_region_rects(lv)
		var regions: Array[Dictionary] = []
		for rect in rects:
			var nx := rect.size.x * sub + 1
			var ny := rect.size.y * sub + 1
			var ox := float(rect.position.x) - 0.5
			var oy := float(rect.position.y) - 0.5
			var raw := PackedFloat32Array()
			raw.resize(nx * ny)

			# 第一步：按格心双线性采样原始占用（+1 层内，-1 层外）。
			for iy in ny:
				var fy := oy + float(iy) * step
				var y0 := floori(fy)
				var ty := fy - float(y0)
				var row := iy * nx
				for ix in nx:
					var fx := ox + float(ix) * step
					var x0 := floori(fx)
					var tx := fx - float(x0)
					var val := lerpf(
						lerpf(_cell_occ(Vector2i(x0, y0), lv), _cell_occ(Vector2i(x0 + 1, y0), lv), tx),
						lerpf(_cell_occ(Vector2i(x0, y0 + 1), lv), _cell_occ(Vector2i(x0 + 1, y0 + 1), lv), tx),
						ty)
					if ix == 0 or iy == 0 or ix == nx - 1 or iy == ny - 1:
						val = -1.0
					raw[row + ix] = val

			# 第二步：局部可分离 5 点高斯平滑，消除一切网格棱角与斜边锯齿。
			var cur := raw
			var tmp := PackedFloat32Array()
			tmp.resize(nx * ny)
			for _p in blur_passes:
				for iy in ny:
					var row := iy * nx
					for ix in nx:
						if ix <= 1 or ix >= nx - 2 or iy == 0 or iy == ny - 1:
							tmp[row + ix] = -1.0 if (ix == 0 or ix == nx - 1 or iy == 0 or iy == ny - 1) else cur[row + ix]
							continue
						tmp[row + ix] = (cur[row + ix - 2] + cur[row + ix - 1] * 4.0 + cur[row + ix] * 6.0
							+ cur[row + ix + 1] * 4.0 + cur[row + ix + 2]) * 0.0625
				for iy in ny:
					var row := iy * nx
					for ix in nx:
						if iy <= 1 or iy >= ny - 2 or ix == 0 or ix == nx - 1:
							cur[row + ix] = -1.0 if (ix == 0 or ix == nx - 1 or iy == 0 or iy == ny - 1) else tmp[row + ix]
							continue
						cur[row + ix] = (tmp[(iy - 2) * nx + ix] + tmp[(iy - 1) * nx + ix] * 4.0 + tmp[row + ix] * 6.0
							+ tmp[(iy + 1) * nx + ix] * 4.0 + tmp[(iy + 2) * nx + ix]) * 0.0625

			# 预先筛选只与当前局部区域相交的本层缓坡口（大地图多块高地时避免做 O(节点数 * 全图坡口数) 冗余计算）。
			var reg_passes: Array[Dictionary] = []
			var r_min_x := ox - 2.0
			var r_min_y := oy - 2.0
			var r_max_x := ox + float(rect.size.x) + 2.0
			var r_max_y := oy + float(rect.size.y) + 2.0
			for ps in active_passes:
				if int(ps.level) != lv:
					continue
				var lo: Vector2 = ps.low
				var hi: Vector2 = ps.high
				var pad_p := float(ps.width) * 0.5 + float(ps.taper) + 1.5
				if maxf(lo.x, hi.x) + pad_p < r_min_x or minf(lo.x, hi.x) - pad_p > r_max_x:
					continue
				if maxf(lo.y, hi.y) + pad_p < r_min_y or minf(lo.y, hi.y) - pad_p > r_max_y:
					continue
				var seg := hi - lo
				var slen := seg.length()
				if slen < 0.1:
					continue
				var dir := seg / slen
				reg_passes.append({
					"lo": lo,
					"dir": dir,
					"perp": Vector2(-dir.y, dir.x),
					"inv_len": 1.0 / slen,
					"hw": float(ps.width) * 0.5,
					"taper": float(ps.taper),
				})

			# 第三步：三频有机轮廓扰动 + 缓坡口轮廓对齐。
			for iy in range(1, ny - 1):
				var fy := oy + float(iy) * step
				var row := iy * nx
				for ix in range(1, nx - 1):
					var fx := ox + float(ix) * step
					var p := Vector2(fx, fy)
					var v := cur[row + ix]
					# 离地图外缘和局部区域边缘 1.2 格内衰减扰动，确保局部块边界恒为安全负值。
					var b_map := minf(minf(fx + 0.5, float(map_size.x) - 0.5 - fx),
						minf(fy + 0.5, float(map_size.y) - 0.5 - fy))
					var b_reg := minf(minf(float(ix) * step, float(nx - 1 - ix) * step),
						minf(float(iy) * step, float(ny - 1 - iy) * step))
					var b_fade := clampf((minf(b_map, b_reg) - 0.35) / 1.0, 0.0, 1.0)
					var pass_calm := 1.0
					for rp in reg_passes:
						var rel := p - (rp.lo as Vector2)
						var u := rel.dot(rp.dir as Vector2) * float(rp.inv_len)
						if u <= -0.75 or u >= 1.3:
							continue
						var lat := absf(rel.dot(rp.perp as Vector2))
						var hw: float = float(rp.hw)
						if lat < hw + float(rp.taper):
							pass_calm = minf(pass_calm, 0.25)
						if lat < hw + 0.45 and u < 1.25:
							var lw := 1.0 - smoothstep(hw * 0.80, hw + 0.45, lat)
							if u >= 0.0 and u <= 1.15:
								var need := 0.28 * smoothstep(-0.02, 0.28, u)
								v = maxf(v, lerpf(v, maxf(v, need), lw))
							elif u < 0.0:
								var push := -0.35 * smoothstep(0.0, 0.32, -u)
								v = minf(v, lerpf(v, minf(v, push), lw))
					if warp > 0.001 and b_fade > 0.001:
						var n1 := MATH.noise2(fx * 0.44 + 3.1, fy * 0.44 + 7.3, float(lv) * 11.0 + seed_off)
						var n2 := MATH.noise2(fx * 1.05 + 17.3, fy * 1.05 + 5.9, float(lv) * 23.0 + seed_off)
						var n3 := MATH.noise2(fx * 2.05 + 41.7, fy * 2.05 + 13.1, float(lv) * 37.0 + seed_off)
						v += (0.54 * n1 + 0.30 * n2 + 0.16 * n3) * warp * b_fade * pass_calm
					cur[row + ix] = v

			regions.append({
				"rect": rect,
				"nx": nx,
				"ny": ny,
				"values": cur,
			})
		layer_regions[lv] = regions


# 扫描第 lv 层所有非零格，按 16x16 粗块聚合出紧致包围盒，再外扩 REGION_PAD 并合并相交块。
# 大地图平地区零分配，互相靠近的高地会自动合并进同一个局部场保证过渡连续。
func _layer_region_rects(lv: int) -> Array[Rect2i]:
	var w := map_size.x
	var h := map_size.y
	var raw_rects: Array[Rect2i] = []
	const CHUNK := 16
	for cy0 in range(0, h, CHUNK):
		var cy1 := mini(cy0 + CHUNK, h)
		for cx0 in range(0, w, CHUNK):
			var cx1 := mini(cx0 + CHUNK, w)
			var min_x := cx1
			var min_y := cy1
			var max_x := -1
			var max_y := -1
			for y in range(cy0, cy1):
				var row := y * w
				for x in range(cx0, cx1):
					if (cells[row + x] & 255) >= lv:
						if x < min_x:
							min_x = x
						if x > max_x:
							max_x = x
						if y < min_y:
							min_y = y
						if y > max_y:
							max_y = y
			if max_x >= min_x:
				var x_a := maxi(min_x - REGION_PAD, 0)
				var y_a := maxi(min_y - REGION_PAD, 0)
				var x_b := mini(max_x + REGION_PAD + 1, w)
				var y_b := mini(max_y + REGION_PAD + 1, h)
				raw_rects.append(Rect2i(x_a, y_a, x_b - x_a, y_b - y_a))
	return MATH.merge_rects(raw_rects, 1)


func _cell_occ(c: Vector2i, lv: int) -> float:
	if not in_bounds(c):
		return -1.0
	if get_level(c) >= lv:
		if is_slope(c) and get_level(c) == lv:
			return 0.15
		return 1.0
	return -1.0


func ensure_fields() -> void:
	if _fields_dirty:
		rebuild_fields(true)


## 采样第 lv 层局部标量场（落在包围盒外的平地直接 O(1) 返回 -1.0）。
func sample_layer_field(lv: int, p: Vector2) -> float:
	ensure_fields()
	var regions: Array = layer_regions.get(lv, [])
	if regions.is_empty():
		return -1.0
	for region in regions:
		var rect: Rect2i = region.rect
		var ox := float(rect.position.x) - 0.5
		var oy := float(rect.position.y) - 0.5
		var fx := (p.x - ox) * float(ORGANIC_SUB)
		var fy := (p.y - oy) * float(ORGANIC_SUB)
		var nx: int = region.nx
		var ny: int = region.ny
		if fx < 0.0 or fy < 0.0 or fx > float(nx - 1) or fy > float(ny - 1):
			continue
		var ix := mini(floori(fx), nx - 2)
		var iy := mini(floori(fy), ny - 2)
		var tx := fx - float(ix)
		var ty := fy - float(iy)
		var field: PackedFloat32Array = region.values
		var r0 := iy * nx
		var r1 := (iy + 1) * nx
		return lerpf(lerpf(field[r0 + ix], field[r0 + ix + 1], tx),
			lerpf(field[r1 + ix], field[r1 + ix + 1], tx), ty)
	return -1.0


## 提取第 lv 层所有局部区域的 Marching Squares 顶面多边形与连续轮廓环（生成器与渲染器共用）。
func extract_layer_geometry(lv: int, collect_polys := true) -> Array[Dictionary]:
	ensure_fields()
	var out: Array[Dictionary] = []
	for region in layer_regions.get(lv, []):
		out.append(MATH.extract_marching_squares(region, ORGANIC_SUB, collect_polys))
	return out


func pass_height_factor(p: Vector2, lv: int) -> float:
	ensure_fields()
	return MATH.pass_height_factor(p, lv, active_passes)


func layer_top_z(p: Vector2, lv: int) -> float:
	var z := 0.0
	var r := style.rise
	for k in range(1, lv):
		if sample_layer_field(k, p) >= -0.02:
			z += r * MATH.pass_height_factor(p, k, active_passes)
	z += r * MATH.pass_height_factor(p, lv, active_passes)
	return z


func layer_bot_z(p: Vector2, lv: int) -> float:
	var z := 0.0
	var r := style.rise
	for k in range(1, lv):
		if sample_layer_field(k, p) >= -0.02:
			z += r * MATH.pass_height_factor(p, k, active_passes)
	return z


## 连续格坐标 p 处的地表高度（世界像素）。
func height_at(p: Vector2) -> float:
	ensure_fields()
	if cached_max_level <= 0:
		return 0.0
	var z := 0.0
	var r := style.rise
	for lv in range(1, cached_max_level + 1):
		if sample_layer_field(lv, p) >= 0.0:
			z += r * MATH.pass_height_factor(p, lv, active_passes)
	return z


func surface_pos(p: Vector2) -> Vector2:
	return Vector2(
		(p.x - p.y) * half_w + origin.x,
		(p.x + p.y) * half_h + half_h - height_at(p)
	)


func natural_pos(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * half_w + origin.x, (p.x + p.y) * half_h + half_h)


func sort_y(p: Vector2) -> float:
	return (p.x + p.y) * half_h + height_at(p) * 0.5 + half_h - 0.25


## 连续高度行走判定：沿两格连线采样，陡崖阻挡、自然缓坡口与平地/台顶畅通。
func can_step(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not in_bounds(from_cell) or not in_bounds(to_cell):
		return false
	var d := to_cell - from_cell
	if d == Vector2i.ZERO:
		return true
	if absi(d.x) > 1 or absi(d.y) > 1:
		return false
	ensure_fields()
	if cached_max_level <= 0:
		return true
	var a := Vector2(from_cell)
	var b := Vector2(to_cell)
	var max_step_dz := style.rise * 0.68
	var max_sub_dz := style.rise * 0.44
	var prev_z := height_at(a)
	for k in range(1, 5):
		var cur_z := height_at(a.lerp(b, float(k) * 0.25))
		if absf(cur_z - prev_z) > max_sub_dz:
			return false
		prev_z = cur_z
	return absf(height_at(b) - height_at(a)) <= max_step_dz


## 语义分区查询：返回供大地图摆物件、刷怪、铺路直接使用的分类格子表，自动避开外张岩脚与陡崖防穿模。
## 可选传入 is_blocked(cell) -> bool 排除水面/障碍格。
func classify_zones(is_blocked := Callable()) -> Dictionary:
	ensure_fields()
	var top_cells: Array[Vector2i] = []
	var pass_cells: Array[Vector2i] = []
	var cliff_blocked: Array[Vector2i] = []
	var cliff_foot_cells: Array[Vector2i] = []
	var zone_map := PackedByteArray()
	zone_map.resize(map_size.x * map_size.y)
	zone_map.fill(ZONE_FLAT_LOW)

	if cached_max_level <= 0:
		return {
			"zone_map": zone_map,
			"top_cells": top_cells,
			"pass_cells": pass_cells,
			"cliff_blocked": cliff_blocked,
			"cliff_foot_cells": cliff_foot_cells,
		}

	# 只遍历所有高地局部包围盒并集（大地图平地直接跳过）。
	var all_rects: Array[Rect2i] = []
	for lv in range(1, cached_max_level + 1):
		for reg in layer_regions.get(lv, []):
			all_rects.append(reg.rect)
	var scan_rects := MATH.merge_rects(all_rects, 1)

	# 预先从真实轮廓收集正面崖脚外侧安全点缀带与崖壁禁摆区。
	var foot_candidates := {}
	var cliff_mask := {}
	for lv in range(1, cached_max_level + 1):
		var geoms := extract_layer_geometry(lv, false)
		for g in geoms:
			for entry in g.loops:
				var pts: PackedVector2Array = entry[0]
				var closed: bool = bool(entry[1])
				var nrms := MATH.loop_vertex_normals(pts, closed)
				for i in pts.size():
					var p := pts[i]
					var h := maxf(layer_top_z(p, lv) - layer_bot_z(p, lv), 0.0)
					if h < style.rise * 0.22:
						continue
					var vn := nrms[i]
					# 崖沿本身与外张岩脚所在格标记为禁摆区，防树/石头被切开。
					var c_edge := Vector2i(roundi(p.x), roundi(p.y))
					var p_bat := p + vn * (style.wall_batter * 1.1)
					var c_bat := Vector2i(roundi(p_bat.x), roundi(p_bat.y))
					if in_bounds(c_edge):
						cliff_mask[c_edge] = true
					if in_bounds(c_bat):
						cliff_mask[c_bat] = true
					# 朝向镜头的崖脚外侧 1.15 ~ 1.65 格是极佳的草丛/石块自然过渡点缀带。
					if vn.x + vn.y > 0.25:
						var p_dec := p + vn * (style.wall_batter + 1.15)
						var c_dec := Vector2i(roundi(p_dec.x), roundi(p_dec.y))
						if in_bounds(c_dec) and not cliff_mask.has(c_dec):
							foot_candidates[c_dec] = lv

	for rect in scan_rects:
		for y in range(rect.position.y, rect.position.y + rect.size.y):
			for x in range(rect.position.x, rect.position.x + rect.size.x):
				var c := Vector2i(x, y)
				if not in_bounds(c):
					continue
				if is_blocked.is_valid() and bool(is_blocked.call(c)):
					continue
				var idx := y * map_size.x + x
				var p := Vector2(c)
				# 检查是否在自然缓坡通道内。
				var in_pass := false
				for ps in active_passes:
					var lo: Vector2 = ps.low
					var hi: Vector2 = ps.high
					var seg := hi - lo
					var slen := seg.length()
					if slen < 0.1:
						continue
					var dir := seg / slen
					var perp := Vector2(-dir.y, dir.x)
					var rel := p - lo
					var u := rel.dot(dir) / slen
					var lat := absf(rel.dot(perp))
					if u >= -0.35 and u <= 1.15 and lat <= float(ps.width) * 0.55:
						in_pass = true
						break
				if in_pass:
					zone_map[idx] = ZONE_PASS
					pass_cells.append(c)
					continue
				if cliff_mask.has(c):
					zone_map[idx] = ZONE_CLIFF_BLOCKED
					cliff_blocked.append(c)
					continue
				# 检查是否处于高地安全平顶（标量场值 >= 0.48 确保距崖沿留足边距，不贴边悬空）。
				var top_lv := 0
				for lv in range(cached_max_level, 0, -1):
					if sample_layer_field(lv, p) >= 0.48:
						top_lv = lv
						break
				if top_lv > 0:
					zone_map[idx] = ZONE_PLATEAU_TOP
					top_cells.append(c)
					continue
				if foot_candidates.has(c):
					var foot_lv: int = int(foot_candidates[c])
					if sample_layer_field(foot_lv, p) < -0.25:
						zone_map[idx] = ZONE_CLIFF_FOOT
						cliff_foot_cells.append(c)

	return {
		"zone_map": zone_map,
		"top_cells": top_cells,
		"pass_cells": pass_cells,
		"cliff_blocked": cliff_blocked,
		"cliff_foot_cells": cliff_foot_cells,
	}


## 按连通分量统计地图上所有独立高地簇（按最高层级降序、面积降序排列）。
## 返回每块高地的 {center: Vector2i, summit: Vector2i, max_level: int, cell_count: int}，便于任意随机布局下做镜头聚焦、地标投放与连通校验。
func find_plateau_clusters(min_cells := 5) -> Array[Dictionary]:
	ensure_fields()
	var clusters: Array[Dictionary] = []
	if cached_max_level <= 0:
		return clusters
	var visited := PackedByteArray()
	visited.resize(map_size.x * map_size.y)
	visited.fill(0)
	for y in map_size.y:
		for x in map_size.x:
			var idx := y * map_size.x + x
			if visited[idx] != 0 or (cells[idx] & 255) <= 0:
				continue
			var queue: Array[Vector2i] = [Vector2i(x, y)]
			visited[idx] = 1
			var head := 0
			var sum_pos := Vector2.ZERO
			var max_lv := 0
			var best_summit := Vector2i(x, y)
			var best_field := -1e9
			while head < queue.size():
				var cur := queue[head]
				head += 1
				var lv := get_level(cur)
				sum_pos += Vector2(cur)
				var fval := sample_layer_field(lv, Vector2(cur))
				if lv > max_lv or (lv == max_lv and fval > best_field):
					max_lv = lv
					best_field = fval
					best_summit = cur
				for d in MATH.CARDINAL_DIRS:
					var nxt := cur + d
					if not in_bounds(nxt):
						continue
					var n_idx := nxt.y * map_size.x + nxt.x
					if visited[n_idx] == 0 and (cells[n_idx] & 255) > 0:
						visited[n_idx] = 1
						queue.append(nxt)
			if queue.size() >= min_cells:
				var avg := sum_pos / float(queue.size())
				clusters.append({
					"center": Vector2i(roundi(avg.x), roundi(avg.y)),
					"summit": best_summit,
					"max_level": max_lv,
					"cell_count": queue.size(),
				})
	clusters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.max_level) != int(b.max_level):
			return int(a.max_level) > int(b.max_level)
		return int(a.cell_count) > int(b.cell_count)
	)
	return clusters


## 导出为可写入大地图 JSON / 存档的轻量字典（稀疏存储非零格，512x512 大地图也只有几 KB）。
func to_dict() -> Dictionary:
	var sparse: Array = []
	for i in cells.size():
		if cells[i] != 0:
			sparse.append(i)
			sparse.append(cells[i])
	var pass_list: Array = []
	for ps in passes:
		var lo: Vector2 = ps.low
		var hi: Vector2 = ps.high
		pass_list.append([lo.x, lo.y, hi.x, hi.y, float(ps.width), float(ps.taper), int(ps.level)])
	return {
		"version": 2,
		"size": [map_size.x, map_size.y],
		"tile": [tile.x, tile.y],
		"organic": organic_contours,
		"seed": seed_value,
		"style": style.to_dict(),
		"passes": pass_list,
		"sparse_cells": sparse,
	}


## 从字典恢复数据（同时兼容旧版 base64 格式与新版稀疏格式）。
func from_dict(d: Dictionary) -> void:
	var sz: Array = d.get("size", [0, 0])
	var tl: Array = d.get("tile", [176.0, 88.0])
	if d.has("style") and d.style is Dictionary:
		style = STYLE_CLS.from_dict(d.style)
	elif d.has("rise"):
		style = STYLE_CLS.preset("moss_stone")
		style.rise = float(d.rise)
	organic_contours = bool(d.get("organic", true))
	seed_value = int(d.get("seed", 0))
	setup(Vector2i(int(sz[0]), int(sz[1])), Vector2(float(tl[0]), float(tl[1])), style.rise)
	if d.has("sparse_cells"):
		var sp: Array = d.sparse_cells
		var i := 0
		while i + 1 < sp.size():
			var idx := int(sp[i])
			if idx >= 0 and idx < cells.size():
				cells[idx] = int(sp[i + 1])
			i += 2
	elif d.has("cells"):
		var raw: PackedByteArray = Marshalls.base64_to_raw(String(d.cells))
		if not raw.is_empty():
			cells = PackedInt32Array(raw)
			cells.resize(map_size.x * map_size.y)
	passes.clear()
	for entry in d.get("passes", []):
		if entry is Array and entry.size() >= 7:
			add_pass(Vector2(float(entry[0]), float(entry[1])), Vector2(float(entry[2]), float(entry[3])),
				float(entry[4]), float(entry[5]), int(entry[6]))
	invalidate_fields()
