extends "res://Modules/TerrainRelief/demo/ReliefViewerBase.gd"
## TerrainRelief 的交互编辑与演示场景（继承公共基类 TerrainReliefViewerBase，复用地面/物件/Y排序/寻路/镜头）。
## 左上角带一套刷子，能直接刷高度、石阶、山坡、地表和物件，也可按 [G]/[M] 随机生成单/多层有机高地、[V] 换样式。
## 调试时可以加 --shot 截图，--tour 批量取景，--debug 看格子和层级，也可以把界面藏起来。

# 演示地图格数.
const MAP_SIZE := Vector2i(30, 30)
# 存档文件路径.
const SAVE_PATH := "user://terrain_relief_demo.json"
# 刷子能刷的地表(Tab 轮换)
const BRUSH_TERRAIN: Array[int] = [T_GRASS, T_DIRT, T_FOREST, T_WATER, T_ROCK, T_PATH, T_COBBLE, T_STAIR, T_SLAB, T_RUIN]
# 物件切换顺序.
const PROP_ORDER: PackedStringArray = [
	"treeGreen", "treePineLarge", "treePink", "treeYellow", "bushClump", "rockFormation", "rocksA",
]

# 观察工具.
const TOOL_LOOK := 0
# 抬升工具.
const TOOL_RAISE := 1
# 石阶工具.
const TOOL_STAIR := 2
# 山坡工具.
const TOOL_SLOPE := 3
# 地表工具.
const TOOL_TERRAIN := 4
# 物件工具.
const TOOL_PROP := 5
# 工具编号对应的名称.
const TOOL_NAMES: PackedStringArray = ["观察", "抬升", "石阶", "山坡", "地表", "物件"]
# 各工具的操作提示.
const TOOL_HINTS: PackedStringArray = [
	"点地面走过去（石阶，山坡能上；崖壁走不过去）",
	"左键 抬高一层 / 右键 降低一层（可以按住拖）",
	"左键 把这格铺成石阶（两侧邻格要正好差一层）/ 右键 抹平",
	"左键 把这格铺成山坡（两侧邻格要正好差一层）/ 右键 抹平",
	"左键 刷成当前地表 / 右键 还原成草地；Tab 换地表",
	"左键 放置当前物件 / 右键 移走；Tab 换物件",
]

# 界面帮助文本.
const HELP_TEXT := """[Q] 观察   [1] 抬升   [2] 石阶   [3] 山坡   [4] 地表   [5] 物件      [H] 收起说明
滚轮 缩放    中键拖动 / WASD / 方向键 平移    [F] 镜头回到角色    [空格] 显示格子和层级
[R] 重置示例   [G] 随机生成单/多层高地   [M] 随机多层叠台   [V] 换崖壁样式   [T] 切换轮廓模式   [Ctrl+S/L] 存读"""

# 坡道码 到 高边在哪一侧(和 TerrainRelief.HIGH SIDE 一致, 画调试线用)
const HIGH_SIDE: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]

# --tour 批量截图时依次取的镜头 , 每项是名字 , 格坐标和缩放 .
const TOUR: Array = [
	["overview", 15, 14, 0.48],
	["pass", 13, 15, 0.92],
	["cliff", 19, 15, 1.0],
	["water", 9, 16, 1.0],
	["back", 15, 8, 0.85],
]

# 帮助面板与交互刷状态(其余场景/角色/排序字段由基类 TerrainReliefViewerBase 提供).
var help_panel: PanelContainer
var help_label: Label
var tool_label: Label
var status_label: Label

var terrain_brush := T_DIRT
var prop_index := 0
var tool := TOOL_LOOK
var last_paint := Vector2i(-1, -1)

# 启动参数
var shot_path := ""
var tour_prefix := ""
var shot_wait := 20
var hide_ui := false
var start_cell := Vector2i(15, 11)
var start_zoom := 0.5
var style_index := 0
var cli_gen_seed := -1
var cli_gen_layers := 0
var cli_gen_style := ""
var cli_gen_count := 1


# 场景就绪后解析参数, 搭场景并跑演示流程.
func _ready() -> void:
	get_window().title = "TerrainRelief 地形起伏演示"
	_parse_args()
	_build_base_scene(MAP_SIZE, 102.0)
	if cli_gen_seed >= 0 or cli_gen_layers > 0:
		_generate_random_plateau(cli_gen_seed, maxi(cli_gen_layers, 1), cli_gen_count, cli_gen_style)
	else:
		_reset_showcase()
	_build_ui()
	_focus_cell(start_cell, start_zoom)
	if shot_path != "":
		_take_shot()
	elif tour_prefix != "":
		_take_tour()


# 构建左上角帮助和状态界面.
func _build_ui() -> void:
	# 界面画布层.
	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)

	help_panel = PanelContainer.new()
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 帮助面板圆角样式.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.045, 0.86)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	# 边距和停靠位置.
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	help_panel.add_theme_stylebox_override("panel", style)
	help_panel.position = Vector2(12.0, 12.0)
	ui.add_child(help_panel)
	# 帮助面板纵向排列容器.
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	help_panel.add_child(box)
	# 面板标题标签.
	var title := _make_label("地形起伏模块 · 演示", 19, Color(1.0, 0.93, 0.70))
	box.add_child(title)
	help_label = _make_label(HELP_TEXT, 14, Color(0.94, 0.92, 0.86))
	box.add_child(help_label)
	tool_label = _make_label("", 16, Color(0.80, 0.95, 0.78))
	box.add_child(tool_label)
	status_label = _make_label("", 14, Color(0.94, 0.92, 0.86))
	box.add_child(status_label)

	help_panel.visible = not hide_ui


#
# 示例地形 -- 按两张参考图风格构建: 平地上自然抬起的一层有机手绘高地,
# 蜿蜒半岛与岩湾(无方方正正的错层块), 两侧崖壁平滑收矮过渡出的自然缓坡口,
# 临水悬崖湾, 周围几处零散小岩台, 以及崖脚/坡口的草丛与岩块过渡.
#
func _reset_showcase() -> void:
	_clear_objects()
	for s in signs:
		if is_instance_valid(s[0]):
			s[0].queue_free()
	signs.clear()
	relief.organic_contours = true
	relief.clear()
	terrain.fill(T_GRASS)
	walk_path.clear()

	# ---- ① 主体一层高地 -- 蜿蜒自然轮廓(参考图 1 的弧形大断崖 + 参考图 2 的不规则岩半岛与缓坡过渡) ----
	for y in range(4, 20):
		for x in range(4, 26):
			var p := Vector2(float(x), float(y))
			# 主台腹地
			var in_main := Vector2((p.x - 15.2) / 6.5, (p.y - 10.6) / 4.4).length() <= 1.0
			# 东南向探出的饱满大岩岬(正对镜头形成大幅完整崖壁, 展示手绘纵裂岩面与波浪草沿)
			var in_cape := Vector2((p.x - 19.6) / 3.9, (p.y - 14.5) / 2.9).length() <= 1.0
			# 西南临水岩台(崖壁直落水湾, 模拟参考图 1)
			var in_water_ledge := Vector2((p.x - 9.0) / 3.3, (p.y - 13.6) / 2.4).length() <= 1.0
			# 北侧延伸的不规则山脊与西角小突刺
			var in_north := Vector2((p.x - 12.0) / 3.0, (p.y - 6.2) / 2.2).length() <= 1.0
			var in_east_arm := Vector2((p.x - 22.0) / 2.5, (p.y - 10.2) / 1.9).length() <= 1.0
			# 东侧内凹岩湾, 让轮廓更有起伏变化(告别椭圆形)
			var in_east_bay := Vector2((p.x - 23.6) / 1.8, (p.y - 12.8) / 1.5).length() <= 1.0
			if (in_main or in_cape or in_water_ledge or in_north or in_east_arm) and not in_east_bay:
				relief.set_level(Vector2i(x, y), 1)

	# ---- ② 周围不规则小高地 / 岩丘(参考图 2 周围散布的小台地, 刻意做成弯月/长条而非圆椭圆) ----
	for y in range(20, 26):
		for x in range(16, 25):
			var p := Vector2(float(x), float(y))
			var a := Vector2((p.x - 19.4) / 2.7, (p.y - 22.6) / 1.4).length() <= 1.0
			var b := Vector2((p.x - 21.8) / 2.2, (p.y - 21.4) / 1.3).length() <= 1.0
			var cut := Vector2((p.x - 21.6) / 1.4, (p.y - 23.8) / 1.1).length() <= 1.0
			if (a or b) and not cut:
				relief.set_level(Vector2i(x, y), 1)
	for y in range(4, 10):
		for x in range(3, 9):
			var p := Vector2(float(x), float(y))
			var a := Vector2((p.x - 5.4) / 2.3, (p.y - 6.8) / 1.3).length() <= 1.0
			var b := Vector2((p.x - 4.4) / 1.4, (p.y - 8.0) / 1.3).length() <= 1.0
			if a or b:
				relief.set_level(Vector2i(x, y), 1)

	# ---- ③ 自然缓坡过渡口(参考图 2 白圈: 崖壁顺着坡口两翼从完整崖高平滑收矮到 0, 无断崖切口) ----
	# 主坡口: 坡脚正好落在高地外沿(13.4, 15.3), 两翼各 2.8 格渐变收矮至 0 融入平地, 顺着小路平缓升到(14.2, 11.4)
	relief.add_pass(Vector2(13.4, 15.3), Vector2(14.2, 11.4), 2.2, 2.8, 1)

	# ---- 地表: 临崖水湾(严格落在高地之外的崖脚, 模拟参考图 1)、柔和泥土小径、青石与林地 ----
	for y in range(15, 25):
		for x in range(3, 11):
			var c := Vector2i(x, y)
			if relief.get_level(c) > 0:
				continue
			var d := Vector2((float(x) - 6.8) * 0.90, (float(y) - 19.4) * 0.85).length()
			if d < 3.3:
				_set_terrain(c, T_WATER, false)
	# 用自然错落的泥土(T_DIRT)铺出柔和盘山小径.
	var trail_pts: Array[Vector2] = [
		Vector2(11.4, 23.5), Vector2(12.4, 21.5), Vector2(13.0, 19.5), Vector2(13.2, 17.5),
		Vector2(13.6, 15.6), Vector2(14.2, 13.8), Vector2(15.2, 12.4), Vector2(16.8, 11.8),
	]
	for y in range(10, 25):
		for x in range(10, 19):
			var p := Vector2(float(x), float(y))
			var best := 99.0
			for tp in trail_pts:
				best = minf(best, p.distance_to(tp))
			if best <= 0.85 and get_terrain(Vector2i(x, y)) != T_WATER:
				_set_terrain(Vector2i(x, y), T_DIRT, false)
	# 高地中央一片青石微迹与林地绿荫.
	for y in range(9, 12):
		for x in range(16, 19):
			_set_terrain(Vector2i(x, y), T_COBBLE, false)
	for y in range(18, 26):
		for x in range(19, 27):
			if Vector2(x - 23, y - 22).length() < 3.4 and (x * 7 + y * 13) % 4 != 0:
				_set_terrain(Vector2i(x, y), T_FOREST, false)
	_rebuild_type_image()

	# 先重建一次标量场与地形高度, 再摆放草木岩块使位置与高度 100% 精确贴合.
	relief.rebuild()

	# ---- 物件: 崖脚碎岩与灌木过渡(参考图 1/2)、高地林木、以及前后遮挡参照物 ----
	var props := [
		# 临水崖脚与水岸灌木石块(参考图 1, 避开池塘中心与陡崖切缝)
		["bushClump", 10, 17], ["bushClump", 8, 17], ["rocksA", 11, 17],
		["treeWillow", 4, 18], ["treePink", 11, 21],
		# 正面大弧面崖脚的灌木、乱石与树(严格在外张岩脚外侧, 绝不穿插崖壁)
		["bushClump", 17, 19], ["rocksA", 19, 19], ["bushClump", 21, 19],
		["rockFormation", 23, 18], ["treeGreen", 18, 20], ["treeYellow", 16, 19],
		# 主缓坡口两侧的点缀石块与灌木(参考图 2 坡口旁散落岩块)
		["rocksA", 11, 19], ["bushClump", 15, 17],
		# 主高地台顶上的树林与景致(测试台顶物件在崖壁与草沿之上)
		["treePineLarge", 16, 8], ["treeGreen", 18, 8], ["treePink", 19, 10],
		["treeYellow", 21, 14], ["treeGreen", 19, 14], ["bushClump", 18, 15],
		["treePineLarge", 9, 12], ["treeGreen", 8, 13], ["bushClump", 7, 14],
		["treePink", 12, 8], ["rocksA", 14, 9], ["bushClump", 15, 10],
		["bushClump", 21, 15], ["rocksA", 22, 10],
		# 高地背面平地的树(测试高地背面遮挡后方物件)
		["treePineLarge", 14, 5], ["treeYellow", 18, 5], ["treeGreen", 21, 6],
		# 卫星小高地及周边
		["treePineLarge", 20, 22], ["bushClump", 22, 22], ["rocksA", 17, 24],
		["treeGreen", 23, 24], ["treePink", 5, 6], ["bushClump", 6, 9],
		["rocksA", 24, 13], ["treeGreen", 25, 18],
	]
	for entry in props:
		_add_object(Vector2i(entry[1], entry[2]), String(entry[0]), false)

	_add_sign("自然缓坡过渡口", Vector2i(13, 15), 145.0)
	_add_sign("一层有机高地", Vector2i(17, 11), 220.0)
	_add_sign("临水崖湾", Vector2i(9, 14), 185.0)

	walker_pos = Vector2(13.0, 18.0)
	walker_cell = Vector2i(13, 18)
	reach_valid = false
	_refresh_walker()
	_resort()
	_flash("已重置成有机高地示例（点击高地可沿缓坡走上去）")


# 调用封装好的 TerrainPlateauGenerator 按任意随机参数生成高地、自动开缓坡口、并按语义分区自动铺路与点缀草石树林.
func _generate_random_plateau(seed_v := -1, max_layers := 2, count := 1, style_override := "") -> void:
	_clear_objects()
	for s in signs:
		if is_instance_valid(s[0]):
			s[0].queue_free()
	signs.clear()
	terrain.fill(T_GRASS)
	walk_path.clear()

	# 先铺一小片随机水塘，测试生成器自动避让水面且缓坡口绝不通入水里.
	var rng := RandomNumberGenerator.new()
	if seed_v < 0:
		rng.randomize()
		seed_v = int(rng.seed)
	else:
		rng.seed = seed_v
	var pond_c := Vector2(rng.randf_range(4.5, 8.5), rng.randf_range(17.5, 22.5))
	for y in range(14, 26):
		for x in range(2, 12):
			if Vector2(float(x), float(y)).distance_to(pond_c) < 2.8:
				_set_terrain(Vector2i(x, y), T_WATER, false)

	var presets := STYLE_CLS.preset_names()
	var st_id := style_override if style_override != "" else presets[style_index % presets.size()]
	var cfg := {
		"seed": seed_v,
		"style": st_id,
		"tile_size": TILE,
		"plateau_count": count,
		"radius_range": Vector2(5.2, 6.8) if max_layers <= 1 else Vector2(6.4, 7.8),
		"layers_range": Vector2i(max_layers, max_layers),
		"satellites": 2 if count == 1 else 1,
		"passes_per_layer": 1,
		"pass_width": 2.4,
		"pass_taper": 2.5,
		"pass_length": 3.8,
		"min_terrace_margin": 2,
	}
	var ctx := {
		"is_forbidden": func(c: Vector2i) -> bool: return get_terrain(c) == T_WATER,
		"is_blocked": func(c: Vector2i) -> bool: return BLOCKING_TERRAIN.has(get_terrain(c)),
	}
	var data := GENERATOR.generate(MAP_SIZE, cfg, ctx)
	relief.load_data(data)

	_decorate_from_zones(rng, ctx.is_blocked, 10, 14)
	_rebuild_type_image()

	# 把演示角色放到第一个缓坡口外侧平地上，随时点高地就能直接走上去.
	var spawn := Vector2i(14, 22)
	if not data.passes.is_empty():
		var ps0: Dictionary = data.passes[0]
		var dir0: Vector2 = (Vector2(ps0.high) - Vector2(ps0.low)).normalized()
		var cand := Vector2i(roundi(Vector2(ps0.low).x - dir0.x * 2.2), roundi(Vector2(ps0.low).y - dir0.y * 2.2))
		if relief.in_bounds(cand) and not _is_blocked(cand):
			spawn = cand
	walker_pos = Vector2(spawn)
	walker_cell = spawn
	reach_valid = false
	_refresh_walker()
	_resort()
	_flash("随机生成 %s | seed=%d | 最高 %d 层 | 缓坡口 %d 个" % [
		data.style.display_name, data.seed_value, data.max_level(), data.passes.size()
	])


#
# 输入
#
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_on_key(event)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)


# 处理键盘按键.
func _on_key(event: InputEventKey) -> void:
	# 当前按键码.
	var code: int = event.keycode
	if code == 0:
		code = event.physical_keycode
	if event.ctrl_pressed and code == KEY_S:
		# 先处理存档和读取快捷键.
		_save()
		return
	if event.ctrl_pressed and code == KEY_L:
		_load()
		return
	if event.ctrl_pressed:
		return
	# 按按键切换工具或执行功能键.
	match code:
		KEY_Q:
			_set_tool(TOOL_LOOK)
		KEY_1:
			_set_tool(TOOL_RAISE)
		KEY_2:
			_set_tool(TOOL_STAIR)
		# 其余数字键切换对应工具.
		KEY_3:
			_set_tool(TOOL_SLOPE)
		KEY_4:
			_set_tool(TOOL_TERRAIN)
		KEY_5:
			_set_tool(TOOL_PROP)
		# 切换刷子, 调试显示和重置等.
		KEY_TAB:
			_cycle_brush()
		KEY_SPACE:
			debug_on = not debug_on
			debug_layer.visible = debug_on
			debug_layer.queue_redraw()
		# 重置, 聚焦和帮助显隐.
		KEY_R:
			_reset_showcase()
			_update_cursor()
		KEY_G:
			_generate_random_plateau(-1, 1, 1)
			_update_cursor()
		KEY_M:
			_generate_random_plateau(-1, 2, 1)
			_update_cursor()
		KEY_V:
			var presets := STYLE_CLS.preset_names()
			style_index = (style_index + 1) % presets.size()
			relief.apply_style(presets[style_index])
			_refresh_walker()
			_resort()
			_update_cursor()
			_flash("崖壁样式：%s" % relief.style.display_name)
		KEY_T:
			relief.organic_contours = not relief.organic_contours
			relief.rebuild()
			reach_valid = false
			_refresh_walker()
			_resort()
			_update_cursor()
			_flash("轮廓模式：%s" % ("有机手绘轮廓" if relief.organic_contours else "旧方格模式"))
		KEY_F:
			_focus_cell(walker_cell, camera.zoom.x)
		KEY_H:
			help_panel.visible = not help_panel.visible
			help_label.visible = help_panel.visible


# 切换当前工具.
func _set_tool(value: int) -> void:
	tool = value
	last_paint = Vector2i(-1, -1)
	_update_tool_label()
	_update_cursor()


# 切换刷子或工具.
func _cycle_brush() -> void:
	if tool == TOOL_TERRAIN:
		# 查找当前地表刷下标.
		var i := BRUSH_TERRAIN.find(terrain_brush)
		terrain_brush = BRUSH_TERRAIN[(i + 1) % BRUSH_TERRAIN.size()]
		_flash("地表刷：%s" % TERRAIN_NAMES[terrain_brush])
	elif tool == TOOL_PROP:
		prop_index = (prop_index + 1) % PROP_ORDER.size()
		_flash("物件：%s" % PROP_ORDER[prop_index])
	else:
		_set_tool((tool + 1) % TOOL_NAMES.size())
	_update_tool_label()


# 处理鼠标按键事件.
func _on_mouse_button(event: InputEvent) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		_zoom_by(1.12)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		_zoom_by(1.0 / 1.12)
	# 中键控制平移, 左右键操作工具.
	elif event.button_index == MOUSE_BUTTON_MIDDLE:
		panning = event.pressed
	elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if tool == TOOL_LOOK:
				if event.button_index == MOUSE_BUTTON_LEFT:
					# 观察工具下左键下达行走指令.
					_order_walk(hover_cell)
			else:
				_apply_tool(hover_cell, event.button_index == MOUSE_BUTTON_RIGHT)
				last_paint = hover_cell
		else:
			last_paint = Vector2i(-1, -1)


# 处理鼠标移动事件.
func _on_mouse_motion(event: InputEvent) -> void:
	if panning:
		camera.position -= event.relative / camera.zoom.x
	# 按鼠标左键或右键连续刷当前格.
	elif tool != TOOL_LOOK and hover_cell != last_paint:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_apply_tool(hover_cell, false)
			last_paint = hover_cell
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_apply_tool(hover_cell, true)
			last_paint = hover_cell


# 在当前悬停格应用当前工具.
func _apply_tool(cell: Vector2i, right: bool) -> void:
	if not relief.in_bounds(cell):
		return
	match tool:
		TOOL_RAISE:
			relief.raise_cell(cell, -1 if right else 1)
			relief.rebuild()
		# 石阶和山坡工具按左右键设置或抹平.
		TOOL_STAIR, TOOL_SLOPE:
			if right:
				relief.clear_ramp(cell)
			elif relief.auto_ramp(cell, tool == TOOL_STAIR) == 0:
				_flash("做不了：这格两侧相对的邻格要正好差一层（例如一边 2 层，一边 1 层）")
			relief.rebuild()
		# 地表和物件工具按左右键设置或移除.
		TOOL_TERRAIN:
			_set_terrain(cell, T_GRASS if right else terrain_brush)
			reach_valid = false
		TOOL_PROP:
			if right:
				_remove_object(cell)
			else:
				_add_object(cell, PROP_ORDER[prop_index])


# 每帧处理键盘平移和角色行走.
func _process(delta: float) -> void:
	_pan_camera_step(delta)
	_update_walk(delta)
	_update_hover()


#
# 鼠标拾取, 光标和状态栏
#
# 沿视线(从高处往低处)找第一个表面 -- 先按最高层算落点, 落点所在格的表面够高就算点到它.
func _pick_cell(world_pos: Vector2) -> Vector2i:
	# 鼠标世界坐标相对地图原点的偏移.
	var u := world_pos - Vector2(relief.origin.x, relief.half_h)
	# 横向坐标差.
	var a: float = u.x / relief.half_w            # 横向坐标差
	# 零高度时的纵向和.
	var b0: float = u.y / relief.half_h           # 零高度时的纵向和
	# 从最高层开始向下试.
	var z: float = float(relief.max_level()) * relief.rise
	while z >= -1.0:
		# 当前高度对应的纵向和.
		var b: float = b0 + z / relief.half_h
		# 反算连续格横坐标.
		var fx := (a + b) * 0.5
		# 反算连续格纵坐标.
		var fy := (b - a) * 0.5
		# 反算得到的整格坐标.
		var cell := Vector2i(floori(fx + 0.5), floori(fy + 0.5))
		if relief.in_bounds(cell) and relief.surface_height(cell, Vector2(fx, fy)) >= z - 0.5:
			return cell
		z -= relief.rise * 0.25
	return Vector2i(floori((a + b0) * 0.5 + 0.5), floori((b0 - a) * 0.5 + 0.5))


# 更新鼠标悬停格.
func _update_hover() -> void:
	# 当前鼠标拾取到的格.
	var cell := _pick_cell(get_global_mouse_position())
	if cell != hover_cell:
		hover_cell = cell
		_update_cursor()
	_update_status()


# 刷新鼠标悬停格的框线.
func _update_cursor() -> void:
	if hide_ui or not relief.in_bounds(hover_cell):
		cursor_fill.polygon = PackedVector2Array()
		cursor_line.points = PackedVector2Array()
		return
	# 当前悬停格.
	var c := hover_cell
	# 悬停格四角的屏幕位置.
	var pts := PackedVector2Array([
		relief.surface_pos(Vector2(c.x - 0.5, c.y - 0.5)),
		relief.surface_pos(Vector2(c.x + 0.5, c.y - 0.5)),
		relief.surface_pos(Vector2(c.x + 0.5, c.y + 0.5)),
		relief.surface_pos(Vector2(c.x - 0.5, c.y + 0.5)),
	])
	cursor_fill.polygon = pts
	cursor_line.points = pts
	# 框线颜色.
	var color := Color(1.0, 0.95, 0.55, 0.9)
	# 框内填充颜色.
	var fill := Color(1.0, 0.95, 0.55, 0.16)
	if tool == TOOL_LOOK:
		_ensure_reach()
		if reach.has(c) or c == walker_cell:
			color = Color(0.55, 1.0, 0.60, 0.95)
			fill = Color(0.55, 1.0, 0.60, 0.16)
		# 能走到用绿色, 走不到用红色.
		else:
			color = Color(1.0, 0.45, 0.40, 0.95)
			fill = Color(1.0, 0.45, 0.40, 0.14)
	cursor_line.default_color = color
	cursor_fill.color = fill


# 刷新当前工具提示文本.
func _update_tool_label() -> void:
	# 拼接工具编号, 名称和提示.
	var text := "[%d] %s：%s" % [tool, TOOL_NAMES[tool], TOOL_HINTS[tool]]
	if tool == TOOL_TERRAIN:
		text += "    当前地表：%s" % TERRAIN_NAMES[terrain_brush]
	elif tool == TOOL_PROP:
		text += "    当前物件：%s" % PROP_ORDER[prop_index]
	tool_label.text = text


# 刷新状态栏文本.
func _update_status() -> void:
	# 当前毫秒时间.
	var now := Time.get_ticks_msec()
	# 待显示的文本.
	var text := ""
	if flash_text != "" and now < flash_until:
		text = flash_text + "\n"
	elif flash_text != "":
		flash_text = ""
	if relief.in_bounds(hover_cell):
		# 当前悬停格.
		var c := hover_cell
		# 悬停格的层级.
		var lv: int = relief.get_level(c)
		# 悬停格的坡道方向码.
		var rp: int = relief.get_ramp(c) & 7
		# 悬停格的形状名称.
		var shape := "平地"
		if rp != 0:
			shape = "石阶" if relief.is_stair(c) else "山坡"
		# 悬停格的地表高度.
		var z: float = relief.height_at(Vector2(c))
		_ensure_reach()
		# 悬停格是否可以到达.
		var walkable := "能走到" if reach.has(c) or c == walker_cell else "走不到"
		text += "悬停格 (%d, %d)   第 %d 层 %s   高 %.0f   地表：%s   %s" % [
			c.x, c.y, lv, shape, z, TERRAIN_NAMES[get_terrain(c)], walkable]
		# 悬停格上的物件节点.
		var anchor: Node2D = occupied.get(c)
		if anchor != null:
			text += "   物件：%s" % String(anchor.get_meta("prop"))
	else:
		text += "鼠标移到地图上可以查看格子信息"
	status_label.text = text


#
# 调试叠加层
#
func draw_debug(canvas: Node2D) -> void:
	# 调试文字使用的字体.
	var font := ThemeDB.fallback_font
	# 镜头足够近时才显示文字.
	var show_text := camera.zoom.x >= 0.4
	# 逐行遍历地图.
	for y in MAP_SIZE.y:
		# 逐列遍历当前行.
		for x in MAP_SIZE.x:
			# 当前格坐标.
			var c := Vector2i(x, y)
			# 当前格层级.
			var lv: int = relief.get_level(c)
			# 当前格完整坡道码.
			var code: int = relief.get_ramp(c)
			# 当前格坡道方向码.
			var rp := code & 7
			# 当前格调试线颜色.
			var color := Color(1.0, 1.0, 1.0, 0.16)
			if lv > 0:
				color = Color(1.0, 0.82, 0.25, 0.85) if rp == 0 else Color(0.45, 0.90, 1.0, 0.9)
			# 当前格四角屏幕位置.
			var pts := PackedVector2Array([
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
			])
			canvas.draw_polyline(pts, color, 1.0)
			if rp != 0:
				# 坡向线 -- 从低边中点指向高边中点
				var side := HIGH_SIDE[rp]
				# 坡道低边中点.
				var low := Vector2(c) - Vector2(side) * 0.45
				# 坡道高边中点.
				var high := Vector2(c) + Vector2(side) * 0.45
				canvas.draw_line(relief.surface_pos(low), relief.surface_pos(high), Color(0.2, 0.1, 0.0, 0.9), 2.0)
			if lv > 0 and show_text:
				# 当前格的层级文字.
				var tag := str(lv)
				if rp != 0:
					tag += "阶" if (code & relief.RAMP_STAIR) != 0 else "坡"
				canvas.draw_string(font, relief.surface_pos(Vector2(x, y)) + Vector2(-8.0, 5.0), tag,
					HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.1, 0.08, 0.04, 1.0))


#
# 存读
#
func _save() -> void:
	# 收集要保存的物件列表.
	var objects := []
	# 逐个取出物件格和名字.
	for anchor in anchors:
		if is_instance_valid(anchor):
			# 当前物件所在格.
			var cell: Vector2i = anchor.get_meta("cell")
			objects.append([cell.x, cell.y, String(anchor.get_meta("prop"))])
	# 组装存档数据.
	var data := {
		"size": [MAP_SIZE.x, MAP_SIZE.y],
		"relief": relief.to_dict(),
		"terrain": Marshalls.raw_to_base64(terrain),
		"walker": [walker_pos.x, walker_pos.y],
		"objects": objects,
	}
	# 打开存档文件准备写入.
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_flash("保存失败：" + error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data))
	file.close()
	_flash("已保存到 " + SAVE_PATH)


# 从存档文件读取场景数据.
func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_flash("还没有存档：" + SAVE_PATH)
		return
	# 解析存档 JSON.
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		_flash("存档读不出来")
		return
	# 解析后的存档字典.
	var data: Dictionary = parsed
	# 读取存档地图尺寸.
	var size: Array = data.get("size", [])
	if size.size() != 2 or int(size[0]) != MAP_SIZE.x or int(size[1]) != MAP_SIZE.y:
		_flash("存档的地图尺寸和当前演示不一致")
		return
	walk_path.clear()
	relief.from_dict(data.get("relief", {}))
	# 解码地表类型数组.
	var raw: PackedByteArray = Marshalls.base64_to_raw(String(data.get("terrain", "")))
	if raw.size() == terrain.size():
		terrain = raw.duplicate()
		_rebuild_type_image()
	_clear_objects()
	# 读取保存的物件列表.
	var objects: Array = data.get("objects", [])
	# 逐个恢复物件.
	for entry in objects:
		_add_object(Vector2i(int(entry[0]), int(entry[1])), String(entry[2]), false)
	# 读取角色位置.
	var wp: Array = data.get("walker", [14.0, 12.0])
	walker_pos = Vector2(float(wp[0]), float(wp[1]))
	reach_valid = false
	relief.rebuild()
	_refresh_walker()
	_resort()
	_update_cursor()
	_flash("已读取 " + SAVE_PATH)


#
# 命令行截图
#
func _parse_args() -> void:
	# 逐个解析命令行参数.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.trim_prefix("--shot=")
		elif arg.begins_with("--tour="):
			tour_prefix = arg.trim_prefix("--tour=")
		elif arg.begins_with("--at="):
			# 解析 at 参数里的行列.
			var parts := arg.trim_prefix("--at=").split(",")
			if parts.size() == 2:
				start_cell = Vector2i(int(parts[0]), int(parts[1]))
		# 继续解析缩放和界面开关参数.
		elif arg.begins_with("--zoom="):
			start_zoom = float(arg.trim_prefix("--zoom="))
		elif arg == "--no-ui":
			hide_ui = true
		elif arg == "--debug":
			debug_on = true
		elif arg.begins_with("--wait="):
			shot_wait = maxi(2, int(arg.trim_prefix("--wait=")))
		elif arg.begins_with("--gen-seed="):
			cli_gen_seed = int(arg.trim_prefix("--gen-seed="))
		elif arg.begins_with("--gen-layers="):
			cli_gen_layers = int(arg.trim_prefix("--gen-layers="))
		elif arg.begins_with("--gen-style="):
			cli_gen_style = arg.trim_prefix("--gen-style=")
		elif arg.begins_with("--gen-count="):
			cli_gen_count = maxi(1, int(arg.trim_prefix("--gen-count=")))


# 等待画面稳定后截图退出.
func _take_shot() -> void:
	# 先等待指定帧数.
	for i in shot_wait:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	# 截取当前视口画面.
	var image := get_viewport().get_texture().get_image()
	# 保存截图文件.
	var err := image.save_png(shot_path)
	print("TerrainRelief demo: 截图 %s -> %s" % [shot_path, error_string(err)])
	# 打印每个条带的顶点数量.
	for band in relief.band_nodes():
		# 当前条带的网格.
		var mesh: ArrayMesh = band.mesh
		# 当前网格的表面数量.
		var surfaces := mesh.get_surface_count()
		# 当前条带顶点数.
		var count := 0
		if surfaces > 0:
			count = mesh.surface_get_array_len(0)
		print("  条带 y=%.2f 顶点 %d" % [band.position.y, count])
	get_tree().quit()


# 按 TOUR 里的镜头逐个截图 .
func _take_tour() -> void:
	await get_tree().process_frame
	# 逐个取景并截图.
	for view in TOUR:
		_focus_cell(Vector2i(int(view[1]), int(view[2])), float(view[3]))
		# 每个视角先等待指定帧数.
		for i in shot_wait:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		# 当前视角的输出路径.
		var path := "%s_%s.png" % [tour_prefix, String(view[0])]
		# 保存当前视角截图.
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("TerrainRelief demo: 截图 %s -> %s" % [path, error_string(err)])
	get_tree().quit()
