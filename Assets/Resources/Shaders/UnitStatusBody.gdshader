shader_type canvas_item;

// 状态底色层 + 贴身动效。body_mode 由 statuses.json 的 visual_body 决定；
// fx_mask 位：1 火舌 / 2 火星 / 4 电光 / 8 闪白 / 16 抖动 / 32 气泡 / 64 冰碴。

uniform int body_mode = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform int fx_mask = 0;
uniform float phase = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float bubble_field(vec2 uv, float t) {
	float acc = 0.0;
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		float speed = 0.16 + 0.06 * hash(vec2(fi, 3.0));
		float bx = 0.18 + 0.64 * hash(vec2(fi, 7.0));
		float rise = fract(hash(vec2(fi, 11.0)) + t * speed);
		vec2 c = vec2(bx + sin(t * 2.3 + fi * 2.0) * 0.02, 1.03 - rise * 1.06);
		float r = 0.05 + 0.028 * hash(vec2(fi, 13.0));
		float k = length((uv - c) * vec2(1.0, 1.15)) / r;
		acc += smoothstep(1.0, 0.78, k) - smoothstep(0.7, 0.42, k);
		acc += smoothstep(0.6, 0.1, k) * 0.45;
		acc += smoothstep(0.28, 0.0, length(uv - (c + vec2(-0.3, 0.3) * r)) / r) * 0.9;
	}
	return clamp(acc, 0.0, 1.0);
}

float flame_field(vec2 uv, float t, float a) {
	float n = vnoise(vec2(uv.x * 11.0, uv.y * 5.0 + t * 2.2));
	n += 0.5 * vnoise(vec2(uv.x * 23.0, uv.y * 11.0 + t * 3.6));
	float body = smoothstep(0.52, 0.95, n * 0.7);
	float heat = smoothstep(0.15, 0.95, uv.y);
	return clamp(body * heat * smoothstep(0.0, 0.35, a), 0.0, 1.0);
}

float ember_field(vec2 uv, float t) {
	float acc = 0.0;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		float rise = fract(hash(vec2(fi, 17.0)) + t * (0.3 + 0.25 * hash(vec2(fi, 19.0))));
		vec2 c = vec2(0.12 + 0.76 * hash(vec2(fi, 23.0)) + sin(t * 4.0 + fi) * 0.015, 1.0 - rise);
		acc += smoothstep(0.014, 0.0, length(uv - c)) * (1.0 - rise * 0.7);
	}
	return clamp(acc, 0.0, 1.0);
}

vec3 body_color(vec3 col, vec2 uv) {
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	if (body_mode == 1) {
		float speck = vnoise(uv * 70.0);
		vec3 stone = tint.rgb * (0.35 + lum * 0.45) + vec3(lum * 0.18);
		return stone * (0.82 + 0.3 * speck);
	}
	if (body_mode == 2) {
		vec3 ice = mix(col, tint.rgb * 1.1, 0.6) * (0.85 + lum * 0.5);
		return ice;
	}
	if (body_mode == 3) {
		return tint.rgb * (0.3 + lum * 0.85) + vec3(0.04, 0.08, 0.13);
	}
	if (body_mode == 4) {
		vec3 burnt = mix(col, tint.rgb, 0.4) * (0.5 + lum * 0.45);
		return burnt;
	}
	if (body_mode == 5) {
		vec3 cold = mix(vec3(lum) * 0.85, tint.rgb, 0.45) + vec3(0.03, 0.06, 0.1);
		return cold;
	}
	if (body_mode == 6) {
		return mix(col, col * tint.rgb * 1.3, 0.6);
	}
	return col;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME + phase;
	if ((fx_mask & 16) != 0) {
		uv.x += sin(TIME * 58.0 + phase * 7.0) * 0.0035;
	}
	vec4 tex = texture(TEXTURE, uv);
	vec3 col = tex.rgb;
	if (strength > 0.001) {
		col = mix(col, body_color(col, uv), strength);
	}
	if ((fx_mask & 1) != 0) {
		float f = flame_field(UV, t, tex.a);
		col = mix(col, vec3(1.0, 0.45, 0.08), f * 0.9 * strength);
		col += vec3(1.0, 0.85, 0.4) * f * f * 0.8 * strength;
	}
	if ((fx_mask & 2) != 0) {
		col += vec3(1.0, 0.78, 0.3) * ember_field(UV, t) * 1.6;
	}
	if ((fx_mask & 32) != 0) {
		float b = bubble_field(UV, t);
		col = mix(col, vec3(0.28, 0.5, 0.32), b * 0.6);
		col = mix(col, vec3(0.86, 1.0, 0.9), b * 1.0);
	}
	if ((fx_mask & 8) != 0) {
		float fl = step(0.8, fract(t * 0.75)) * 0.6;
		col = mix(col, vec3(0.86, 0.96, 1.0), fl);
	}
	COLOR = vec4(col, tex.a);
}
