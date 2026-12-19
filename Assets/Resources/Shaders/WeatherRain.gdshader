shader_type canvas_item;

// 雨：按世界原点锚定的坐标画斜向雨丝，镜头跟人走时雨幕留在原地，不贴着屏幕滑。
// windDir：+1 风向右吹，-1 风向左吹；slant 是满风时的倾斜量。
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float density : hint_range(10.0, 220.0) = 120.0;
uniform float fallSpeed = 2.2;
uniform float slant = 0.14;
uniform float wind : hint_range(0.0, 2.0) = 0.0;
uniform float windDir = -1.0;
uniform vec4 tint : source_color = vec4(0.80, 0.88, 1.0, 1.0);
// 天气区域：只在世界里的一个圆内画。areaOn=0 时整层不画。
uniform vec2 rectPx = vec2(1280.0, 720.0);
uniform vec2 areaCenter = vec2(0.0, 0.0);
uniform float areaRadius = 99999.0;
uniform float areaSoft = 60.0;
uniform float areaOn = 1.0;

uniform float areaSeed = 0.0;

// 落地水花只出现在已探索的地面/水面上；迷雾里只保留雨丝。
uniform sampler2D exploredMap : repeat_disable, filter_linear;
// 可见立绘的屏幕遮罩：建筑/石头/山体这些高物件的屋顶在画面上方，
// 其背后的地面格常常还在迷雾里；这张图把它们占的屏幕范围标白，水花照样能落上去。
uniform sampler2D propMask : repeat_disable, filter_nearest;
uniform vec2 mapSize = vec2(64.0, 64.0);
uniform vec2 originOffset = vec2(5632.0, 44.0);
uniform float halfW = 88.0;
uniform float halfH = 44.0;
uniform vec2 mapScreenOrigin = vec2(0.0, 0.0);
uniform float mapZoom = 0.5;

float areaMask(vec2 uv) {
	if (areaOn <= 0.001) {
		return 0.0;
	}
	vec2 p = uv * rectPx - areaCenter;
	float d = length(p);
	float ang = atan(p.y, p.x);
	// 边界用几条正弦叠出不规则起伏，再让它慢慢动，别像个正圆。
	float wob = sin(ang * 3.0 + areaSeed + TIME * 0.15) * 0.075
		+ sin(ang * 5.0 + areaSeed * 1.7 - TIME * 0.11) * 0.045
		+ sin(ang * 8.0 + areaSeed * 2.3 + TIME * 0.07) * 0.025;
	float r = max(areaRadius * (1.0 + wob), 1.0);
	return (1.0 - smoothstep(max(r - areaSoft, 0.0), r, d)) * areaOn;
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

// 点到线段的距离，水花的三根短刺用它画。
float segDist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}

// 这个屏幕像素落在世界哪一格：出地图或还没揭开迷雾就返回 0，揭开得越完整越接近 1。
// 和 fog_of_war.gdshader 用同一套等距格几何，只是把屏幕像素先反算回世界像素。
float exploredAt(vec2 px) {
	vec2 worldPx = (px - mapScreenOrigin) / max(mapZoom, 0.001);
	vec2 u = worldPx - originOffset;
	vec2 cell = vec2(
		(u.x / halfW + u.y / halfH) * 0.5,
		(u.y / halfH - u.x / halfW) * 0.5
	);
	if (cell.x < -0.5 || cell.y < -0.5 || cell.x > mapSize.x - 0.5 || cell.y > mapSize.y - 0.5) {
		return 0.0;
	}
	vec2 uv = (cell + vec2(0.5)) / mapSize;
	return smoothstep(0.35, 0.75, texture(exploredMap, uv).r);
}

// 落地水花：以世界原点为基准按 44 像素分格，每格偶尔弹一颗极小的三叉水花——
// 中间一束，两侧各一根短刺，向上顶 6 像素左右后淡掉。
// 参与的格子比例跟雨强挂钩（小雨稀，大雨密），不是每根雨丝都配一朵，免得整屏白点。
float splashAt(vec2 px) {
	vec2 id = floor(px / 44.0);
	float pick = hash11(id.x * 37.1 + id.y * 101.3);
	if (pick >= intensity * intensity * 1.1) {
		return 0.0;
	}
	float h1 = hash11(id.x * 11.7 + id.y * 53.9 + 7.0);
	float h2 = hash11(id.x * 71.3 + id.y * 29.1 + 3.0);
	float period = 0.9 + h1 * 1.3;
	float life = fract(TIME / period + h2) * period;
	if (life >= 0.26) {
		return 0.0;
	}
	vec2 jitter = vec2(hash11(h1 * 91.0 + 1.0), hash11(h2 * 57.0 + 2.0)) - 0.5;
	vec2 center = (id + 0.5 + jitter * 0.7) * 44.0;
	vec2 q = px - center;
	float age = life / 0.26;
	float rise = (0.28 + 0.72 * sqrt(age)) * 6.0;
	float fade = 1.0 - age;
	float d = min(segDist(q, vec2(0.0), vec2(0.0, -rise)),
			min(segDist(q, vec2(0.0), vec2(-rise * 0.65, -rise * 0.75)),
					segDist(q, vec2(0.0), vec2(rise * 0.65, -rise * 0.75))));
	return smoothstep(1.2, 0.25, d) * fade;
}

void fragment() {
	// 雨丝和落地水花都锚在世界原点：镜头跟人走时，雨幕留在原地，而不是贴着屏幕一起滑。
	vec2 screenPx = UV * rectPx;
	vec2 anchored = (screenPx - mapScreenOrigin) / rectPx;
	// 正值 = 雨丝下端偏左；风向决定符号，风停为 0。
	float lean = -windDir * wind * slant;
	// 每一列一滴雨，列心固定在世界上，雨丝绕自己的中点倾斜。
	// 旧写法把 lean 乘进采样 x（整片按高度剪切），风一起/一停整片雨幕会左右滑；
	// 现在风只改雨丝倾角，列和雨的相位都不动。雨丝最多横跨 ±4 列，逐列取最近的亮边。
	float cellW = rectPx.x / density;
	float slope = lean * rectPx.x / rectPx.y;
	float baseCol = floor(anchored.x * density);
	float streakAlpha = 0.0;
	// 列窗按斜率收缩，只减不增，上限仍 ±4：可见段 |dy| ≤ streakLen(≤0.26)×0.5/1.4×rectPx.y，
	// 横向跨距 = |slope|×该值，亮边半宽 0.24×cellW；列 k 有贡献需 |k+0.5-f|×cellW < 跨距+半宽
	// （f∈[0,1) 是像素在自己列内的位置），即 |k| < 0.74 + 跨距/列宽。斜率为 0 时只剩自己那列。
	float reachCols = abs(slope) * 0.0929 * rectPx.y / cellW;
	int kSpan = clamp(int(floor(0.74 + reachCols)), 0, 4);
	for (int k = -kSpan; k <= kSpan; k++) {
		float c = baseCol + float(k);
		float cx = (c + 0.5) * cellW;
		float rnd = hash11(c);
		float speed = fallSpeed * (0.75 + rnd * 0.7);
		float ph = fract(anchored.y * 1.4 - TIME * speed + rnd * 13.0);
		float streakLen = 0.10 + rnd * 0.16;
		if (ph >= streakLen) {
			continue;
		}
		// 亮头必须在下端（运动方向的前端），向上渐隐；反过来会看成雨往上飞。
		float bright = ph / streakLen;
		// 以雨丝中点为轴：竖直偏移（像素）换到水平像素，斜率仍是 slope。
		float dy = (ph - streakLen * 0.5) / 1.4 * rectPx.y;
		float xLine = cx - slope * dy;
		float thin = smoothstep(0.24 * cellW, 0.0, abs(anchored.x * rectPx.x - xLine));
		streakAlpha = max(streakAlpha, bright * thin);
	}
	float mask = areaMask(UV);
	float rainAlpha = streakAlpha * intensity;
	float splash = 0.0;
	if (mask > 0.001) {
		float visible = max(exploredAt(screenPx), texture(propMask, screenPx / rectPx).r);
		splash = splashAt(screenPx - mapScreenOrigin) * intensity * 1.8 * visible;
	}
	COLOR = vec4(tint.rgb, max(rainAlpha, splash) * tint.a * mask);
}
