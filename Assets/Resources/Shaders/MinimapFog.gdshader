shader_type canvas_item;

// 小地图/大地图：把顶视地图按场景同款等距投影（屏幕 x=格x-格y，y=(格x+格y)/2）反算显示。
// 大地图：2:1 整图窗口；小地图：1:1 正方形局部窗口，框内整块都是地图。
// 底图与迷雾都还是顶视 1 格 1 像素，数据不动；本 shader 只换显示投影，图外输出透明。
uniform vec4 fog_color : source_color = vec4(0.043, 0.051, 0.078, 1.0);
uniform sampler2D base_map : filter_nearest, repeat_disable;
uniform sampler2D explored_map : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 view_center = vec2(32.0, 16.0);
uniform vec2 view_span = vec2(64.0, 32.0);
// 图外：小地图填不透明的迷雾色（不透视世界）；大地图保持透明四角。
uniform float outside_alpha = 0.0;
// 小地图圆形遮罩：1=只保留内切圆，0=整矩形（大地图）。
uniform float circular = 0.0;

void fragment() {
	float u = view_center.x + (UV.x - 0.5) * view_span.x;
	float v = view_center.y + (UV.y - 0.5) * view_span.y;
	vec2 cellf = vec2(
		(u - map_size.y + 2.0 * v - 1.0) * 0.5,
		(2.0 * v - 1.0 - (u - map_size.y)) * 0.5);
	vec2 cell = floor(cellf + 0.5);
	bool inside_map = cell.x >= 0.0 && cell.x < map_size.x && cell.y >= 0.0 && cell.y < map_size.y;
	vec2 cell_uv = (cell + 0.5) / map_size;
	vec4 base = texture(base_map, cell_uv);
	float explored = texture(explored_map, cell_uv).r;
	vec3 color = inside_map ? mix(fog_color.rgb, base.rgb, explored) : fog_color.rgb;
	vec2 circle_delta = UV - vec2(0.5);
	if (circular > 0.5 && dot(circle_delta, circle_delta) > 0.25) {
		COLOR = vec4(color, 0.0);
	} else {
		COLOR = vec4(color, inside_map ? 1.0 : outside_alpha);
	}
}
