shader_type canvas_item;

// 等距地面：连续纹理铺设，地形边界用噪声互相侵蚀；纹理镜像平铺 + 旋转/扰动打散重复感。
// 参考 mdgz-fqcl terrain_blend_chunk 的镜像平铺与邻格加权，但融合半径收到约 1.5 格，保留细节。

uniform sampler2D typeMap : repeat_disable, filter_nearest;
uniform vec2 mapSize = vec2(64.0, 64.0);
uniform vec2 rectSize = vec2(11264.0, 5632.0);
uniform vec2 originOffset = vec2(5632.0, 44.0);
uniform float halfW = 88.0;
uniform float halfH = 44.0;

uniform sampler2D texGrassPlain : repeat_enable, filter_linear_mipmap;
uniform sampler2D texGrassTufts : repeat_enable, filter_linear_mipmap;
uniform sampler2D texGrassFlowers : repeat_enable, filter_linear_mipmap;
uniform sampler2D texDirt : repeat_enable, filter_linear_mipmap;
uniform sampler2D texForest : repeat_enable, filter_linear_mipmap;
uniform sampler2D texRock : repeat_enable, filter_linear_mipmap;
uniform sampler2D texWater : repeat_enable, filter_linear_mipmap;
uniform sampler2D texPathDirt : repeat_enable, filter_linear_mipmap;
uniform sampler2D texPathCobble : repeat_enable, filter_linear_mipmap;
uniform sampler2D texRuin : repeat_enable, filter_linear_mipmap;
uniform sampler2D texLava : repeat_enable, filter_linear_mipmap;
// 焦土贴图（龟裂炭化地表），雷击焦痕处替换地面颜色。
uniform sampler2D texScorch : repeat_enable, filter_linear_mipmap;

uniform float texCells = 4.0;
uniform float blendRadius = 1.45;
uniform float warpAmount = 0.75;
uniform float brightness = 1.0;
uniform float regionSeed = 0.0;

float hash01(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float valueNoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash01(i);
	float b = hash01(i + vec2(1.0, 0.0));
	float c = hash01(i + vec2(0.0, 1.0));
	float d = hash01(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 边一致镜像平铺：相邻块翻转态只随块奇偶变化，纹理边缘永远连续（非无缝贴图也不会露缝）。
vec2 mirrorUv(vec2 uv) {
	vec2 b = floor(uv);
	vec2 f = fract(uv);
	if (mod(b.x, 2.0) > 0.5) {
		f.x = 1.0 - f.x;
	}
	if (mod(b.y, 2.0) > 0.5) {
		f.y = 1.0 - f.y;
	}
	return f;
}

vec4 typeSample(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), mapSize - vec2(1.0));
	return texture(typeMap, (safe + vec2(0.5)) / mapSize);
}

int typeAt(vec2 cell) {
	return int(floor(typeSample(cell).r * 255.0 + 0.5));
}

vec3 grassColor(vec2 sp, vec2 uv) {
	vec3 plain = texture(texGrassPlain, mirrorUv(uv)).rgb;
	vec3 tufts = texture(texGrassTufts, mirrorUv(uv + vec2(0.37, 0.21))).rgb;
	vec3 flowers = texture(texGrassFlowers, mirrorUv(uv + vec2(0.71, 0.47))).rgb;
	float n1 = valueNoise(sp * 0.13 + vec2(4.1, 2.7));
	float n2 = valueNoise(sp * 0.13 + vec2(17.3, 21.9));
	vec3 color = mix(plain, tufts, smoothstep(0.42, 0.78, n1) * 0.72);
	color = mix(color, flowers, smoothstep(0.60, 0.90, n2) * 0.40);
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	return mix(vec3(luma), color, 1.10) * 0.86;
}

// 碎石（砖石路/石阶/石板地/石桥）按区域换石料大小：低频噪声切成大块区域，
// 同一区域内石料尺寸固定；跨区域时用一条窄带把两种尺寸交叉淡入淡出，避免硬接缝。
vec3 cobbleColor(vec2 sp, vec2 baseUv, vec2 offset, float mul) {
	float n = valueNoise(sp * 0.055 + vec2(regionSeed, regionSeed * 1.7) + vec2(13.7, 4.9));
	float kSmall = smoothstep(0.655, 0.705, n);
	float kLarge = 1.0 - smoothstep(0.295, 0.345, n);
	vec3 col = texture(texPathCobble, mirrorUv(baseUv + offset)).rgb;
	if (kSmall > 0.002) {
		col = mix(col, texture(texPathCobble, mirrorUv(baseUv * 3.7 + offset)).rgb, kSmall);
	}
	if (kLarge > 0.002) {
		col = mix(col, texture(texPathCobble, mirrorUv(baseUv * 0.68 + offset)).rgb, kLarge);
	}
	return col * mul;
}

vec3 terrainColor(int t, vec2 sp, vec2 uv) {
	if (t == 0) {
		return grassColor(sp, uv);
	} else if (t == 1) {
		return texture(texDirt, mirrorUv(uv + vec2(0.17, 0.33))).rgb * 0.98;
	} else if (t == 2) {
		vec3 forest = texture(texForest, mirrorUv(uv + vec2(0.53, 0.11))).rgb;
		float luma = dot(forest, vec3(0.299, 0.587, 0.114));
		return mix(vec3(luma), forest, 1.08) * 0.84;
	} else if (t == 3) {
		float tt = TIME;
		vec2 flow = uv + vec2(tt * 0.022, tt * 0.009);
		flow += vec2(sin(sp.y * 0.8 + tt * 0.9), cos(sp.x * 0.7 + tt * 0.8)) * 0.020;
		vec3 water = texture(texWater, mirrorUv(flow + vec2(0.23, 0.67))).rgb;
		vec2 flow2 = uv + vec2(-tt * 0.013, tt * 0.018);
		vec3 water2 = texture(texWater, mirrorUv(flow2 + vec2(0.71, 0.19))).rgb;
		water = mix(water, water2, 0.35);
		float ripple = sin(sp.x * 1.4 + sp.y * 0.9 + tt * 1.7) * 0.5 + 0.5;
		water += vec3(0.025, 0.045, 0.06) * ripple;
		return water * 0.96;
	} else if (t == 4) {
		return texture(texRock, mirrorUv(uv + vec2(0.41, 0.59))).rgb * 0.92;
	} else if (t == 5) {
		return texture(texPathDirt, mirrorUv(uv + vec2(0.13, 0.41))).rgb;
	} else if (t == 6) {
		return cobbleColor(sp, uv, vec2(0.71, 0.23), 0.96);
	} else if (t == 7) {
		return cobbleColor(sp, uv, vec2(0.33, 0.77), 0.86);
	} else if (t == 8) {
		return cobbleColor(sp, uv, vec2(0.57, 0.19), 1.04);
	} else if (t == 9) {
		return cobbleColor(sp, uv, vec2(0.47, 0.61), 0.90);
	} else if (t == 10) {
		return texture(texRuin, mirrorUv(uv + vec2(0.29, 0.61))).rgb * 0.94;
	} else if (t == 11) {
		vec3 lava = texture(texLava, mirrorUv(uv + vec2(0.19, 0.43))).rgb;
		// 熔岩缝微微呼吸，免得整块地像一张静止贴图。
		float pulse = 0.92 + 0.08 * sin(TIME * 1.1 + sp.x * 0.35 + sp.y * 0.27);
		return lava * pulse;
	}
	return texture(texDirt, mirrorUv(uv + vec2(0.17, 0.33))).rgb * 1.06;
}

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
	float warpX = (valueNoise(cell * 0.33 + vec2(3.7, 9.1)) - 0.5) * warpAmount
		+ (valueNoise(cell * 0.85 + vec2(17.3, 4.2)) - 0.5) * warpAmount * 0.35;
	float warpY = (valueNoise(cell * 0.33 + vec2(31.7, 11.3)) - 0.5) * warpAmount
		+ (valueNoise(cell * 0.85 + vec2(7.1, 19.2)) - 0.5) * warpAmount * 0.35;
	vec2 sp = cell + vec2(warpX, warpY);
	vec2 base = floor(sp + 0.5);

	// 纹理坐标：4 格一个重复；旋转 24° 并用低频噪声偏移，打散与格子的对齐。
	vec2 uv = sp / texCells;
	float ca = cos(0.42);
	float sa = sin(0.42);
	uv = vec2(uv.x * ca - uv.y * sa, uv.x * sa + uv.y * ca);
	uv += vec2(
		valueNoise(sp * 0.07 + vec2(3.1, 9.7)),
		valueNoise(sp * 0.07 + vec2(17.7, 5.3))
	) * 0.35;

	vec3 acc = vec3(0.0);
	float sumW = 0.0;
	float waterWeight = 0.0;
	float scorchWeight = 0.0;
	// 3×3 与 5×5 逐位等价：base 取 floor(sp+0.5)，±2 偏移的格距恒 ≥1.5 > blendRadius 1.45，权重恒 0，从不参与累计。
	for (int dx = -1; dx <= 1; dx++) {
		for (int dy = -1; dy <= 1; dy++) {
			vec2 neighbor = base + vec2(float(dx), float(dy));
			float d = length(sp - neighbor);
			float w = clamp(1.0 - d / blendRadius, 0.0, 1.0);
			w = w * w * (3.0 - 2.0 * w);
			if (w <= 0.0001) {
				continue;
			}
			vec4 neighborType = typeSample(neighbor);
			int t = int(floor(neighborType.r * 255.0 + 0.5));
			if (t == 3) {
				waterWeight += w;
			} else {
				scorchWeight += neighborType.g * w;
			}
			acc += terrainColor(t, sp, uv) * w;
			sumW += w;
		}
	}
	vec3 color = acc / max(sumW, 0.0001) * brightness;
	// 水岸白线：水权重约 0.5 的位置就是水陆交界，噪声让线沿岸摆动。
	float waterRatio = waterWeight / max(sumW, 0.0001);
	float shoreWobble = (valueNoise(sp * 2.2 + vec2(11.0, 5.0)) - 0.5) * 0.10;
	float shoreEdge = abs(waterRatio - 0.5 + shoreWobble);
	// 白边按屏幕像素收带宽：拉近拉远都是一条清晰的海岸线，不会随格子忽粗忽细。
	float shoreBand = clamp(fwidth(waterRatio) * 2.0, 0.010, 0.050);
	float foam = 1.0 - smoothstep(shoreBand * 0.25, shoreBand, shoreEdge);
	foam *= 0.86 + 0.14 * (0.5 + 0.5 * sin(TIME * 1.3 + sp.x * 0.6 + sp.y * 0.4));
	color = mix(color, vec3(0.95, 0.98, 1.0), foam * 0.80);
	// 路面只画在自己那一格里，边缘收窄——路是“小径”，不像铺开的路面。
	int centerType = typeAt(base);
	if (centerType >= 5 && centerType <= 9) {
		vec3 pathColor = terrainColor(centerType, sp, uv);
		float l1 = abs(sp.x - base.x) + abs(sp.y - base.y);
		float pathMask = 1.0 - smoothstep(0.40, 0.50, l1);
		color = mix(color, pathColor, pathMask);
	}
	// 焦痕沿与地形相同的扰动坐标和权重融合，只压暗陆地，水面和岸线保持原样。
	float scorchRatio = scorchWeight / max(sumW, 0.0001);
	float landMask = 1.0 - smoothstep(0.0, 0.5, waterRatio);
	scorchRatio *= landMask * (1.0 - foam);
	if (scorchRatio > 0.001) {
		// 焦土用龟裂炭化贴图，受光比地面略低；再叠一点低频明暗，免得整片像一张平贴图。
		vec3 scorch = texture(texScorch, mirrorUv(uv * 1.15 + vec2(0.31, 0.53))).rgb;
		float ember = valueNoise(cell * 0.55 + vec2(6.3, 14.1));
		scorch *= 0.86 + ember * 0.28;
		color = mix(color, scorch, clamp(scorchRatio, 0.0, 1.0));
	}
	COLOR = vec4(color, 1.0);
}
