shader_type canvas_item;
render_mode blend_add, unshaded;

// 轮廓外的动效层：同一立绘放大一圈，在“身体轮廓与放大轮廓之间的环带”里画火舌 / 火星 / 电光 / 冰碴。
// halo = 放大层自己的 alpha 有值，而按比例缩回去采样到的身体 alpha 为空的区域。

uniform int fxMask = 0;
uniform float phase = 0.0;
uniform float auraScale = 1.14;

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

void fragment() {
	vec2 uv = UV;
	float t = TIME + phase;
	float a = texture(TEXTURE, uv).a;
	vec2 bodyUv = clamp(0.5 + (uv - 0.5) * auraScale, vec2(0.0), vec2(1.0));
	float bodyA = texture(TEXTURE, bodyUv).a;
	float halo = smoothstep(0.55, 0.12, bodyA) * smoothstep(0.0, 0.2, a);
	vec3 col = vec3(0.0);
	if (halo > 0.002) {
		if ((fxMask & 1) != 0) {
			float n = vnoise(vec2(uv.x * 12.0, uv.y * 4.0 + t * 2.6));
			float f = smoothstep(0.45, 0.9, n) * (0.35 + 0.65 * smoothstep(0.3, 0.95, uv.y));
			col += vec3(1.0, 0.45, 0.1) * f * halo * 2.4;
		}
		if ((fxMask & 2) != 0) {
			vec2 sparkGrid = uv * vec2(26.0, 22.0);
			vec2 sparkCell = floor(sparkGrid);
			vec2 sparkLocal = fract(sparkGrid) - 0.5;
			float spark = step(0.94, hash(sparkCell + vec2(floor(t * 6.0)))) * smoothstep(0.42, 0.0, length(sparkLocal));
			col += vec3(1.0, 0.7, 0.25) * spark * halo * 2.6;
		}
		if ((fxMask & 4) != 0) {
			vec2 arcGrid = uv * vec2(40.0, 36.0);
			vec2 arcCell = floor(arcGrid);
			vec2 arcLocal = fract(arcGrid) - 0.5;
			float blink = step(0.86, hash(arcCell + vec2(floor(t * 14.0)))) * smoothstep(0.4, 0.0, length(arcLocal));
			col += vec3(0.7, 0.9, 1.0) * blink * halo * 3.0;
		}
		if ((fxMask & 64) != 0) {
			vec2 p = uv - vec2(0.5, 0.55);
			float ang = atan(p.y, p.x);
			float spikes = pow(abs(cos(ang * 8.0)), 12.0);
			float flick = 0.6 + 0.4 * sin(t * 2.2 + ang * 5.0);
			col += vec3(0.75, 0.88, 1.0) * halo * spikes * flick * 2.6;
		}
	}
	COLOR = vec4(col, 1.0);
}
