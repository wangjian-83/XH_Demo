shader_type canvas_item;

// 雾：三层噪声缓慢流动，浓度可调。画在天气层，盖在地形上。
// 范围与花纹一律按世界像素算（11-04 用户口径：雾是场景环境，不是贴屏幕的一层纱）。
uniform vec4 fog_color : source_color = vec4(0.82, 0.91, 0.94, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.62;
uniform float fog_speed = 0.014;
// wind 0–1：只轻微加快流动；雾的浓淡由脚本改 density 控制（起风淡出、风停慢慢回来）。
uniform float wind : hint_range(0.0, 2.0) = 0.0;
uniform float wind_dir = -1.0;
uniform vec2 rect_px = vec2(1280.0, 720.0);
// 镜头换算：屏幕像素 → 世界像素靠这两条，相机一动就重推 origin_screen。
uniform vec2 origin_screen = vec2(0.0, 0.0);
uniform float world_zoom = 0.5;
// 雾场自己的范围，全在世界像素里：雾心、半径、羽化边宽。
uniform vec2 world_center = vec2(0.0, 0.0);
uniform float world_radius = 99999.0;
uniform float world_soft = 200.0;
uniform float area_on = 1.0;
uniform float area_seed = 0.0;

// 一层噪声花纹在世界里占多大。数值是照改动前那档换算来的：
// 旧档按屏幕算，一格图案占 1/3.4 屏宽、1/2.2 屏高；镜头缩放 0.5 时正好是 752 × 654 世界像素。
const vec2 NOISE_CELL = vec2(752.0, 654.0);

vec2 world_of(vec2 uv) {
	return (uv * rect_px - origin_screen) / max(world_zoom, 0.0001);
}

float area_mask(vec2 world) {
	if (area_on <= 0.001) {
		return 0.0;
	}
	vec2 offset = world - world_center;
	float d = length(offset);
	float ang = atan(offset.y, offset.x);
	// 边界用几条正弦叠出不规则起伏，再让它慢慢动，别像个正圆。
	float wob = sin(ang * 3.0 + area_seed + TIME * 0.15) * 0.075
		+ sin(ang * 5.0 + area_seed * 1.7 - TIME * 0.11) * 0.045
		+ sin(ang * 8.0 + area_seed * 2.3 + TIME * 0.07) * 0.025;
	float r = max(world_radius * (1.0 + wob), 1.0);
	return (1.0 - smoothstep(max(r - world_soft, 0.0), r, d)) * area_on;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		value += amp * vnoise(p);
		p = p * 2.07 + vec2(11.3, 7.7);
		amp *= 0.55;
	}
	return value;
}

void fragment() {
	vec2 world = world_of(UV);
	// p 用世界像素除出来的格数：流动速度、花纹块度都跟着地形走，不再贴屏幕。
	vec2 p = world / NOISE_CELL;
	float speed = fog_speed * (1.0 + wind * 0.25);
	p += vec2(TIME * speed * -wind_dir, TIME * speed * 0.25);
	float n = fbm(p);
	// 这两个数是"哪些格子算有雾"：下界越低、铺得越开，上界以上就是一片实白。
	// 取 0.10~0.62 是因为噪声均值只有 0.509：旧档 0.30~0.86 把大片格子压成接近透明，
	// density 拉满也只见一层薄纱；现档 density=1.0 时全屏平均约 0.75，地形只剩轮廓。
	float alpha = smoothstep(0.10, 0.62, n) * density;
	COLOR = vec4(fog_color.rgb, alpha * area_mask(world));
}
