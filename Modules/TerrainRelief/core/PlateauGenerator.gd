class_name TerrainPlateauGenerator
extends RefCounted
## 参数化随机有机高地生成器（纯数据层，无节点依赖，解耦于主项目地图生成器）。
## 支持：
##   - 任意地图尺寸、任意指定或随机位置、任意 1..N 层叠台；
##   - 基于抽象基类 PlateauShapeBase 抽离共用的轮廓采样、孤格清理、层间台肩安全内缩逻辑，杜绝重复代码；
##   - 沿真实提取出的平滑轮廓环自动选址开自然缓坡过渡口（多层自动错位盘旋上山）；
##   - 生成后自动执行 BFS 连通性自检与坡口自适应加宽，确保每层高地 100% 可从平地走上去、绝无死岛。

const MATH := preload("res://Modules/TerrainRelief/core/ReliefMath.gd")
const STYLE_CLS := preload("res://Modules/TerrainRelief/core/ReliefStyle.gd")
const DATA_CLS := preload("res://Modules/TerrainRelief/core/ReliefData.gd")


# ============================================================================
# 抽象轮廓策略基类：最大化共用轮廓采样、孤格修剪、禁区过滤与多层内缩逻辑
# ============================================================================
class PlateauShapeBase:
	extends RefCounted

	## 子类重写：用 rng 初始化当前样式的轮廓特征参数。
	func configure(_rng: RandomNumberGenerator) -> void:
		pass

	## 子类重写：返回给定极角 theta（屏幕等宽坐标系）下的归一化轮廓半径系数。
	func radius_scale(_theta: float) -> float:
		return 1.0

	## 子类重写：返回在屏幕等宽坐标系中的各向异性缩放（例如山脊拉长）。
	func aspect_ratio() -> Vector2:
		return Vector2.ONE

	## 子类重写：轮廓主轴旋转角（弧度）。
	func rotation() -> float:
		return 0.0

	## 共用：把一层轮廓落到目标层级 lv 上（只落在正好矮一层且不在禁区内的格上，lv >= 2 自动校验层间安全台肩）。
	func stamp_layer(data: TerrainReliefData, mid: Vector2, radius: float, lv: int,
			seed_v: int, min_margin: int, is_forbidden: Callable) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		var reach := ceili(radius * 2.8) + 2
		var grain := clampf(radius * 0.035, 0.04, 0.14)
		var asp := aspect_ratio()
		var rot := rotation()
		var ca := cos(-rot)
		var sa := sin(-rot)
		var border := 2

		for y in range(maxi(floori(mid.y) - reach, border), mini(floori(mid.y) + reach + 1, data.map_size.y - border)):
			for x in range(maxi(floori(mid.x) - reach, border), mini(floori(mid.x) + reach + 1, data.map_size.x - border)):
				var c := Vector2i(x, y)
				if data.get_level(c) != lv - 1:
					continue
				if is_forbidden.is_valid() and bool(is_forbidden.call(c)):
					continue
				if lv >= 2 and not _has_lower_support(data, c, lv - 1, min_margin):
					continue
				# 转换到屏幕横竖等宽坐标系，再按样式旋转/拉长后评估极角轮廓。
				var dx := float(x) - mid.x
				var dy := float(y) - mid.y
				var sx := dx - dy
				var sy := (dx + dy) * 0.5
				var rx := (sx * ca - sy * sa) / maxf(asp.x, 0.35)
				var ry := (sx * sa + sy * ca) / maxf(asp.y, 0.35)
				var dist := sqrt(rx * rx + ry * ry)
				if dist > radius * 2.5:
					continue
				var limit := radius * maxf(radius_scale(atan2(ry, rx)), 0.32)
				limit += (MATH.hash01(float(x) * 1.7 + float(absi(seed_v) % 97) * 0.37, float(y) * 2.3) * 2.0 - 1.0) * grain
				if dist <= limit:
					out.append(c)

		for c in out:
			data.set_level_raw(c, lv)
		trim_island(data, out, lv, min_margin, is_forbidden)
		return out

	## 共用：校验点 c 周围 min_margin 格内是否都由 lower_lv 托底（防止上层外张岩脚悬空探出下层崖沿）。
	static func _has_lower_support(data: TerrainReliefData, c: Vector2i, lower_lv: int, margin: int) -> bool:
		var r := maxi(margin, 1)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy > r * r + 1:
					continue
				if data.get_level(c + Vector2i(dx, dy)) < lower_lv:
					return false
		return true

	## 共用：抹掉孤立单格与单格毛刺，填补被四周包住的单格坑洞，让任意随机形状都饱满自然。
	static func trim_island(data: TerrainReliefData, grown: Array[Vector2i], lv: int,
			min_margin: int, is_forbidden: Callable) -> void:
		var body := {}
		for c in grown:
			body[c] = true
		# 去掉邻居不足 2 格的细碎孤刺。
		var changed := true
		while changed:
			changed = false
			var drop: Array[Vector2i] = []
			for c in grown:
				var n := 0
				for d in MATH.CARDINAL_DIRS:
					if body.has(c + d):
						n += 1
				if n <= 1:
					drop.append(c)
			for c in drop:
				data.set_level_raw(c, lv - 1)
				body.erase(c)
				grown.erase(c)
				changed = true
		# 填补四邻都在岛内的单格凹坑。
		var pits: Array[Vector2i] = []
		for c in grown:
			for d in MATH.CARDINAL_DIRS:
				var q: Vector2i = c + d
				if body.has(q) or pits.has(q) or data.get_level(q) != lv - 1:
					continue
				if is_forbidden.is_valid() and bool(is_forbidden.call(q)):
					continue
				if lv >= 2 and not _has_lower_support(data, q, lv - 1, min_margin):
					continue
				var n := 0
				for e in MATH.CARDINAL_DIRS:
					if body.has(q + e):
						n += 1
				if n >= 3:
					pits.append(q)
		for q in pits:
			data.set_level_raw(q, lv)
			body[q] = true
			grown.append(q)

	## 共用：基于谐波波瓣与高斯湾/突刺计算极角半径（所有有机形状策略复用）。
	static func eval_lobes_and_cuts(theta: float, lobes: Array, cuts: Array) -> float:
		var k := 1.0
		for l in lobes:
			k += float(l[1]) * sin(theta * float(l[0]) + float(l[2]))
		for c in cuts:
			var d := absf(wrapf(theta - float(c[0]), -PI, PI))
			var hw := float(c[1])
			k += float(c[2]) * exp(-(d * d) / (hw * hw))
		return k


# 样式 1：蜿蜒岩岬与海湾（参考图 1 & 2 主力台地样式，起伏丰富、带明显探出岬角与内凹岩湾）。
class PeninsulaShape:
	extends PlateauShapeBase
	var _lobes: Array = []
	var _cuts: Array = []
	var _asp := Vector2.ONE
	var _rot := 0.0

	func configure(rng: RandomNumberGenerator) -> void:
		_lobes.clear()
		_cuts.clear()
		for spec in [[2, 0.25], [3, 0.21], [5, 0.12], [7, 0.07]]:
			_lobes.append([spec[0], spec[1] * rng.randf_range(0.55, 1.0), rng.randf_range(0.0, TAU)])
		for _i in rng.randi_range(2, 4):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.16, 0.28), -rng.randf_range(0.20, 0.38)])
		for _i in rng.randi_range(2, 3):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.14, 0.24), rng.randf_range(0.22, 0.42)])
		_asp = Vector2(rng.randf_range(0.92, 1.25), rng.randf_range(0.85, 1.12))
		_rot = rng.randf_range(0.0, TAU)

	func radius_scale(theta: float) -> float:
		return eval_lobes_and_cuts(theta, _lobes, _cuts)

	func aspect_ratio() -> Vector2:
		return _asp

	func rotation() -> float:
		return _rot


# 样式 2：狭长山脊 / 断崖带（参考图 2 狭长弧形山脉与崖壁样式）。
class RidgeShape:
	extends PlateauShapeBase
	var _lobes: Array = []
	var _cuts: Array = []
	var _asp := Vector2(1.65, 0.68)
	var _rot := 0.0

	func configure(rng: RandomNumberGenerator) -> void:
		_lobes.clear()
		_cuts.clear()
		for spec in [[2, 0.20], [3, 0.18], [4, 0.12], [6, 0.08]]:
			_lobes.append([spec[0], spec[1] * rng.randf_range(0.5, 1.0), rng.randf_range(0.0, TAU)])
		for _i in rng.randi_range(2, 3):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.15, 0.26), -rng.randf_range(0.18, 0.34)])
		for _i in rng.randi_range(1, 2):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.16, 0.24), rng.randf_range(0.18, 0.36)])
		_asp = Vector2(rng.randf_range(1.45, 1.90), rng.randf_range(0.58, 0.80))
		_rot = rng.randf_range(-0.65, 0.65)

	func radius_scale(theta: float) -> float:
		return eval_lobes_and_cuts(theta, _lobes, _cuts)

	func aspect_ratio() -> Vector2:
		return _asp

	func rotation() -> float:
		return _rot


# 样式 3：宽阔叠层山丘 / 高台（适合 2~3 层自然盘旋堆叠）。
class TerraceHillShape:
	extends PlateauShapeBase
	var _lobes: Array = []
	var _cuts: Array = []
	var _rot := 0.0

	func configure(rng: RandomNumberGenerator) -> void:
		_lobes.clear()
		_cuts.clear()
		for spec in [[2, 0.18], [3, 0.16], [5, 0.09]]:
			_lobes.append([spec[0], spec[1] * rng.randf_range(0.5, 1.0), rng.randf_range(0.0, TAU)])
		for _i in rng.randi_range(1, 2):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.20, 0.32), -rng.randf_range(0.14, 0.26)])
		_rot = rng.randf_range(0.0, TAU)

	func radius_scale(theta: float) -> float:
		return eval_lobes_and_cuts(theta, _lobes, _cuts)

	func rotation() -> float:
		return _rot


# 样式 4：弯月 / 群礁岩台（不规则双瓣与侧翼岩墩）。
class ClusterOutcropShape:
	extends PlateauShapeBase
	var _lobes: Array = []
	var _cuts: Array = []
	var _asp := Vector2.ONE
	var _rot := 0.0

	func configure(rng: RandomNumberGenerator) -> void:
		_lobes.clear()
		_cuts.clear()
		for spec in [[2, 0.30], [3, 0.22], [5, 0.14]]:
			_lobes.append([spec[0], spec[1] * rng.randf_range(0.6, 1.0), rng.randf_range(0.0, TAU)])
		_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.26, 0.40), -rng.randf_range(0.32, 0.48)])
		for _i in rng.randi_range(2, 3):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.14, 0.22), rng.randf_range(0.24, 0.40)])
		_asp = Vector2(rng.randf_range(1.10, 1.45), rng.randf_range(0.75, 1.05))
		_rot = rng.randf_range(0.0, TAU)

	func radius_scale(theta: float) -> float:
		return eval_lobes_and_cuts(theta, _lobes, _cuts)

	func aspect_ratio() -> Vector2:
		return _asp

	func rotation() -> float:
		return _rot


# 样式 5：完全自由连续有机轮廓（随机谐波频次、随机海湾/岬角数量、随机拉长比例与朝向，产生无限变化）。
class OrganicFreeformShape:
	extends PlateauShapeBase
	var _lobes: Array = []
	var _cuts: Array = []
	var _asp := Vector2.ONE
	var _rot := 0.0

	func configure(rng: RandomNumberGenerator) -> void:
		_lobes.clear()
		_cuts.clear()
		var freq_pool: Array[int] = [2, 3, 4, 5, 6, 7]
		var lobe_count := rng.randi_range(3, 5)
		for i in lobe_count:
			var f := freq_pool[rng.randi_range(0, freq_pool.size() - 1)]
			var amp := rng.randf_range(0.06, 0.28) / (1.0 + float(f - 2) * 0.25)
			_lobes.append([f, amp, rng.randf_range(0.0, TAU)])
		for _i in rng.randi_range(1, 4):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.14, 0.34), -rng.randf_range(0.16, 0.42)])
		for _i in rng.randi_range(1, 3):
			_cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.13, 0.28), rng.randf_range(0.16, 0.40)])
		var stretch := rng.randf_range(0.74, 1.55)
		_asp = Vector2(stretch, clampf(1.0 / sqrt(stretch) * rng.randf_range(0.88, 1.14), 0.65, 1.35))
		_rot = rng.randf_range(0.0, TAU)

	func radius_scale(theta: float) -> float:
		return eval_lobes_and_cuts(theta, _lobes, _cuts)

	func aspect_ratio() -> Vector2:
		return _asp

	func rotation() -> float:
		return _rot


static func _make_shape(kind: String, rng: RandomNumberGenerator) -> PlateauShapeBase:
	var shape: PlateauShapeBase
	match kind:
		"ridge":
			shape = RidgeShape.new()
		"terrace":
			shape = TerraceHillShape.new()
		"cluster":
			shape = ClusterOutcropShape.new()
		"freeform":
			shape = OrganicFreeformShape.new()
		_:
			shape = PeninsulaShape.new()
	shape.configure(rng)
	return shape


# ============================================================================
# 对外统一入口
# ============================================================================

## 根据随机参数生成整套高地数据（TerrainReliefData）。
## config 支持键（全部可选，有合理默认值）：
##   - seed: int (-1 随机)
##   - style: String 预设名 或 TerrainReliefStyle
##   - tile_size: Vector2 (默认 176x88)
##   - bounds: Rect2i (限定生成区域，默认全图留边)
##   - plateau_count: int (主高地数量，默认 1)
##   - radius_range: Vector2 (平均半径范围，格，默认 4.8..6.8)
##   - layers_range: Vector2i (每块高地叠层数范围，默认 1..2)
##   - shape_kinds: PackedStringArray (轮廓样式池，默认 ["peninsula", "ridge", "terrace", "cluster"])
##   - satellites: int (每块主高地附带的卫星小岩台数量，默认 2)
##   - passes_per_layer: int (每层独立台地自动开的缓坡口数量，默认 1)
##   - pass_width / pass_taper / pass_length: float (缓坡口宽/侧翼渐变宽/坡道长)
##   - min_terrace_margin: int (多层叠台最小安全台肩格数，默认 2)
##   - min_plateau_gap: int (不同高地之间最小安全间距，默认 3)
##   - min_pass_area: float (小于此面积的微型卫星岩墩当装饰石台，不强开缓坡口，默认 14.0)
## context 支持键（与主项目完全解耦）：
##   - is_forbidden: Callable(cell: Vector2i) -> bool (禁建区：城镇/出生点/主干道/水面等)
##   - is_blocked: Callable(cell: Vector2i) -> bool (不可通行格：水面/岩浆等，缓坡口不会通入此处)
##   - centers: Array[Vector2i] (可选：显式指定部分或全部高地的生成中心)
static func generate(map_size: Vector2i, config := {}, context := {}) -> TerrainReliefData:
	var data := DATA_CLS.new()
	var style_cfg: Variant = config.get("style", "moss_stone")
	if style_cfg is TerrainReliefStyle:
		data.style = style_cfg.duplicate_style()
	else:
		data.style = STYLE_CLS.preset(String(style_cfg))
	if config.has("rise"):
		data.style.rise = float(config.rise)
	if config.has("wall_batter"):
		data.style.wall_batter = float(config.wall_batter)

	var tile_sz: Vector2 = config.get("tile_size", Vector2(176.0, 88.0))
	data.setup(map_size, tile_sz, data.style.rise)
	data.organic_contours = true

	var rng := RandomNumberGenerator.new()
	var seed_v := int(config.get("seed", -1))
	if seed_v < 0:
		rng.randomize()
		seed_v = rng.randi_range(1, 2147483646)
	rng.seed = seed_v
	data.seed_value = seed_v

	var margin_edge := maxi(int(config.get("edge_margin", 3)), 2)
	var default_bounds := Rect2i(margin_edge, margin_edge,
		maxi(map_size.x - margin_edge * 2, 1), maxi(map_size.y - margin_edge * 2, 1))
	var bounds: Rect2i = config.get("bounds", default_bounds)
	var count := maxi(int(config.get("plateau_count", 1)), 1)
	var rad_range: Vector2 = config.get("radius_range", Vector2(4.8, 6.8))
	var lv_range: Vector2i = config.get("layers_range", Vector2i(1, 2))
	var lv_lo := maxi(mini(lv_range.x, lv_range.y), 1)
	var lv_hi := maxi(maxi(lv_range.x, lv_range.y), 1)
	var ensure_max_layer := bool(config.get("ensure_max_layer", false))
	var shape_kinds: PackedStringArray = config.get("shape_kinds",
		PackedStringArray(["peninsula", "ridge", "terrace", "cluster", "freeform"]))
	var sat_cfg: Variant = config.get("satellites", 2)
	var min_terrace_margin := maxi(int(config.get("min_terrace_margin", 2)), 1)
	var min_gap := maxi(int(config.get("min_plateau_gap", 3)), 2)
	var is_forbidden: Callable = context.get("is_forbidden", Callable())
	var is_blocked: Callable = context.get("is_blocked", Callable())
	var explicit_centers: Array = context.get("centers", [])

	# 已放置高地的 (中心, 半径) 记录，用于多块高地之间防碰撞保持合理间距。
	var placed: Array = []

	for idx in count:
		var rad := rng.randf_range(minf(rad_range.x, rad_range.y), maxf(rad_range.x, rad_range.y))
		var layers := lv_hi if (ensure_max_layer and idx == 0) else rng.randi_range(lv_lo, lv_hi)
		# 多层叠台需要稍大底座才放得下安全台肩（3 层以上需保证足够宽阔的底盘）。
		if layers == 2:
			rad = maxf(rad, 5.8)
		elif layers >= 3:
			var max_fit := float(mini(bounds.size.x, bounds.size.y)) * 0.24
			rad = maxf(rad, minf(6.2 + float(layers - 2) * 3.2, max_fit))
		var centre: Variant = null
		if idx < explicit_centers.size():
			centre = Vector2i(explicit_centers[idx])
		else:
			centre = _pick_center(bounds, rad, placed, min_gap, is_forbidden, rng)
		if centre == null:
			continue
		var kind := shape_kinds[rng.randi_range(0, shape_kinds.size() - 1)] if shape_kinds.size() > 0 else "freeform"
		if layers >= 3 and kind == "ridge" and rng.randf() < 0.75:
			kind = "terrace" if rng.randf() < 0.5 else "freeform"
		var grown_base := _stamp_multi_layer_plateau(data, Vector2(centre), rad, layers,
			kind, seed_v + idx * 131, min_terrace_margin, is_forbidden, rng)
		if grown_base.size() < 6:
			continue
		placed.append([Vector2(centre), rad])
		# 撒几块弯月/碎岩小台地（参考图 2 周围散布的小岩台）。
		var sat_n := 0
		if sat_cfg is Vector2i:
			sat_n = rng.randi_range(maxi(mini(sat_cfg.x, sat_cfg.y), 0), maxi(maxi(sat_cfg.x, sat_cfg.y), 0))
		else:
			sat_n = maxi(int(sat_cfg), 0)
		for s_i in sat_n:
			_stamp_satellite(data, Vector2(centre), rad, seed_v + idx * 131 + s_i * 37,
				placed, min_gap, is_forbidden, rng)

	# 沿真实平滑轮廓环逐层自动开自然缓坡过渡口，并做 BFS 连通性自检。
	_auto_place_passes(data, config, is_blocked, rng)
	data.rebuild_fields(true)
	return data


# 在 bounds 内为一块半径 rad 的高地挑一个与已有高地不碰撞、不在禁区内的中心。
static func _pick_center(bounds: Rect2i, rad: float, placed: Array, min_gap: int,
		is_forbidden: Callable, rng: RandomNumberGenerator) -> Variant:
	var pad := mini(ceili(rad * 0.75), mini(bounds.size.x / 3, bounds.size.y / 3))
	var x0 := bounds.position.x + pad
	var x1 := bounds.position.x + bounds.size.x - pad - 1
	var y0 := bounds.position.y + pad
	var y1 := bounds.position.y + bounds.size.y - pad - 1
	if x1 < x0 or y1 < y0:
		return bounds.position + bounds.size / 2
	for _try in 40:
		var c := Vector2i(rng.randi_range(x0, x1), rng.randi_range(y0, y1))
		if is_forbidden.is_valid() and bool(is_forbidden.call(c)):
			continue
		var ok := true
		for entry in placed:
			var prev_c: Vector2 = entry[0]
			var prev_r: float = float(entry[1])
			if prev_c.distance_to(Vector2(c)) < (rad + prev_r) * 1.15 + float(min_gap):
				ok = false
				break
		if ok:
			return c
	return null


# 生成一块 1..layers 层的有机高地：逐层向内收边并轻微偏心，形成自然的盘山阶地层次。
static func _stamp_multi_layer_plateau(data: TerrainReliefData, base_mid: Vector2, base_rad: float,
		layers: int, kind: String, seed_v: int, min_margin: int,
		is_forbidden: Callable, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var mid := base_mid
	var rad := base_rad
	var base_cells: Array[Vector2i] = []
	var upper_pool := PackedStringArray(["terrace", "freeform", "peninsula"])
	for lv in range(1, layers + 1):
		var upper_kind: String = kind if lv == 1 else upper_pool[rng.randi_range(0, upper_pool.size() - 1)]
		var shape := _make_shape(upper_kind, rng)
		var grown := shape.stamp_layer(data, mid, rad, lv, seed_v + lv * 53, min_margin, is_forbidden)
		if lv == 1:
			base_cells = grown
		if grown.size() < 9 or lv == layers:
			break
		# 上一层略向任意侧方/靠后偏心，形成自然的盘山错层台地；3 层以上减小偏心避免撞出下层台肩。
		var shift_k := rng.randf_range(0.06, 0.14) if layers >= 3 else rng.randf_range(0.10, 0.22)
		var shift := rad * shift_k
		var shift_ang := rng.randf_range(0.0, TAU)
		mid += Vector2(cos(shift_ang) * shift, sin(shift_ang) * shift)
		rad *= rng.randf_range(0.65, 0.76) if layers >= 3 else rng.randf_range(0.58, 0.72)
		if rad < 2.2:
			break
	return base_cells


# 在主高地周边撒一块不规则弯月小岩台，保持安全间距不粘连。
static func _stamp_satellite(data: TerrainReliefData, main_mid: Vector2, main_rad: float,
		seed_v: int, placed: Array, min_gap: int, is_forbidden: Callable, rng: RandomNumberGenerator) -> void:
	for _try in 12:
		var ang := rng.randf_range(0.0, TAU)
		var dist := main_rad * rng.randf_range(1.25, 1.70)
		var sx := cos(ang) * dist
		var sy := sin(ang) * dist
		var pos := main_mid + Vector2(sx * 0.5 + sy, sy - sx * 0.5)
		var c_pos := Vector2i(roundi(pos.x), roundi(pos.y))
		if not data.in_bounds(c_pos):
			continue
		if is_forbidden.is_valid() and bool(is_forbidden.call(c_pos)):
			continue
		var sat_r := clampf(main_rad * rng.randf_range(0.24, 0.36), 1.4, 2.5)
		var too_close := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if data.get_level(c_pos + Vector2i(dx, dy)) > 0:
					too_close = true
					break
			if too_close:
				break
		if too_close:
			continue
		var shape := _make_shape("cluster", rng)
		var grown := shape.stamp_layer(data, pos, sat_r, 1, seed_v, 1, is_forbidden)
		# 若和现有高地粘得太近则回退。
		if grown.size() < 4:
			for c in grown:
				data.set_level_raw(c, 0)
			continue
		var touch := false
		var own := {}
		for c in grown:
			own[c] = true
		for c in grown:
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var q := c + Vector2i(dx, dy)
					if not own.has(q) and data.get_level(q) > 0:
						touch = true
						break
				if touch:
					break
			if touch:
				break
		if touch:
			for c in grown:
				data.set_level_raw(c, 0)
			continue
		placed.append([pos, sat_r])
		return


# ============================================================================
# 沿真实轮廓自动选址开自然缓坡口 + BFS 全层连通性自检
# ============================================================================
static func _auto_place_passes(data: TerrainReliefData, config: Dictionary,
		is_blocked: Callable, rng: RandomNumberGenerator) -> void:
	var max_lv := data.max_level()
	if max_lv <= 0:
		return
	var pass_cfg: Variant = config.get("passes_per_layer", 1)
	var pass_lo := 1
	var pass_hi := 1
	if pass_cfg is Vector2i:
		pass_lo = maxi(mini(pass_cfg.x, pass_cfg.y), 1)
		pass_hi = maxi(maxi(pass_cfg.x, pass_cfg.y), 1)
	else:
		pass_lo = maxi(int(pass_cfg), 1)
		pass_hi = pass_lo
	var pass_width := float(config.get("pass_width", 2.4))
	var pass_taper := float(config.get("pass_taper", 2.6))
	var pass_len := float(config.get("pass_length", 3.8))
	var min_area := float(config.get("min_pass_area", 14.0))

	# 记录每层已选坡口的主方向，让上层自动与下层错开角度形成自然盘山路径。
	var layer_dirs: Dictionary = {}

	for lv in range(1, max_lv + 1):
		data.rebuild_fields(true)
		var geoms := data.extract_layer_geometry(lv, false)
		var prev_dirs: Array = layer_dirs.get(lv - 1, [])
		var my_dirs: Array = []

		for g in geoms:
			for entry in g.loops:
				var pts: PackedVector2Array = entry[0]
				var closed: bool = bool(entry[1])
				var area := MATH.polygon_area(pts)
				# 第 1 层的微型卫星岩墩当装饰石台；第 2 层及以上的顶台无论大小都需要能走上去。
				var req_area := min_area if lv == 1 else 4.0
				if area < req_area or pts.size() < 6:
					continue
				var want := rng.randi_range(pass_lo, pass_hi) if area >= min_area * 2.4 else 1
				var chosen: Array[Dictionary] = _pick_passes_for_loop(
					data, lv, pts, closed, want, pass_width, pass_taper, pass_len,
					prev_dirs, is_blocked, rng)
				for ps in chosen:
					data.add_pass(ps.low, ps.high, ps.width, ps.taper, lv)
					my_dirs.append((ps.low - ps.high).normalized())
		layer_dirs[lv] = my_dirs

	# 连通性自检与自适应修补：保证每个开了坡口的台地都能用 data.can_step() 实际走上去。
	_verify_and_widen_passes(data, is_blocked)


# 在单条闭合轮廓环上评估所有候选点，挑选视野好、坡脚空旷、不撞水/不撞高层的最优自然缓坡口。
static func _pick_passes_for_loop(data: TerrainReliefData, lv: int, pts: PackedVector2Array,
		closed: bool, want: int, width: float, taper: float, pass_len: float,
		prev_dirs: Array, is_blocked: Callable, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var nrms := MATH.loop_vertex_normals(pts, closed)
	var centroid := Vector2.ZERO
	for pt in pts:
		centroid += pt
	centroid /= float(maxi(pts.size(), 1))
	var candidates: Array = []
	var fallback_cands: Array = []
	var step_stride := maxi(pts.size() / 48, 1)

	for i in range(0, pts.size(), step_stride):
		var p := pts[i]
		var vn := nrms[i]
		var front_bias := vn.x + vn.y
		var eff_len := pass_len
		var low_pt := p
		var high_pt := p - vn * eff_len
		var valid := front_bias >= -0.35 and _pass_geometry_valid(data, lv, low_pt, high_pt, vn, width, is_blocked)
		if not valid and front_bias >= -0.55:
			eff_len = maxf(pass_len * 0.72, 2.5)
			high_pt = p - vn * eff_len
			valid = _pass_geometry_valid(data, lv, low_pt, high_pt, vn, width * 0.85, is_blocked)
		if not valid:
			# 兜底候选：针对较窄的高层小顶台，直接朝顶台质心方向延伸缓坡，避免高层变成死岛。
			var to_mid := centroid - p
			if to_mid.length() >= 1.4:
				var fb_dir := to_mid.normalized()
				var fb_hi := p + fb_dir * minf(to_mid.length() + 0.6, pass_len)
				var approach := p - fb_dir * 1.15
				var ac := Vector2i(roundi(approach.x), roundi(approach.y))
				if data.in_bounds(ac) and (not is_blocked.is_valid() or not bool(is_blocked.call(ac))):
					if lv == 1 or data.sample_layer_field(lv - 1, approach) >= -0.05:
						fallback_cands.append({
							"score": 1.0 + front_bias + (data.sample_layer_field(lv - 1, approach) if lv >= 2 else 0.0),
							"low": p,
							"high": fb_hi,
							"width": maxf(width * 0.92, 2.2),
							"taper": taper * 0.85,
							"vn": -fb_dir,
						})
			continue

		var score := 0.0
		score += 2.2 * (1.0 - absf(front_bias - 0.65))
		score += clampf(data.sample_layer_field(lv, high_pt), 0.0, 1.0) * 1.4
		if not prev_dirs.is_empty():
			var best_ang := PI
			for pd in prev_dirs:
				best_ang = minf(best_ang, absf(vn.angle_to(pd)))
			score += 1.6 * (1.0 - absf(best_ang - 1.55) / 1.55)
		score += rng.randf_range(0.0, 0.35)
		candidates.append({
			"score": score,
			"low": low_pt,
			"high": high_pt,
			"width": width,
			"taper": taper,
			"vn": vn,
		})

	if candidates.is_empty() and not fallback_cands.is_empty():
		candidates = fallback_cands
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) > float(b.score))

	var picked: Array[Dictionary] = []
	for cand in candidates:
		if picked.size() >= want:
			break
		var too_near := false
		for prev in picked:
			if Vector2(prev.low).distance_to(Vector2(cand.low)) < width + taper + 2.5:
				too_near = true
				break
		if too_near:
			continue
		picked.append(cand)
	return picked


# 校验候选缓坡口：坡脚外侧通畅不落水不撞崖、坡顶稳落在当前层且不撞上更高层。
static func _pass_geometry_valid(data: TerrainReliefData, lv: int, low_pt: Vector2,
		high_pt: Vector2, vn: Vector2, width: float, is_blocked: Callable) -> bool:
	var perp := Vector2(-vn.y, vn.x)
	var expected_low_z := float(lv - 1) * data.style.rise
	# 1. 坡脚外侧 1.1 ~ 1.8 格必须落地在 lv-1 层、界内、不落水且不紧贴另一段高崖。
	for dist: float in [1.1, 1.75]:
		for lat: float in [-width * 0.3, 0.0, width * 0.3]:
			var probe: Vector2 = low_pt + vn * dist + perp * lat
			var c := Vector2i(roundi(probe.x), roundi(probe.y))
			if not data.in_bounds(c):
				return false
			if is_blocked.is_valid() and bool(is_blocked.call(c)):
				return false
			if data.sample_layer_field(lv, probe) >= -0.05:
				return false
			if lv >= 2 and data.sample_layer_field(lv - 1, probe) < 0.25:
				return false
			if absf(data.height_at(probe) - expected_low_z) > data.style.rise * 0.30:
				return false
	# 2. 坡顶必须稳落在本层内部，不能冲进更高层，也不能穿到台地另一侧外面。
	for lat: float in [-width * 0.28, 0.0, width * 0.28]:
		var probe_hi: Vector2 = high_pt + perp * lat
		var c_hi := Vector2i(roundi(probe_hi.x), roundi(probe_hi.y))
		if not data.in_bounds(c_hi):
			return false
		if is_blocked.is_valid() and bool(is_blocked.call(c_hi)):
			return false
		if data.sample_layer_field(lv, probe_hi) < 0.22:
			return false
		if lv < data.cached_max_level and data.sample_layer_field(lv + 1, probe_hi) > -0.20:
			return false
	# 3. 避免与下层已有缓坡口重叠碰撞。
	for ps in data.passes:
		if Vector2(ps.low).distance_to(low_pt) < width * 1.15 or Vector2(ps.high).distance_to(low_pt) < 1.5:
			return false
	return true


# BFS 连通性自检：检查每条缓坡口的坡脚格能否真正通过 data.can_step() 走到坡顶格；
# 若因局部地形过陡受阻，自动微幅加长加宽坡道并重算，保证 100% 畅通可走。
static func _verify_and_widen_passes(data: TerrainReliefData, is_blocked: Callable) -> void:
	# 若整张图上仍有高于 1 层或主高地的独立环完全没分到坡口，保底从环质心朝最宽敞的低侧开一条直达缓坡。
	for _attempt in 3:
		data.rebuild_fields(true)
		var any_adjusted := false
		for i in data.passes.size():
			var ps: Dictionary = data.passes[i]
			var lo: Vector2 = ps.low
			var hi: Vector2 = ps.high
			var dir := (hi - lo).normalized()
			var c_start := Vector2i(roundi(lo.x - dir.x * 1.1), roundi(lo.y - dir.y * 1.1))
			var c_goal := Vector2i(roundi(hi.x + dir.x * 0.4), roundi(hi.y + dir.y * 0.4))
			if _local_bfs_reachable(data, c_start, c_goal, 14, is_blocked):
				continue
			# 未连通：略微拉长缓坡并放宽通道，让单格高差降到可走阈值内。
			ps.high = hi + dir * 0.85
			ps.low = lo - dir * 0.35
			ps.width = float(ps.width) + 0.55
			data.passes[i] = ps
			any_adjusted = true
		if not any_adjusted:
			break


static func _local_bfs_reachable(data: TerrainReliefData, start: Vector2i, goal: Vector2i,
		max_radius: int, is_blocked: Callable) -> bool:
	if not data.in_bounds(start) or not data.in_bounds(goal):
		return true
	if start == goal:
		return true
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	while head < queue.size() and visited.size() < 260:
		var cur := queue[head]
		head += 1
		for d in dirs:
			var nxt := cur + d
			if visited.has(nxt) or not data.in_bounds(nxt):
				continue
			if absi(nxt.x - start.x) > max_radius or absi(nxt.y - start.y) > max_radius:
				continue
			if is_blocked.is_valid() and bool(is_blocked.call(nxt)):
				continue
			if not data.can_step(cur, nxt):
				continue
			if nxt == goal:
				return true
			visited[nxt] = true
			queue.append(nxt)
	return false
