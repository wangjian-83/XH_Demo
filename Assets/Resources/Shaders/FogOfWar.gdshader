shader_type canvas_item;

// 迷雾：与地面共用同一套等距格坐标；遮罩 1 像素 = 1 格，边缘用多点采样软化。
// 连续场不会像逐格雾片那样在菱形交界处露缝；未探索区全黑，已探索区完全透明。

uniform sampler2D explored_map : repeat_disable, filter_linear;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 rect_size = vec2(11264.0, 5632.0);
uniform vec2 origin_offset = vec2(5632.0, 44.0);
uniform float half_w = 88.0;
uniform float half_h = 44.0;
uniform vec4 fog_color : source_color = vec4(0.012, 0.018, 0.028, 1.0);

void fragment() {
	vec2 px = UV * rect_size;
	vec2 u = px - origin_offset;
	vec2 cell = vec2(
		(u.x / half_w + u.y / half_h) * 0.5,
		(u.y / half_h - u.x / half_w) * 0.5
	);
	if (cell.x < -0.5 || cell.y < -0.5 || cell.x > map_size.x - 0.5 || cell.y > map_size.y - 0.5) {
		discard;
	}
	vec2 texel = vec2(1.0) / map_size;
	vec2 uv = (cell + vec2(0.5)) * texel;
	float m = texture(explored_map, uv).r * 0.36;
	m += texture(explored_map, uv + vec2(0.30, 0.00) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(-0.30, 0.00) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(0.00, 0.30) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(0.00, -0.30) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(0.21, 0.21) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(-0.21, 0.21) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(0.21, -0.21) * texel).r * 0.08;
	m += texture(explored_map, uv + vec2(-0.21, -0.21) * texel).r * 0.08;
	float alpha = 1.0 - smoothstep(0.18, 0.62, m);
	COLOR = vec4(fog_color.rgb, fog_color.a * alpha);
}
