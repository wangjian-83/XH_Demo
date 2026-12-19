shader_type canvas_item;

// 小地图/大地图：把顶视地图按场景同款等距投影（屏幕 x=格x-格y，y=(格x+格y)/2）反算显示。
// 大地图：2:1 整图窗口；小地图：1:1 正方形局部窗口，框内整块都是地图。
// 底图与迷雾都还是顶视 1 格 1 像素，数据不动；本 shader 只换显示投影，图外输出透明。
uniform vec4 fogColor : source_color = vec4(0.043, 0.051, 0.078, 1.0);
uniform sampler2D baseMap : filter_nearest, repeat_disable;
uniform sampler2D exploredMap : filter_nearest, repeat_disable;
uniform vec2 mapSize = vec2(64.0, 64.0);
uniform vec2 viewCenter = vec2(32.0, 16.0);
uniform vec2 viewSpan = vec2(64.0, 32.0);
// 图外：小地图填不透明的迷雾色（不透视世界）；大地图保持透明四角。
uniform float outsideAlpha = 0.0;
// 小地图圆形遮罩：1=只保留内切圆，0=整矩形（大地图）。
uniform float circular = 0.0;

void fragment() {
	float u = viewCenter.x + (UV.x - 0.5) * viewSpan.x;
	float v = viewCenter.y + (UV.y - 0.5) * viewSpan.y;
	vec2 cellf = vec2(
		(u - mapSize.y + 2.0 * v - 1.0) * 0.5,
		(2.0 * v - 1.0 - (u - mapSize.y)) * 0.5);
	vec2 cell = floor(cellf + 0.5);
	bool insideMap = cell.x >= 0.0 && cell.x < mapSize.x && cell.y >= 0.0 && cell.y < mapSize.y;
	vec2 cellUv = (cell + 0.5) / mapSize;
	vec4 base = texture(baseMap, cellUv);
	float explored = texture(exploredMap, cellUv).r;
	vec3 color = insideMap ? mix(fogColor.rgb, base.rgb, explored) : fogColor.rgb;
	vec2 circleDelta = UV - vec2(0.5);
	if (circular > 0.5 && dot(circleDelta, circleDelta) > 0.25) {
		COLOR = vec4(color, 0.0);
	} else {
		COLOR = vec4(color, insideMap ? 1.0 : outsideAlpha);
	}
}
