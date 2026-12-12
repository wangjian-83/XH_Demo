shader_type canvas_item;

// 台风龙卷：屏幕层画一个上宽下窄的漏斗，青白色半透明，条纹沿环流方向往上绕。
// center / base_radius / height_px 由脚本按镜头每帧投影；strength 控制淡入淡出。

uniform vec2 rect_px = vec2(1280.0, 720.0);
uniform vec2 center = vec2(640.0, 560.0);
uniform float base_radius = 74.0;
uniform float height_px = 450.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.78, 0.93, 1.0, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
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

void fragment() {
	if (strength <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 p = UV * rect_px - center;
		float h = -p.y / height_px;
		float hc = clamp(h, 0.0, 1.0);
		// 下窄上宽，中间带一点腰身。
		float half_w = base_radius * (0.34 + 1.55 * pow(hc, 1.18))
			* (1.0 + 0.06 * sin(hc * 9.0 + TIME * 0.6));
		float u = p.x / max(half_w, 1.0);
		// 边缘不规则：轮廓随高度和噪声起伏，不是标准锥形。
		float edge_n = 0.82 + 0.30 * vnoise(vec2(hc * 6.0 - TIME * 0.5, 3.7));
		float shape = 1.0 - smoothstep(0.30 * edge_n, edge_n, abs(u));
		// 顶端被噪声切碎，底部贴地实一点。
		float top_n = vnoise(vec2(u * 2.0 + TIME * 0.35, 8.1));
		float top_fade = 1.0 - smoothstep(0.70 + 0.22 * top_n, 1.05, hc);
		float bottom_fade = smoothstep(-0.06, 0.06, h);
		// 环流条纹：斜着往上绕，叠一层慢速噪声，看起来在转。
		float twist = u * 2.4 - hc * 6.0;
		float band = 0.5 + 0.5 * sin((twist + TIME * 0.55) * 6.28318
			+ vnoise(vec2(u * 1.7, hc * 5.0 - TIME * 0.9)) * 4.0);
		float core = exp(-u * u * 2.6);
		float n = vnoise(vec2(u * 3.2 + TIME * 0.8, hc * 9.0 - TIME * 2.4));
		float veil = 0.10 + 0.42 * band * n + 0.10 * core;
		// 若隐若现：整根风柱慢慢呼吸，局部按噪声一团团亮起来又散掉。
		float breath = clamp(0.45 + 0.55 * sin(TIME * 0.5 + hc * 1.8
			+ vnoise(vec2(hc * 3.0, TIME * 0.16)) * 3.0), 0.16, 1.0);
		float patch = smoothstep(0.32, 0.72,
			vnoise(vec2(u * 3.8 + TIME * 1.15, hc * 6.5 - TIME * 2.1)));
		float wisp = 0.25 + 0.75 * patch;
		// 底部贴地的一圈烟尘。
		vec2 dp = vec2(p.x * 1.35, (p.y + 8.0) * 2.1) / max(base_radius * 1.25, 1.0);
		float dust = exp(-dot(dp, dp) * 1.1)
			* (0.55 + 0.45 * sin(atan(dp.y, dp.x) * 5.0 + TIME * 1.8));
		float alpha = (shape * veil * top_fade * bottom_fade * breath * wisp
			+ dust * 0.18 * bottom_fade) * strength;
		vec3 col = mix(tint.rgb, vec3(1.0), band * 0.15 + core * 0.12);
		COLOR = vec4(col, clamp(alpha, 0.0, 0.55) * tint.a);
	}
}
