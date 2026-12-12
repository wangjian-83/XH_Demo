shader_type canvas_item;

// UI 圆形遮罩：把矩形头像裁成圆，边缘留一点抗锯齿柔边。

uniform float edge_softness : hint_range(0.001, 0.1) = 0.015;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	base.a *= 1.0 - smoothstep(1.0 - edge_softness, 1.0, dist);
	COLOR = base;
}
