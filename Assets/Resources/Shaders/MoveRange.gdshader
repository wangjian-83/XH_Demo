shader_type canvas_item;

// 行走范围：同一套等距格坐标，只描菱形边，格内不染色；绿 = 可达，红 = 边界上的不可走格。

uniform sampler2D rangeMap : repeat_disable, filter_nearest;
uniform vec2 mapSize = vec2(64.0, 64.0);
uniform vec2 rectSize = vec2(11264.0, 5632.0);
uniform vec2 originOffset = vec2(5632.0, 44.0);
uniform float halfW = 88.0;
uniform float halfH = 44.0;
uniform float lineWidth = 5.0;
uniform bool blockOnly = false;
uniform vec4 walkColor : source_color = vec4(0.42, 0.95, 0.55, 0.95);
uniform vec4 blockColor : source_color = vec4(0.96, 0.36, 0.32, 0.95);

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
	vec2 index = floor(cell + 0.5);
	if (index.x < 0.0 || index.y < 0.0 || index.x >= mapSize.x || index.y >= mapSize.y) {
		discard;
	}
	vec2 mapUv = (index + vec2(0.5)) / mapSize;
	vec4 mark = texture(rangeMap, mapUv);
	if (mark.r < 0.5 && mark.g < 0.5) {
		discard;
	}
	if (blockOnly && mark.g < 0.5) {
		discard;
	}
	vec2 local = cell - index;
	float sx = (local.x - local.y) * halfW;
	float sy = (local.x + local.y) * halfH;
	float d = (1.0 - abs(sx) / halfW - abs(sy) / halfH) / sqrt(1.0 / (halfW * halfW) + 1.0 / (halfH * halfH));
	if (d < 0.0 || d > lineWidth) {
		discard;
	}
	vec4 color = mark.g > 0.5 ? blockColor : walkColor;
	color.a *= 0.55 + 0.45 * (1.0 - d / max(lineWidth, 0.001));
	COLOR = color;
}
