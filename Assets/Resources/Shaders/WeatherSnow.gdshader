shader_type canvas_item;

// 雪：两层不同大小的雪片，缓慢向下飘，每片按自己的相位左右微微摆。
// 风只把雪片往风向轻推一点：下坠速度不变、雪片不被拉成条（11-02 用户口径"风只是能轻微吹动雪"）。
uniform float intensity : hint_range(0.0, 1.0) = 0.85;
uniform float wind : hint_range(0.0, 2.0) = 0.0;
uniform float wind_dir = -1.0;
// 横向风程：∫wind dt（秒×风值），由 weather_layer 每个渲染拍累加后推下来。
// 这里不能写 TIME*wind：风值是平滑爬升的，TIME 越跑越大，每次起风/停风整片雪会被甩出几屏。
// 11-05 实测 TIME=60s 时，爬升那 3.8 秒横漂 163px/s（稳住只有 9.7px/s），一局十分钟后放大十几倍。
uniform float wind_time = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec2 rect_px = vec2(1280.0, 720.0);
// MapRoot 在屏幕上的原点：雪格锚在世界坐标上，镜头动时雪留在原地（和雨/雾/云同一口径）。
uniform vec2 map_screen_origin = vec2(0.0, 0.0);
uniform vec2 area_center = vec2(0.0, 0.0);
uniform float area_radius = 99999.0;
uniform float area_soft = 60.0;
uniform float area_on = 1.0;

uniform float area_seed = 0.0;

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

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float flakes(vec2 uv, float scale, float speed, float seed) {
	// 图案锚在世界坐标上：屏幕像素先减 MapRoot 的屏幕原点，再换成雪格。
	// 镜头跟人走时雪留在世界里，不会整片贴着屏幕一起滑。
	vec2 p = (uv * rect_px - map_screen_origin) / rect_px * scale;
	// 下坠速度只跟这层雪自己的参数有关，风不参与。
	p.y -= TIME * speed;
	// 横向轻推：每单位风每秒漂 0.016 个屏幕宽（微风满档 1.5 → 2.4%/秒，约 36° 斜）。
	// wind_time 是 ∫wind dt，稳风时速度固定；风值爬升只改变横漂速度本身，不会因为 TIME 变大而横扫。
	p.x -= wind_time * wind_dir * 0.016 * scale;
	vec2 cell = floor(p);
	float r = hash21(cell + seed);
	// 每片雪自己的摆动频率和相位，避免整片雪一起左右甩；风大一点时摆动稍收，但不至于被吹直。
	float sway = sin(TIME * (0.35 + r * 0.65) + r * 6.283) * (0.16 + r * 0.18) / (1.0 + wind * 0.35);
	vec2 f = fract(p + vec2(sway, 0.0)) - 0.5;
	vec2 drift = vec2(hash21(cell + 3.1), hash21(cell + 7.7)) - 0.5;
	// 雪片形状不随风变形：横向纵向同一个缩放，风大也不会被拉成横条。
	vec2 gap = f - drift * 0.35;
	float d = length(gap);
	float size = 0.05 + r * 0.07;
	return smoothstep(size, 0.0, d) * step(0.70, r);
}

void fragment() {
	float a = flakes(UV, 24.0, 1.5, 1.0);
	a += flakes(UV, 44.0, 2.6, 2.0) * 0.75;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0) * intensity * tint.a * area_mask(UV));
}
