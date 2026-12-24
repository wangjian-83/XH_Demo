extends "res://Modules/TerrainRelief/demo/ReliefViewerBase.gd"
## 独立测试场景：参数驱动的随机大地图 + 多层随机有机高地(1~N层) 联合生成与实机寻路验证。
## 每次打开场景都会按 Inspector 中的参数因子实时重新随机生成（种子、水系、植被、高地数量/位置/轮廓/层数/样式微调全部动态随机），
## 也可填入 fixed_seed 复现任意一次随机结果，或按 [G] 随时原地重生成。

const MATH := preload("res://Modules/TerrainRelief/core/ReliefMath.gd")

@export_group("随机种子与地图尺寸")
## 为 true 且 fixed_seed < 0 时，每次运行场景自动生成全新随机种子。
@export var auto_random_on_start := true
## 设为 >= 0 可锁定复现某次随机结果；设为 -1 表示每次动态随机。
@export var fixed_seed := -1
## 随机大地图尺寸（格）。
@export var map_size := Vector2i(56, 56)

@export_group("高地数量与叠层因子")
## 每次随机生成的主高地数量范围 [最小, 最大]（完全随机分布于全图，无固定点位）。
@export var plateau_count_range := Vector2i(2, 4)
## 每块高地的叠层数范围 [最小层, 最大层]（如 1..3）。
@export var layers_range := Vector2i(1, 3)
## 当最大层 >= 2 时，保证每张图至少出现一块达到最大层数的主高地。
@export var guarantee_max_layer := true
## 单块主高地的随机半径范围（格）。
@export var radius_range := Vector2(5.6, 9.2)
## 每块主高地附带的卫星小岩台数量范围。
@export var satellites_range := Vector2i(0, 3)
## 每层独立台地的自然缓坡口数量范围。
@export var passes_per_layer_range := Vector2i(1, 2)
## 多层叠台之间的最小安全台肩宽度（格）。
@export var min_terrace_margin := 2
## 不同高地之间的最小间距（格）。
@export var min_plateau_gap := 4

@export_group("样式与生态地形因子")
## 为 true 时每次随机挑选生态样式预设，并叠加连续有机微调（崖高/坡度/扭曲/石色）。
@export var random_style_each_run := true
@export_enum("moss_stone", "canyon_ochre", "highland_jade", "volcanic_basalt") var default_style := "moss_stone"
## 样式连续随机变化幅度（0 = 严格按预设，1 = 大幅变化崖高、坡度、扭曲和石色）。
@export_range(0.0, 1.0, 0.05) var style_variation := 0.35
## 地图生成水系（曲河/湖湾/双池）的概率。
@export_range(0.0, 1.0, 0.05) var water_feature_chance := 0.85
## 林地与碎岩地表覆盖密度因子。
@export_range(0.0, 1.0, 0.05) var forest_density := 0.45
## 树木/灌木/岩石物件摆放密度因子。
@export_range(0.0, 1.0, 0.05) var prop_density := 0.65

const HUD_HELP := """左键 点击任意平地或 1~N 层台顶让角色沿缓坡走上去     滚轮 缩放     中键拖动 / WASD 平移
[G] 按参数重新随机整张图   [V] 切换崖壁样式   [0] 全图总览   [1~4] 飞到各高地   [F] 回到角色
[空格] 显示格线与绿色缓坡方向   [H] 收起面板"""

var help_panel: PanelContainer
var info_label: Label
var status_label: Label

var current_seed := -1
var style_index := 0
var plateau_foci: Array[Vector2i] = []
var summit_cell := Vector2i(-1, -1)
var gen_elapsed_ms := 0
var summit_reachable := false
var active_plateau_count := 0

# 命令行截图参数
var cli_seed := -1
var cli_style := ""
var cli_shot := ""
var cli_tour := ""
var cli_hide_ui := false
var cli_wait := 16


func _ready() -> void:
	var sz := Vector2i(maxi(map_size.x, 24), maxi(map_size.y, 24))
	map_size = sz
	get_window().title = "随机地图 + 多层高地联调测试（%dx%d）" % [map_size.x, map_size.y]
	_parse_cli_args()
	_build_base_scene(map_size, 102.0)
	_build_hud()
	var init_seed := -1
	if cli_seed >= 0:
		init_seed = cli_seed
	elif fixed_seed >= 0:
		init_seed = fixed_seed
	elif not auto_random_on_start:
		init_seed = 2026
	_generate_random_world(init_seed, cli_style)
	if cli_shot != "":
		_run_cli_shot()
	elif cli_tour != "":
		_run_cli_tour()


func _build_hud() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)

	help_panel = PanelContainer.new()
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = Color(0.07, 0.06, 0.045, 0.86)
	box_style.set_corner_radius_all(6)
	box_style.content_margin_left = 12.0
	box_style.content_margin_right = 12.0
	box_style.content_margin_top = 8.0
	box_style.content_margin_bottom = 8.0
	help_panel.add_theme_stylebox_override("panel", box_style)
	help_panel.position = Vector2(12.0, 12.0)
	ui.add_child(help_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	help_panel.add_child(vbox)
	vbox.add_child(_make_label("参数化随机大地图 + 多层有机高地 · 独立联调测试", 19, Color(1.0, 0.93, 0.70)))
	vbox.add_child(_make_label(HUD_HELP, 14, Color(0.93, 0.91, 0.85)))
	info_label = _make_label("", 15, Color(0.80, 0.96, 0.78))
	vbox.add_child(info_label)
	status_label = _make_label("", 14, Color(0.96, 0.92, 0.80))
	vbox.add_child(status_label)
	help_panel.visible = not cli_hide_ui


## 核心测试流程：按场景导出参数实时随机生成地表 -> 自由随机位置与多层有机高地 -> 语义分区点缀 -> 寻路校验。
func _generate_random_world(seed_v := -1, style_override := "") -> void:
	var t0 := Time.get_ticks_msec()
	_clear_objects()
	_clear_signs()
	terrain.fill(T_GRASS)
	walk_path.clear()
	plateau_foci.clear()
	summit_cell = Vector2i(-1, -1)
	active_plateau_count = 0

	var rng := RandomNumberGenerator.new()
	if seed_v < 0:
		rng.randomize()
		# 始终生成正整数种子，避免 64 位有符号负值传入子生成器被误判为“未指定种子”。
		current_seed = rng.randi_range(1, 2147483646)
	else:
		current_seed = seed_v
	rng.seed = current_seed

	# 1. 动态随机生成大地图基础地表：随机水系形态（曲河/湖湾/双池/干地）+ 多频噪声林地/碎岩斑块。
	_paint_random_ground(rng)

	# 2. 按参数因子构造随机样式（预设随机 + 连续有机微调）与高地生成配置（不限定任何固定中心坐标）。
	var presets := STYLE_CLS.preset_names()
	var st_id := style_override
	if st_id == "":
		if random_style_each_run:
			style_index = rng.randi_range(0, presets.size() - 1)
			st_id = presets[style_index]
		else:
			st_id = default_style
			style_index = maxi(presets.find(st_id), 0)
	else:
		style_index = maxi(presets.find(st_id), 0)
	var style_obj: TerrainReliefStyle = STYLE_CLS.preset(st_id)
	if style_override == "" and style_variation > 0.001:
		style_obj.apply_random_variation(rng, style_variation)

	var p_lo := maxi(mini(plateau_count_range.x, plateau_count_range.y), 1)
	var p_hi := maxi(maxi(plateau_count_range.x, plateau_count_range.y), 1)
	var want_count := rng.randi_range(p_lo, p_hi)
	var lv_lo := maxi(mini(layers_range.x, layers_range.y), 1)
	var lv_hi := maxi(maxi(layers_range.x, layers_range.y), 1)

	var forbidden := func(c: Vector2i) -> bool:
		return get_terrain(c) == T_WATER
	var blocked := func(c: Vector2i) -> bool:
		return BLOCKING_TERRAIN.has(get_terrain(c))

	var cfg := {
		"seed": current_seed,
		"style": style_obj,
		"tile_size": TILE,
		"plateau_count": want_count,
		"radius_range": radius_range,
		"layers_range": Vector2i(lv_lo, lv_hi),
		"ensure_max_layer": guarantee_max_layer and lv_hi >= 2,
		"satellites": satellites_range,
		"passes_per_layer": passes_per_layer_range,
		"pass_width": rng.randf_range(2.3, 2.8),
		"pass_taper": rng.randf_range(2.4, 3.0),
		"pass_length": rng.randf_range(3.6, 4.2),
		"min_terrace_margin": maxi(min_terrace_margin, 1),
		"min_plateau_gap": maxi(min_plateau_gap, 2),
	}
	var data: TerrainReliefData = GENERATOR.generate(map_size, cfg, {
		"is_forbidden": forbidden,
		"is_blocked": blocked,
	})
	relief.load_data(data)

	# 3. 动态发现所有随机生成的高地簇（不再依赖预设坐标数组）。
	var clusters: Array[Dictionary] = data.find_plateau_clusters(5)
	active_plateau_count = clusters.size()
	var max_lv: int = data.max_level()
	if not clusters.is_empty():
		summit_cell = Vector2i(clusters[0].summit)

	# 4. 语义分区自动装饰：缓坡铺土路、台顶古石地标与树林、崖脚安全草石、平地散树。
	var foot_cap := roundi(42.0 * clampf(prop_density, 0.1, 1.5))
	var top_cap := roundi(64.0 * clampf(prop_density, 0.1, 1.5))
	var zones: Dictionary = _decorate_from_zones(rng, blocked, foot_cap, top_cap)
	var zone_map: PackedByteArray = zones.zone_map

	# 保证最高层顶点格不摆阻挡物件，并铺一小块古青石地标。
	if summit_cell.x >= 0:
		if occupied.has(summit_cell):
			_remove_object(summit_cell)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := summit_cell + Vector2i(dx, dy)
				if relief.in_bounds(q) and data.get_level(q) == max_lv and zone_map[q.y * map_size.x + q.x] == data.ZONE_PLATEAU_TOP:
					_set_terrain(q, T_COBBLE, false)

	# 平地空旷区按 prop_density 散落树木与灌木（自动避开缓坡口）。
	var plain_placed: Array[Vector2i] = []
	var plain_cap := roundi(48.0 * clampf(prop_density, 0.1, 1.5))
	var plain_pool := ["treeGreen", "treePineLarge", "treePink", "treeYellow", "treeWillow", "bushClump"]
	for _try in plain_cap * 5:
		if plain_placed.size() >= plain_cap:
			break
		var c := Vector2i(rng.randi_range(3, map_size.x - 4), rng.randi_range(3, map_size.y - 4))
		if zone_map[c.y * map_size.x + c.x] != data.ZONE_FLAT_LOW:
			continue
		if get_terrain(c) == T_WATER or _near_any(c, plain_placed, 3.6) or _near_pass_mouth(c, 2.6):
			continue
		_add_object(c, plain_pool[rng.randi_range(0, plain_pool.size() - 1)], false)
		plain_placed.append(c)

	# 物件全部摆完后，再用单次反向 BFS 挑选安全、开阔且与最高层连通的出生点。
	var spawn := _pick_spawn_cell(data, zone_map, rng)
	var test_path: Array[Vector2i] = []
	if summit_cell.x >= 0:
		test_path = _find_path(spawn, summit_cell)
		# 若高地地形本身连通但某棵随机装饰树恰好堵住窄台肩通道，自动清掉挡路的那棵装饰树。
		if test_path.is_empty():
			var cleared := _clear_blocking_props_along_terrain_path(spawn, summit_cell)
			if cleared:
				spawn = _pick_spawn_cell(data, zone_map, rng)
				test_path = _find_path(spawn, summit_cell)

	# 从出生点铺一条小土路通向最近的 1 层缓坡口。
	if not data.passes.is_empty():
		var best_lo := Vector2(data.passes[0].low)
		var best_d := 1e9
		for ps in data.passes:
			if int(ps.level) != 1:
				continue
			var d := Vector2(spawn).distance_to(Vector2(ps.low))
			if d < best_d:
				best_d = d
				best_lo = Vector2(ps.low)
		if best_d < 22.0:
			var steps := maxi(ceili(best_d * 1.5), 4)
			for k in steps + 1:
				var pt := Vector2(spawn).lerp(best_lo, float(k) / float(steps))
				var rc := Vector2i(roundi(pt.x), roundi(pt.y))
				if relief.in_bounds(rc) and get_terrain(rc) != T_WATER:
					_set_terrain(rc, T_DIRT, false)

	_rebuild_type_image()

	# 给每块随机生成的主高地挂地名牌并登记镜头快捷聚焦点（[1]~[4]）。
	for idx in clusters.size():
		var cl: Dictionary = clusters[idx]
		var focus_c := Vector2i(cl.summit)
		plateau_foci.append(focus_c)
		if idx < 6:
			_add_sign("高地 #%d（%d 层）" % [idx + 1, int(cl.max_level)], focus_c, 210.0)

	# 摆放角色并汇总最终 BFS 可达结果。
	walker_pos = Vector2(spawn)
	walker_cell = spawn
	reach_valid = false
	_refresh_walker()
	_resort()

	summit_reachable = not test_path.is_empty()
	gen_elapsed_ms = Time.get_ticks_msec() - t0

	# 镜头默认对准最高层主高地，兼顾周边平地与缓坡口。
	var focus := plateau_foci[0] if not plateau_foci.is_empty() else spawn
	_focus_cell(focus, 0.36)
	_update_hud()
	print("RandomMapPlateauTest: seed=%d style=%s plateaus=%d max_lv=%d passes=%d gen=%dms summit_reachable=%s path_steps=%d" % [
		current_seed, data.style.id, active_plateau_count, max_lv, data.passes.size(), gen_elapsed_ms,
		str(summit_reachable), test_path.size()
	])


## 动态随机绘制基础地表（水系形态、走向、湖湾位置与森林/碎岩噪声每次均不同）。
func _paint_random_ground(rng: RandomNumberGenerator) -> void:
	var has_water := rng.randf() < water_feature_chance
	var water_mode := rng.randi_range(0, 2) if has_water else -1 # 0: 弯河+浅滩, 1: 湖湾, 2: 双池+溪段
	var stream_vertical := rng.randf() < 0.5
	var stream_pos := rng.randf_range(0.18, 0.82) * float(map_size.x if stream_vertical else map_size.y)
	var stream_phase := rng.randf_range(0.0, TAU)
	var stream_freq := rng.randf_range(0.10, 0.18)
	var stream_amp := rng.randf_range(2.6, 5.2)
	var stream_w := rng.randf_range(1.4, 2.1)
	var ford_t := rng.randf_range(0.28, 0.72) # 留出宽阔涉水浅滩，保证河流不会把地图截成两半无法通行

	var ponds: Array = []
	if water_mode == 1:
		ponds.append([
			Vector2(rng.randf_range(8.0, float(map_size.x) - 9.0), rng.randf_range(8.0, float(map_size.y) - 9.0)),
			rng.randf_range(3.6, 5.4),
		])
	elif water_mode == 2:
		for _i in 2:
			ponds.append([
				Vector2(rng.randf_range(7.0, float(map_size.x) - 8.0), rng.randf_range(7.0, float(map_size.y) - 8.0)),
				rng.randf_range(2.8, 4.2),
			])

	var n_seed_f := float(rng.randi_range(1, 997)) * 0.17
	var n_seed_r := float(rng.randi_range(1, 997)) * 0.23
	var n_off := Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0))
	var forest_th := lerpf(0.66, 0.18, clampf(forest_density, 0.0, 1.0))
	var rock_th := lerpf(-0.78, -0.44, clampf(forest_density, 0.0, 1.0))

	for y in map_size.y:
		for x in map_size.x:
			var c := Vector2i(x, y)
			var p := Vector2(float(x), float(y))
			var is_water := false
			if water_mode == 0:
				var axis_u := float(y if stream_vertical else x)
				var axis_v := float(x if stream_vertical else y)
				var span := float(map_size.y if stream_vertical else map_size.x)
				var u_norm := axis_u / maxf(span, 1.0)
				if absf(u_norm - ford_t) > 0.10 and u_norm > 0.05 and u_norm < 0.92:
					var center_v := stream_pos + sin(axis_u * stream_freq + stream_phase) * stream_amp
					if absf(axis_v - center_v) < stream_w:
						is_water = true
			for pond in ponds:
				var pc: Vector2 = pond[0]
				var pr: float = float(pond[1])
				var wobble := MATH.noise2(p.x * 0.28 + n_off.x, p.y * 0.28 + n_off.y, n_seed_f) * 1.4
				if p.distance_to(pc) < pr + wobble:
					is_water = true
					break
			if is_water:
				_set_terrain(c, T_WATER, false)
				continue
			var n_for := MATH.noise2((p.x + n_off.x) * 0.12, (p.y + n_off.y) * 0.12, n_seed_f)
			var n_rock := MATH.noise2((p.x - n_off.y) * 0.15, (p.y + n_off.x) * 0.15, n_seed_r)
			if n_for > forest_th:
				_set_terrain(c, T_FOREST, false)
			elif n_rock < rock_th:
				_set_terrain(c, T_ROCK, false)


## 用单次反向 BFS 从最高层顶点往下找出所有连通平地格，快速挑选安全、开阔、距 1 层缓坡口适中的出生点（耗时 <5ms）。
func _pick_spawn_cell(data: TerrainReliefData, zone_map: PackedByteArray, rng: RandomNumberGenerator) -> Vector2i:
	var target_lo := Vector2(map_size) * 0.5
	var best_d_summit := 1e9
	for ps in data.passes:
		if int(ps.level) != 1:
			continue
		var lo := Vector2(ps.low)
		var d := lo.distance_to(Vector2(summit_cell)) if summit_cell.x >= 0 else 0.0
		if d < best_d_summit:
			best_d_summit = d
			target_lo = lo

	var reachable_flats: Array[Vector2i] = []
	if summit_cell.x >= 0:
		var visited := {summit_cell: true}
		var queue: Array[Vector2i] = [summit_cell]
		var head := 0
		while head < queue.size() and visited.size() < MAX_REACH:
			var cur := queue[head]
			head += 1
			if data.get_level(cur) == 0 and zone_map[cur.y * map_size.x + cur.x] == data.ZONE_FLAT_LOW and not _is_blocked(cur):
				reachable_flats.append(cur)
				if reachable_flats.size() >= 180:
					break
			for n in _neighbors(cur):
				if visited.has(n) or _is_blocked(n):
					continue
				if _step_ok(cur, n):
					visited[n] = true
					queue.append(n)

	if not reachable_flats.is_empty():
		var best_cell := reachable_flats[0]
		var best_score := -1e9
		for c in reachable_flats:
			var sc := -absf(Vector2(c).distance_to(target_lo) - 5.5) + rng.randf_range(-0.35, 0.35)
			if sc > best_score:
				best_score = sc
				best_cell = c
		return best_cell

	# 兜底：若该高地本身暂时隔离，仍挑一个最近的安全平地格。
	var fallback := Vector2i(map_size.x / 2, map_size.y / 2)
	for _try in 80:
		var c := Vector2i(rng.randi_range(4, map_size.x - 5), rng.randi_range(4, map_size.y - 5))
		if zone_map[c.y * map_size.x + c.x] == data.ZONE_FLAT_LOW and not _is_blocked(c) and data.get_level(c) == 0:
			fallback = c
			break
	return fallback


## 若地形本身连通但窄台肩被装饰树堵住，沿忽略物件的纯地形最短路清掉挡路物件。
func _clear_blocking_props_along_terrain_path(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	var prev := {from_cell: from_cell}
	var queue: Array[Vector2i] = [from_cell]
	var head := 0
	while head < queue.size() and prev.size() < MAX_REACH:
		var cur := queue[head]
		head += 1
		for n in _neighbors(cur):
			if prev.has(n) or not relief.in_bounds(n):
				continue
			if BLOCKING_TERRAIN.has(get_terrain(n)):
				continue
			if not relief.can_step(cur, n):
				continue
			prev[n] = cur
			if n == to_cell:
				head = queue.size()
				break
			queue.append(n)
	if not prev.has(to_cell):
		return false
	var removed := false
	var c := to_cell
	while c != from_cell:
		if occupied.has(c):
			_remove_object(c)
			removed = true
		c = prev[c]
	return removed


func _update_hud() -> void:
	if info_label == null:
		return
	var reach_tag := "可达（已校验）" if summit_reachable else "部分隔离"
	info_label.text = "地图 %dx%d | 种子 %d | 样式 %s | 高地 %d 块 | 最高 %d 层 | 缓坡口 %d 个 | 生成 %d ms | 最高层 %s" % [
		map_size.x, map_size.y, current_seed, relief.style.display_name, active_plateau_count,
		relief.max_level(), relief.passes().size(), gen_elapsed_ms, reach_tag
	]


func _process(delta: float) -> void:
	_pan_camera_step(delta)
	_update_walk(delta)
	var next_hover := _world_to_cell(get_global_mouse_position())
	if next_hover != hover_cell:
		hover_cell = next_hover
		_update_cursor()
	if status_label != null:
		if Time.get_ticks_msec() < flash_until:
			status_label.text = flash_text
		elif relief.in_bounds(hover_cell):
			var lv: int = relief.get_level(hover_cell)
			var h: float = relief.height_at(Vector2(hover_cell))
			status_label.text = "鼠标格 (%d,%d)  层级 %d  高度 %.0fpx  地表 %s" % [
				hover_cell.x, hover_cell.y, lv, h, TERRAIN_NAMES[get_terrain(hover_cell)]
			]
		else:
			status_label.text = ""


func _update_cursor() -> void:
	if not relief.in_bounds(hover_cell):
		cursor_fill.polygon = PackedVector2Array()
		cursor_line.points = PackedVector2Array()
		return
	var x := float(hover_cell.x)
	var y := float(hover_cell.y)
	var pts := PackedVector2Array([
		relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
		relief.surface_pos(Vector2(x + 0.5, y - 0.5)),
		relief.surface_pos(Vector2(x + 0.5, y + 0.5)),
		relief.surface_pos(Vector2(x - 0.5, y + 0.5)),
	])
	cursor_fill.polygon = pts
	cursor_fill.color = Color(0.55, 0.95, 0.65, 0.22)
	cursor_line.points = pts
	cursor_line.default_color = Color(0.75, 1.0, 0.80, 0.85)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode if event.keycode != 0 else event.physical_keycode
		match code:
			KEY_G:
				_generate_random_world(-1)
			KEY_V:
				var presets := STYLE_CLS.preset_names()
				style_index = (style_index + 1) % presets.size()
				relief.apply_style(presets[style_index])
				_refresh_walker()
				_resort()
				_update_hud()
				_flash("切换样式：%s" % relief.style.display_name)
			KEY_0:
				_focus_cell(map_size / 2, 0.26)
			KEY_1:
				if plateau_foci.size() >= 1:
					_focus_cell(plateau_foci[0], 0.55)
			KEY_2:
				if plateau_foci.size() >= 2:
					_focus_cell(plateau_foci[1], 0.55)
			KEY_3:
				if plateau_foci.size() >= 3:
					_focus_cell(plateau_foci[2], 0.55)
			KEY_4:
				if plateau_foci.size() >= 4:
					_focus_cell(plateau_foci[3], 0.55)
			KEY_F:
				_focus_cell(walker_cell, maxf(camera.zoom.x, 0.55))
			KEY_SPACE:
				debug_on = not debug_on
				debug_layer.visible = debug_on
				debug_layer.queue_redraw()
			KEY_H:
				help_panel.visible = not help_panel.visible
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_by(1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_by(1.0 / 1.12)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_order_walk(hover_cell)
	elif event is InputEventMouseMotion and panning:
		camera.position -= event.relative / camera.zoom.x


#
# 命令行自动截图验证
#
func _parse_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			cli_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--style="):
			cli_style = arg.trim_prefix("--style=")
		elif arg.begins_with("--shot="):
			cli_shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--tour="):
			cli_tour = arg.trim_prefix("--tour=")
		elif arg == "--no-ui":
			cli_hide_ui = true
		elif arg.begins_with("--wait="):
			cli_wait = maxi(2, int(arg.trim_prefix("--wait=")))


func _run_cli_shot() -> void:
	for _i in cli_wait:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(cli_shot)
	print("saved ", cli_shot)
	get_tree().quit()


func _run_cli_tour() -> void:
	await get_tree().process_frame
	var views: Array = [["overview", map_size / 2, 0.28]]
	for i in mini(plateau_foci.size(), 3):
		views.append(["plateau%d" % (i + 1), plateau_foci[i], 0.56])
	if summit_cell.x >= 0:
		views.append(["summit", summit_cell, 0.78])
	for v in views:
		_focus_cell(v[1], float(v[2]))
		for _i in cli_wait:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var out_path := "%s_%s.png" % [cli_tour, String(v[0])]
		get_viewport().get_texture().get_image().save_png(out_path)
		print("saved ", out_path)
	get_tree().quit()
