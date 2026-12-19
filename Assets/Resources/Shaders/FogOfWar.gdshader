shader_type canvas_item;

// 迷雾：与地面共用同一套等距格坐标；遮罩 1 像素 = 1 格，边缘用多点采样软化。
// 连续场不会像逐格雾片那样在菱形交界处露缝；未探索区全黑，已探索区完全透明。

uniform sampler2D exploredMap : repeat_disable, filter_linear;
uniform vec2 mapSize = vec2(64.0, 64.0);
uniform vec2 rectSize = vec2(11264.0, 5632.0);
uniform vec2 originOffset = vec2(5632.0, 44.0);
uniform float halfW = 88.0;
uniform float halfH = 44.0;
uniform vec4 fogColor : source_color = vec4(0.012, 0.018, 0.028, 1.0);

void fragment() {
	vec2 px = UV * rectSize;
	vec2 u = px - originOffset;
	vec2 cell = vec2(
		(u.x / halfW + u.y / halfH) * 0.5,
		(u.y / halfH - u.x / halfW) * 0.5
	);
	if (cell.x < -0.5 || cell.y < -0.5 || cell.x > mapSize.x - 0.5 || cell.y > mapSize.y - 0.5) {
		discard;
	}
	vec2 texel = vec2(1.0) / mapSize;
	vec2 uv = (cell + vec2(0.5)) * texel;
	float m = texture(exploredMap, uv).r * 0.36;
	m += texture(exploredMap, uv + vec2(0.30, 0.00) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(-0.30, 0.00) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(0.00, 0.30) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(0.00, -0.30) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(0.21, 0.21) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(-0.21, 0.21) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(0.21, -0.21) * texel).r * 0.08;
	m += texture(exploredMap, uv + vec2(-0.21, -0.21) * texel).r * 0.08;
	float alpha = 1.0 - smoothstep(0.18, 0.62, m);
	COLOR = vec4(fogColor.rgb, fogColor.a * alpha);
}
