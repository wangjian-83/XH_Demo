shader_type canvas_item;

// 行走范围：同一套等距格坐标，只描菱形边，格内不染色；绿 = 可达，红 = 边界上的不可走格。

uniform sampler2D range_map : repeat_disable, filter_nearest;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 rect_size = vec2(11264.0, 5632.0);
uniform vec2 origin_offset = vec2(5632.0, 44.0);
uniform float half_w = 88.0;
uniform float half_h = 44.0;
uniform float line_width = 5.0;
uniform bool block_only = false;
uniform vec4 walk_color : source_color = vec4(0.42, 0.95, 0.55, 0.95);
uniform vec4 block_color : source_color = vec4(0.96, 0.36, 0.32, 0.95);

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
	vec2 index = floor(cell + 0.5);
	if (index.x < 0.0 || index.y < 0.0 || index.x >= map_size.x || index.y >= map_size.y) {
		discard;
	}
	vec2 map_uv = (index + vec2(0.5)) / map_size;
	vec4 mark = texture(range_map, map_uv);
	if (mark.r < 0.5 && mark.g < 0.5) {
		discard;
	}
	if (block_only && mark.g < 0.5) {
		discard;
	}
	vec2 local = cell - index;
	float sx = (local.x - local.y) * half_w;
	float sy = (local.x + local.y) * half_h;
	float d = (1.0 - abs(sx) / half_w - abs(sy) / half_h) / sqrt(1.0 / (half_w * half_w) + 1.0 / (half_h * half_h));
	if (d < 0.0 || d > line_width) {
		discard;
	}
	vec4 color = mark.g > 0.5 ? block_color : walk_color;
	color.a *= 0.55 + 0.45 * (1.0 - d / max(line_width, 0.001));
	COLOR = color;
}
