shader_type canvas_item;

// 闪电：屏幕整体一白 + 一道从天而降的折线闪电。
// 事件驱动：不再按 TIME/period 自己起闪。天气件每渲染拍推 strike_time
// （距这次闪电事件起点的秒数，<0 = 没有事件）；三连闪的节奏全部由这一次事件决定。
// bolt_x 是实际落点格的屏幕 x（UV 0..1，<0 = 这次只闪不劈）：闪电画面，落雷，焦土
// 共用同一次事件，同一格，镜头移动时由天气件每拍重算，bolt 始终贴住那一格。
uniform vec4 flash_color : source_color = vec4(0.86, 0.92, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.75;
uniform float bolt_width = 0.0022;
uniform vec2 rect_px = vec2(1280.0, 720.0);
uniform vec2 area_center = vec2(0.0, 0.0);
uniform float area_radius = 99999.0;
uniform float area_soft = 60.0;
uniform float area_on = 1.0;

uniform float area_seed = 0.0;

// 事件状态（天气件写）：strike_time 起点为 0，bolt_x 由落点格换算，bolt_seed 定折线形状。
uniform float strike_time = -1.0;
uniform float bolt_x = -1.0;
uniform float bolt_seed = 0.0;
// 初始落点格的屏幕 y（UV 0..1）：折线只画到这一行，闪电真正落在那一格上。
uniform float bolt_bottom = 0.82;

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
	return fract(sin(n * 43758.5453 + 13.7));
}

// 一条竖着的折线：分段取小幅随机横向偏移，段内插值连起来，越往下越细。
float bolt_line(vec2 uv, float seed, float x_center, float segments, float thickness, float bottom) {
	float seg = floor(uv.y * segments);
	float t = fract(uv.y * segments);
	float x1 = x_center + (hash11(seg + seed) - 0.5) * 0.035;
	float x2 = x_center + (hash11(seg + 1.0 + seed) - 0.5) * 0.035;
	float x = mix(x1, x2, t);
	float taper = mix(1.0, 0.5, clamp(uv.y / bottom, 0.0, 1.0));
	float w = thickness * taper + 0.0006;
	float body = smoothstep(w, 0.0, abs(uv.x - x));
	float glow = smoothstep(w * 6.0, 0.0, abs(uv.x - x)) * 0.28;
	return (body + glow) * step(uv.y, bottom);
}

// 落雷落地那一瞬：落点处一圈白光 + 向外扩散的冲击环（0.3 秒内消失）。
// 只有真落雷（bolt_x >= 0）才画，闪电事件本身不带这个。
float impact_burst(vec2 uv, float x_center, float bottom, float t) {
	float age = t;
	if (age > 0.34) {
		return 0.0;
	}
	vec2 p = (uv - vec2(x_center, bottom)) * rect_px;
	float d = length(p);
	float fade = 1.0 - age / 0.34;
	float core = smoothstep(90.0, 0.0, d) * (1.0 - clamp(age / 0.16, 0.0, 1.0));
	float radius = mix(12.0, 170.0, clamp(age / 0.30, 0.0, 1.0));
	float ring = smoothstep(16.0, 0.0, abs(d - radius)) * fade;
	return core * 0.95 + ring * 0.6;
}

void fragment() {
	// 没有闪电事件就整层透明：绝不自己起闪，也不画独立的 bolt。
	if (strike_time < 0.0) {
		COLOR = vec4(0.0);
	} else {
		// 三连闪的包络：事件起点后 0.05 / 0.26 / 0.40 秒各闪一下，0.55 秒走完。
		float flicker = 0.0;
		flicker += max(0.0, 1.0 - abs(strike_time - 0.05) / 0.10) * 0.9;
		flicker += max(0.0, 1.0 - abs(strike_time - 0.26) / 0.06) * 0.7;
		flicker += max(0.0, 1.0 - abs(strike_time - 0.40) / 0.04) * 0.4;
		flicker = clamp(flicker, 0.0, 1.0);
		float flash = flicker * 0.32;
		float bolts = 0.0;
		if (bolt_x >= 0.0) {
			if (flicker > 0.01) {
				bolts += bolt_line(UV, bolt_seed, bolt_x, 16.0, bolt_width, bolt_bottom);
				bolts += bolt_line(UV, bolt_seed + 3.3, bolt_x + 0.07, 11.0, bolt_width * 0.6, bolt_bottom * 0.72) * 0.5;
				bolts = clamp(bolts, 0.0, 1.0) * flicker;
			}
			// 落地这一击：地面亮斑 + 冲击环，和折线同一事件，同一落点。
			bolts = clamp(bolts + impact_burst(UV, bolt_x, bolt_bottom, strike_time), 0.0, 1.0);
		}
		vec3 color = mix(flash_color.rgb, vec3(1.0), bolts);
		COLOR = vec4(color, clamp(flash + bolts, 0.0, 1.0) * strength * area_mask(UV));
	}
}
