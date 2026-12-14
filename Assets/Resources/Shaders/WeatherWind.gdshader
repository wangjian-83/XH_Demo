shader_type canvas_item;

// 树/灌木共享一张风摆材质：范围、档位、相位差异都在这里算，不再使用 instance uniform。
// map_origin 是 MapRoot 的画布原点，用来把 MODEL_MATRIX 还原成稳定的地图内坐标。

uniform float wind = 0.0;            // 全局风包络 0..1
uniform float wind_fast = 0.0;       // 0 = 微风慢档，1 = 大风快档
uniform float wind_dir = -1.0;       // 风往哪边吹：-1 向左、+1 向右
uniform float wind_amp_light = 1.5;  // 微风档强度
uniform float wind_amp_strong = 3.0; // 大风档强度
uniform vec2 map_origin = vec2(0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	vec2 map_pos = MODEL_MATRIX[3].xy - map_origin;
	vec2 seed_cell = floor(map_pos * 0.25);
	float h = hash21(seed_cell);
	float phase = h * 6.28318530718;
	float freq_mul = 0.9 + hash21(seed_cell + vec2(19.3, 7.1)) * 0.2;
	float amp_mul = 0.85 + hash21(seed_cell + vec2(41.7, 23.9)) * 0.3;

	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend = up * up;
	float t = TIME * freq_mul;

	// 慢档（微风）：三个互不整除的慢周期叠加，再乘一个更慢的阵风包络。
	float slow = sin(t * 0.75 + phase) * 0.55
			+ sin(t * 0.31 + phase * 1.73) * 0.30
			+ sin(t * 0.13 + phase * 0.61) * 0.15;
	float slow_gust = 0.65 + 0.35 * sin(t * 0.11 + phase * 1.31);
	// 快档（大风）：同一组周期 ×1.5。
	float fast = sin(t * 1.125 + phase) * 0.55
			+ sin(t * 0.465 + phase * 1.73) * 0.30
			+ sin(t * 0.195 + phase * 0.61) * 0.15;
	float fast_gust = 0.65 + 0.35 * sin(t * 0.165 + phase * 1.31);

	float sway = mix(slow, fast, wind_fast);
	float gust = mix(slow_gust, fast_gust, wind_fast);
	float tree_h = max(VERTEX.x, VERTEX.y);
	float amp = mix(wind_amp_light, wind_amp_strong, wind_fast) * wind
			* tree_h * 0.06 * amp_mul;
	VERTEX.x += wind_dir * amp * bend * sway * gust;
}
