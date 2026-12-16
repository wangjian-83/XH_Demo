shader_type canvas_item;

// 雨：按世界原点锚定的坐标画斜向雨丝，镜头跟人走时雨幕留在原地，不贴着屏幕滑。
// wind_dir：+1 风向右吹，-1 风向左吹；slant 是满风时的倾斜量。
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float density : hint_range(10.0, 220.0) = 120.0;
uniform float fall_speed = 2.2;
uniform float slant = 0.14;
uniform float wind : hint_range(0.0, 2.0) = 0.0;
uniform float wind_dir = -1.0;
uniform vec4 tint : source_color = vec4(0.80, 0.88, 1.0, 1.0);
// 天气区域：只在世界里的一个圆内画。area_on=0 时整层不画。
uniform vec2 rect_px = vec2(1280.0, 720.0);
uniform vec2 area_center = vec2(0.0, 0.0);
uniform float area_radius = 99999.0;
uniform float area_soft = 60.0;
uniform float area_on = 1.0;

uniform float area_seed = 0.0;

// 落地水花只出现在已探索的地面/水面上；迷雾里只保留雨丝。
uniform sampler2D explored_map : repeat_disable, filter_linear;
// 可见立绘的屏幕遮罩：建筑/石头/山体这些高物件的屋顶在画面上方，
// 其背后的地面格常常还在迷雾里；这张图把它们占的屏幕范围标白，水花照样能落上去。
uniform sampler2D prop_mask : repeat_disable, filter_nearest;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 origin_offset = vec2(5632.0, 44.0);
uniform float half_w = 88.0;
uniform float half_h = 44.0;
uniform vec2 map_screen_origin = vec2(0.0, 0.0);
uniform float map_zoom = 0.5;

float area_mask(vec2 uv) {
	if (area_on <= 0.001) {
		return 0.0;
	}
	vec2 p = uv * rect_px - area_center;
	float d = length(p);
	float ang = atan(p.y, p.x);
	// 边界用几条正弦叠出不规则起伏，再让它慢慢动，别像个正圆。
	float wob = sin(ang * 3.0 + area_seed + TIME * 0.15) * 0.075
		+ sin(ang * 5.0 + area_seed * 1.7 - TIME * 0.11) * 0.045
		+ sin(ang * 8.0 + area_seed * 2.3 + TIME * 0.07) * 0.025;
	float r = max(area_radius * (1.0 + wob), 1.0);
	return (1.0 - smoothstep(max(r - area_soft, 0.0), r, d)) * area_on;
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

// 点到线段的距离，水花的三根短刺用它画。
float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}

// 这个屏幕像素落在世界哪一格：出地图或还没揭开迷雾就返回 0，揭开得越完整越接近 1。
// 和 fog_of_war.gdshader 用同一套等距格几何，只是把屏幕像素先反算回世界像素。
float explored_at(vec2 px) {
	vec2 world_px = (px - map_screen_origin) / max(map_zoom, 0.001);
	vec2 u = world_px - origin_offset;
	vec2 cell = vec2(
		(u.x / half_w + u.y / half_h) * 0.5,
		(u.y / half_h - u.x / half_w) * 0.5
	);
	if (cell.x < -0.5 || cell.y < -0.5 || cell.x > map_size.x - 0.5 || cell.y > map_size.y - 0.5) {
		return 0.0;
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return smoothstep(0.35, 0.75, texture(explored_map, uv).r);
}

// 落地水花：以世界原点为基准按 44 像素分格，每格偶尔弹一颗极小的三叉水花——
// 中间一束，两侧各一根短刺，向上顶 6 像素左右后淡掉。
// 参与的格子比例跟雨强挂钩（小雨稀，大雨密），不是每根雨丝都配一朵，免得整屏白点。
float splash_at(vec2 px) {
	vec2 id = floor(px / 44.0);
	float pick = hash11(id.x * 37.1 + id.y * 101.3);
	if (pick >= intensity * intensity * 1.1) {
		return 0.0;
	}
	float h1 = hash11(id.x * 11.7 + id.y * 53.9 + 7.0);
	float h2 = hash11(id.x * 71.3 + id.y * 29.1 + 3.0);
	float period = 0.9 + h1 * 1.3;
	float life = fract(TIME / period + h2) * period;
	if (life >= 0.26) {
		return 0.0;
	}
	vec2 jitter = vec2(hash11(h1 * 91.0 + 1.0), hash11(h2 * 57.0 + 2.0)) - 0.5;
	vec2 center = (id + 0.5 + jitter * 0.7) * 44.0;
	vec2 q = px - center;
	float age = life / 0.26;
	float rise = (0.28 + 0.72 * sqrt(age)) * 6.0;
	float fade = 1.0 - age;
	float d = min(seg_dist(q, vec2(0.0), vec2(0.0, -rise)),
			min(seg_dist(q, vec2(0.0), vec2(-rise * 0.65, -rise * 0.75)),
					seg_dist(q, vec2(0.0), vec2(rise * 0.65, -rise * 0.75))));
	return smoothstep(1.2, 0.25, d) * fade;
}

void fragment() {
	// 雨丝和落地水花都锚在世界原点：镜头跟人走时，雨幕留在原地，而不是贴着屏幕一起滑。
	vec2 screen_px = UV * rect_px;
	vec2 anchored = (screen_px - map_screen_origin) / rect_px;
	// 正值 = 雨丝下端偏左；风向决定符号，风停为 0。
	float lean = -wind_dir * wind * slant;
	// 每一列一滴雨，列心固定在世界上，雨丝绕自己的中点倾斜。
	// 旧写法把 lean 乘进采样 x（整片按高度剪切），风一起/一停整片雨幕会左右滑；
	// 现在风只改雨丝倾角，列和雨的相位都不动。雨丝最多横跨 ±4 列，逐列取最近的亮边。
	float cell_w = rect_px.x / density;
	float slope = lean * rect_px.x / rect_px.y;
	float base_col = floor(anchored.x * density);
	float streak_alpha = 0.0;
	// 列窗按斜率收缩，只减不增，上限仍 ±4：可见段 |dy| ≤ streak_len(≤0.26)×0.5/1.4×rect_px.y，
	// 横向跨距 = |slope|×该值，亮边半宽 0.24×cell_w；列 k 有贡献需 |k+0.5-f|×cell_w < 跨距+半宽
	// （f∈[0,1) 是像素在自己列内的位置），即 |k| < 0.74 + 跨距/列宽。斜率为 0 时只剩自己那列。
	float reach_cols = abs(slope) * 0.0929 * rect_px.y / cell_w;
	int k_span = clamp(int(floor(0.74 + reach_cols)), 0, 4);
	for (int k = -k_span; k <= k_span; k++) {
		float c = base_col + float(k);
		float cx = (c + 0.5) * cell_w;
		float rnd = hash11(c);
		float speed = fall_speed * (0.75 + rnd * 0.7);
		float ph = fract(anchored.y * 1.4 - TIME * speed + rnd * 13.0);
		float streak_len = 0.10 + rnd * 0.16;
		if (ph >= streak_len) {
			continue;
		}
		// 亮头必须在下端（运动方向的前端），向上渐隐；反过来会看成雨往上飞。
		float bright = ph / streak_len;
		// 以雨丝中点为轴：竖直偏移（像素）换到水平像素，斜率仍是 slope。
		float dy = (ph - streak_len * 0.5) / 1.4 * rect_px.y;
		float x_line = cx - slope * dy;
		float thin = smoothstep(0.24 * cell_w, 0.0, abs(anchored.x * rect_px.x - x_line));
		streak_alpha = max(streak_alpha, bright * thin);
	}
	float mask = area_mask(UV);
	float rain_alpha = streak_alpha * intensity;
	float splash = 0.0;
	if (mask > 0.001) {
		float visible = max(explored_at(screen_px), texture(prop_mask, screen_px / rect_px).r);
		splash = splash_at(screen_px - map_screen_origin) * intensity * 1.8 * visible;
	}
	COLOR = vec4(tint.rgb, max(rain_alpha, splash) * tint.a * mask);
}
