shader_type canvas_item;

// ============================================================================
// TerrainRelief 地形起伏着色器：台顶 / 崖壁 / 石阶 / 山坡 / 崖沿 / 崖脚投影 / 土坡
//
// 所有面混在一个网格里，用顶点色区分种类（顶点色不是拿来上色的）。
// 只用 0 / 0.125 / 0.25 / 0.5 / 1 这几个定值，不怕引擎对顶点色做色彩空间转换：
//   COLOR.r = 0     台顶 / 坡面 / 石阶面         UV = (fx, fy) 格坐标
//          COLOR.b = 1   石阶格里的梯道（画台阶纹）；石阶格其余的部分是两侧肩台，顶点色 b = 0，画普通地面
//   COLOR.r = 0.125 土坡带                      UV = (fx, fy) 格坐标
//          COLOR.g = 坡度（0 平 … 1 最陡）      COLOR.b = 受光系数 / 2      COLOR.a = 0 坡肩 … 1 坡脚
//   COLOR.r = 0.25  崖沿窄带                    UV = 取台顶颜色用的格坐标
//          COLOR.g = 0 贴着崖沿 … 1 带的另一头
//          COLOR.b = 0   台顶内侧的深色边，外缘带墨线（背面，看不见崖壁的崖沿）
//                   0.5 台顶内侧的深色边，不带墨线（正面，墨线画在草皮上）
//                   1   悬挑在崖壁上方的草皮，外缘一条起伏的墨线
//   COLOR.r = 0.5   崖壁 / 崖脚投影带           UV = (受光系数, 崖高 / 2048)
//          COLOR.g = (t + 1) / 2，t = 1 崖沿 … 0 崖脚，< 0 是崖脚投影带
//          COLOR.b = 崖脚底下是不是水
//          COLOR.a = 这一面草皮的厚度 / 64（崖壁顶上的阴影从草皮下面开始；坡道侧壁的草皮更厚）
// 每个深度条带一个 MeshInstance2D，条带节点的 y 就是排序键，节点 x 恒为 0，
// 所以片元的局部 x 减去原点偏移就是世界 x。
//
// 崖沿不是笔直的格边：TerrainRelief.gd 把每条格边细分后按噪声摆动，凸角切圆，凹角补圆。
// 这里的着色只跟着传进来的顶点走，不假设崖沿是直线。
//
// 台顶的地表观感从项目现有的 Assets/Resources/Shaders/IsoGround.gdshader 移植，
// 参数由 TerrainRelief.bind_ground() 从地面材质拷过来，台顶和脚下地面就能连成一片。
// ============================================================================

// ---- 地表观感（与 IsoGround.gdshader 同名同义）----
uniform sampler2D typeMap : repeat_disable, filter_nearest;
uniform vec2 mapSize = vec2(64.0, 64.0);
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

// ---- 起伏数据（R = 层级，G = 坡道码；由 TerrainRelief.gd 每次重建时上传）----
uniform sampler2D reliefMap : repeat_disable, filter_nearest;
uniform vec2 reliefSize = vec2(64.0, 64.0);
uniform float rise = 88.0;

// ---- 崖壁素材 ----
uniform sampler2D wallTex : repeat_enable, filter_linear_mipmap;
uniform vec2 wallTexSize = vec2(1024.0, 512.0);
// x = 崖沿带高度  y = 主体纵向平铺周期  z = 崖脚带高度（与 build_textures.py 的分区一致）
uniform vec4 wallZones = vec4(64.0, 384.0, 64.0, 0.0);
uniform vec3 wallTint = vec3(1.0, 1.0, 1.0);
uniform float lipPx = 8.0;         // 崖沿草皮往下悬挑的厚度（屏幕竖向像素）
uniform float outlinePx = 2.6;     // 崖沿黑墨线粗细
uniform float rimPx = 9.0;         // 崖沿内侧台顶的深绿边宽度
uniform vec3 inkColor = vec3(0.055, 0.043, 0.028);
uniform float shadeX = 0.84;       // +x 面朝屏幕右下，背光
uniform float shadeY = 0.95;       // +y 面朝屏幕左下
uniform float skirtPx = 16.0;      // 崖脚投影带高度
uniform float skirtStrength = 0.55;

// ---- 山坡：四个朝向的受光（光从屏幕左上来）----
uniform float slopeShadePx = 0.86;
uniform float slopeShadePy = 0.94;
uniform float slopeShadeNx = 1.10;
uniform float slopeShadeNy = 1.04;

// ---- 石阶 ----
uniform float stairSteps = 4.0;
uniform vec3 stairTread = vec3(0.80, 0.77, 0.70);
uniform vec3 stairRiser = vec3(0.50, 0.46, 0.40);

varying vec2 vUv;
varying vec2 vLocal;
varying float vCat;    // 0 台顶  0.2 土坡带  0.5 崖沿窄带  1 崖壁 / 崖脚投影带
varying float vAux;    // 窄带：0 贴着崖沿 → 1 另一头；崖壁：(t + 1) / 2；土坡带：坡度
varying float vFlag;   // 窄带：0 / 0.5 / 1 = 带的种类；崖壁：崖脚下是不是水；台顶：1 = 石阶的梯道；土坡带：受光系数 / 2
varying float vLip;    // 草皮厚度（像素）= 顶点色 alpha * 64；土坡带里是 0 坡肩 … 1 坡脚 乘 64

// ---------------------------------------------------------------------------
// 噪声与地表（移植自 IsoGround.gdshader）
// ---------------------------------------------------------------------------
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
		float pulse = 0.92 + 0.08 * sin(TIME * 1.1 + sp.x * 0.35 + sp.y * 0.27);
		return lava * pulse;
	}
	return texture(texDirt, mirrorUv(uv + vec2(0.17, 0.33))).rgb * 1.06;
}

// 某个连续格坐标处的地表颜色，算法与 IsoGround.gdshader 的 fragment() 一致。
vec3 groundColor(vec2 cell) {
	float warpX = (valueNoise(cell * 0.33 + vec2(3.7, 9.1)) - 0.5) * warpAmount
		+ (valueNoise(cell * 0.85 + vec2(17.3, 4.2)) - 0.5) * warpAmount * 0.35;
	float warpY = (valueNoise(cell * 0.33 + vec2(31.7, 11.3)) - 0.5) * warpAmount
		+ (valueNoise(cell * 0.85 + vec2(7.1, 19.2)) - 0.5) * warpAmount * 0.35;
	vec2 sp = cell + vec2(warpX, warpY);
	vec2 base = floor(sp + 0.5);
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
	float waterRatio = waterWeight / max(sumW, 0.0001);
	float shoreWobble = (valueNoise(sp * 2.2 + vec2(11.0, 5.0)) - 0.5) * 0.10;
	float shoreEdge = abs(waterRatio - 0.5 + shoreWobble);
	float shoreBand = clamp(fwidth(waterRatio) * 2.0, 0.010, 0.050);
	float foam = 1.0 - smoothstep(shoreBand * 0.25, shoreBand, shoreEdge);
	foam *= 0.86 + 0.14 * (0.5 + 0.5 * sin(TIME * 1.3 + sp.x * 0.6 + sp.y * 0.4));
	color = mix(color, vec3(0.95, 0.98, 1.0), foam * 0.80);
	int centerType = typeAt(base);
	if (centerType >= 5 && centerType <= 9) {
		vec3 pathColor = terrainColor(centerType, sp, uv);
		float l1 = abs(sp.x - base.x) + abs(sp.y - base.y);
		float pathMask = 1.0 - smoothstep(0.40, 0.50, l1);
		color = mix(color, pathColor, pathMask);
	}
	// 焦痕与 IsoGround 同一套算法：沿扰动坐标和权重融合，只压暗陆地，水面和岸线保持原样。
	float scorchRatio = scorchWeight / max(sumW, 0.0001);
	float landMask = 1.0 - smoothstep(0.0, 0.5, waterRatio);
	scorchRatio *= landMask * (1.0 - foam);
	if (scorchRatio > 0.001) {
		vec3 scorch = texture(texScorch, mirrorUv(uv * 1.15 + vec2(0.31, 0.53))).rgb;
		float ember = valueNoise(cell * 0.55 + vec2(6.3, 14.1));
		scorch *= 0.86 + ember * 0.28;
		color = mix(color, scorch, clamp(scorchRatio, 0.0, 1.0));
	}
	return color;
}

// ---------------------------------------------------------------------------
// 起伏数据
// ---------------------------------------------------------------------------
// 格子数据：x = 层级，y = 坡道码。地图之外一律当成 0 层平地。
vec2 reliefData(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), reliefSize - vec2(1.0));
	vec4 texel = texelFetch(reliefMap, ivec2(safe), 0);
	return vec2(floor(texel.r * 255.0 + 0.5), floor(texel.g * 255.0 + 0.5));
}

// 坡道格内顺坡进度：0 = 低边 … 1 = 高边（l = p - cell）
float rampT(vec2 l, int r) {
	if (r == 1) {
		return 0.5 - l.x;
	}
	if (r == 2) {
		return l.x + 0.5;
	}
	if (r == 3) {
		return 0.5 - l.y;
	}
	return l.y + 0.5;
}

// 格子 cell 的表面在点 p 处的高度（世界像素）。
// 石阶跨一格正好升一层；山坡由 n 格接成一道，每格只升 1/n 层（码的第 4-5 位是格序号，第 6-7 位是 n - 1）。
float cellZ(vec2 data, vec2 p, vec2 cell) {
	float z = data.x * rise;
	int code = int(data.y);
	int r = code & 7;
	if (r == 0) {
		return z;
	}
	int k = (code >> 4) & 3;
	float n = float(((code >> 6) & 3) + 1);
	if ((code & 8) != 0) {
		k = 0;
		n = 1.0;
	}
	return z - rise + rise * (float(k) + rampT(p - cell, r)) / n;
}

// ---------------------------------------------------------------------------
// 台顶
// ---------------------------------------------------------------------------
// 平台的顶面：和脚下地面同一套地表颜色。
// 崖沿内侧的深色边是一条单独的窄带（TerrainRelief.gd 沿着弯曲的崖沿发出来），这里不画。
vec3 flatTopColor(vec2 p) {
	return groundColor(p);
}

// 石阶：t = 0 低边 … 1 高边，沿阶向切出踏面 / 踢面。
// 只画在梯道条带上（TerrainRelief.gd 给梯道的顶点标了 COLOR.b = 1），石阶格两侧的肩台是平地。
// 踢面朝镜头时（向 -x / -y 方向爬升）画亮踏面 + 暗踢面；背对镜头时只看得到一级级踏面。
vec3 stairColor(float t, int r, vec2 p) {
	// 台阶线自然化: 两层噪声轻推级线位置, 两端渐收保持与相邻格对齐
	float wob = (valueNoise(p * vec2(0.62, 0.50) + vec2(13.1, 7.3)) - 0.5) * 0.13
		+ (valueNoise(p * vec2(2.10, 1.70) + vec2(4.7, 9.1)) - 0.5) * 0.045;
	wob *= smoothstep(0.0, 0.16, t) * smoothstep(1.0, 0.86, t);
	float q = (t + wob) * stairSteps;
	float f = fract(q);
	float fw = max(fwidth(q), 1.0e-4);
	float grain = 0.94 + 0.12 * valueNoise(p * 2.6);
	vec3 tread = stairTread * grain;
	if (r == 1 || r == 3) {
		vec3 col = mix(tread, stairRiser * grain, step(0.5, f));
		// 鼻线：踏面前缘（级线处）
		float e = min(f, 1.0 - f);
		col = mix(col, inkColor, 1.0 - smoothstep(fw * 0.8, fw * 1.8, e));
		// 踢面底部（和下一级踏面的内角）压暗
		col *= 1.0 - 0.22 * smoothstep(0.68, 0.5, f) * step(0.5, f);
		return col;
	}
	float e = min(f, 1.0 - f);
	vec3 col = tread;
	col = mix(col, inkColor, 1.0 - smoothstep(fw * 0.7, fw * 1.6, e));
	// 级线正下方（低一级踏面靠里的内角）压暗
	col *= 1.0 - 0.20 * smoothstep(0.74, 1.0, f);
	return col;
}

// 山坡：地表色按朝向受光，加顺坡短笔触，坡顶亮边，坡脚暗线。
vec3 slopeColor(vec2 p, vec2 c, vec2 l, float t, int r) {
	float shade = slopeShadeNy;
	if (r == 1) {
		shade = slopeShadePx;
	} else if (r == 2) {
		shade = slopeShadeNx;
	} else if (r == 3) {
		shade = slopeShadePy;
	}
	vec3 col = groundColor(p) * shade;

	// 坡面自己的坐标：across 沿等高线，down 顺坡向下，单位是屏幕像素
	float across = (r <= 2) ? l.y : l.x;
	vec2 sp = vec2(across * (1.118034 * halfW), (1.0 - t) * (3.6055513 * halfH));
	vec2 cellSize = vec2(26.0, 20.0);
	vec2 g2 = floor(sp / cellSize);
	vec2 f2 = sp / cellSize - g2;
	float h1 = hash01(g2 + vec2(3.1, 7.7));
	float h2 = hash01(g2 + vec2(17.3, 2.9));
	float h3 = hash01(g2 + vec2(29.7, 11.1));
	vec2 rel = (f2 - vec2(0.12 + 0.72 * h1, 0.08 + 0.30 * h2)) * cellSize;
	vec2 dirPx = normalize(vec2((h3 - 0.5) * 0.35, 1.0) * cellSize);
	float alongPx = dot(rel, dirPx);
	float dist = length(rel - dirPx * clamp(alongPx, 0.0, (0.34 + 0.40 * h3) * cellSize.y));
	float stroke = (1.0 - smoothstep(0.6, 1.6, dist)) * step(h2, 0.78);
	col = mix(col, col * vec3(0.60, 0.64, 0.52), stroke * 0.55);

	col *= 1.0 + 0.12 * smoothstep(0.80, 1.0, t);
	col *= 1.0 - 0.30 * smoothstep(0.075, 0.0, t);
	return col;
}

// 土坡带 -- 崖沿画成土坡的格子，台面弧形顺到地面的那一圈坡（没有草皮和墨线）。
// steep：0 平 … 1 最陡；shade：这一点的受光系数；t：0 坡肩 … 1 坡脚。
vec3 bankColor(vec2 p, float steep, float shade, float t) {
	vec3 grass = groundColor(p);
	float s = clamp(steep, 0.0, 1.0);
	// 越陡越露出土；坡肩和坡脚还是草，和台面、脚下地面都接得上
	vec3 dirt = texture(texDirt, mirrorUv(p / texCells + vec2(0.17, 0.33))).rgb * 0.98;
	vec3 col = mix(grass, dirt, smoothstep(0.12, 0.70, s) * 0.62);
	// 平的地方不受光影响，越陡越按朝向受光
	col *= mix(1.0, shade * 2.0, s);
	// 坡脚接地的一道淡影，到地面时已经散掉
	col *= 1.0 - 0.12 * smoothstep(0.55, 0.80, t) * (1.0 - smoothstep(0.80, 1.0, t));
	return col;
}

// 台顶任意一点的颜色：按格子数据分派到 平顶 / 石阶 / 山坡。
// flight：这一点在不在石阶的梯道上；不在的话石阶格也画平顶（肩台）。
vec3 topColor(vec2 p, bool flight) {
	vec2 c = floor(p + 0.5);
	vec2 data = reliefData(c);
	int code = int(data.y);
	int r = code & 7;
	if (r == 0) {
		return flatTopColor(p);
	}
	vec2 l = p - c;
	float t = rampT(l, r);
	if ((code & 8) != 0) {
		return flight ? stairColor(t, r, p) : flatTopColor(p);
	}
	// 山坡可能由好几格接成一道：把格内进度换算成整道坡的进度，亮边 / 坡脚暗线 / 笔触才不会在格子接缝处断开
	float whole = (float((code >> 4) & 3) + t) / float(((code >> 6) & 3) + 1);
	return slopeColor(p, c, l, whole, r);
}

// ---------------------------------------------------------------------------
// 崖壁
// ---------------------------------------------------------------------------
// 采样崖壁贴图：上端锚定崖沿，下端锚定崖脚；比贴图还高的崖面中段循环主体。
vec3 wallSample(float u, float dep, float h) {
	float texH = wallTexSize.y;
	float uvx = u / wallTexSize.x;
	if (h <= texH) {
		float m = smoothstep(h * 0.40, h * 0.60, dep);
		vec3 a = texture(wallTex, vec2(uvx, dep / texH)).rgb;
		vec3 b = texture(wallTex, vec2(uvx, (texH - (h - dep)) / texH)).rgb;
		return mix(a, b, m);
	}
	float zoneTop = wallZones.x;
	float zoneBase = wallZones.z;
	float period = wallZones.y;
	float pm = (dep - zoneTop) / period;
	float fa = fract(pm);
	float fb = fract(pm + 0.5);
	float wab = abs(fa * 2.0 - 1.0);
	vec3 mid = mix(
		texture(wallTex, vec2(uvx, (zoneTop + fa * period) / texH)).rgb,
		texture(wallTex, vec2(uvx, (zoneTop + fb * period) / texH)).rgb,
		wab);
	vec3 col = texture(wallTex, vec2(uvx, dep / texH)).rgb;
	col = mix(col, mid, smoothstep(zoneTop - 20.0, zoneTop + 20.0, dep));
	col = mix(col, texture(wallTex, vec2(uvx, (texH - (h - dep)) / texH)).rgb,
		smoothstep(h - zoneBase - 20.0, h - zoneBase + 20.0, dep));
	return col;
}

// 崖沿窄带。mode 0 = 台顶内侧的深色边，外缘带墨线（背面，看不见崖壁的崖沿）
//               1 = 台顶内侧的深色边，不带墨线（正面，墨线画在草皮上）
//               2 = 悬挑在崖壁上方的草皮，外缘附近一条起伏的墨线
// v：0 贴着崖沿 … 1 带的另一头
vec3 stripColor(vec2 q, float v, int mode) {
	vec3 col = topColor(q, false);
	float xRel = vLocal.x - originOffset.x;
	float fw = max(fwidth(v), 1.0e-4);
	if (mode == 2) {
		// 墨线离草皮外缘多远（像素）沿崖沿慢慢起伏，像手绘的一笔；草皮厚度由顶点带进来
		float lip = max(vLip, 1.0);
		float wave = 2.2 * sin(xRel * 0.041 + 1.2 * sin(xRel * 0.0157 + 0.6))
			+ 0.9 * sin(xRel * 0.10 + 2.0);
		float pos = (1.0 - v) * lip;                  // 距外缘的像素
		float ink = smoothstep(wave - fw * lip, wave, pos)
			* (1.0 - smoothstep(wave + outlinePx - fw * lip, wave + outlinePx, pos));
		col *= 1.0 - 0.16 * v;
		return mix(col, inkColor, ink);
	}
	float pos = v * rimPx;                          // 距崖沿的像素
	col *= mix(vec3(0.62, 0.70, 0.56), vec3(1.0), smoothstep(0.0, rimPx, pos));
	if (mode == 0) {
		float ink = 1.0 - smoothstep(outlinePx - fw * rimPx, outlinePx, pos);
		col = mix(col, inkColor, ink);
	}
	return col;
}

// 崖壁（t：1 崖沿 → 0 崖脚）和崖脚投影带（t < 0）。
// shade 是这一面的受光系数，h 是这一段的崖高，都由顶点插值而来，不依赖崖沿的形状。
vec4 wallColor(float shade, float h, float t, bool isWater) {
	float xRel = vLocal.x - originOffset.x;
	if (t < 0.0) {
		float k = clamp(-t, 0.0, 1.0);
		float a = (1.0 - smoothstep(0.0, 1.0, k)) * skirtStrength;
		vec3 sc = vec3(0.05, 0.045, 0.03);
		if (isWater) {
			sc = vec3(0.04, 0.11, 0.13);
			a *= 0.8;
		}
		return vec4(sc, a);
	}
	float dep = (1.0 - t) * h;
	vec3 col = wallSample(xRel, dep, h) * wallTint * shade;
	// 崖沿下面一道软阴影，再把崖脚压暗接地。
	// 阴影从草皮底下开始；矮墙（坡道侧壁的尖角那一头）两道暗区按崖高缩短，免得整段发黑
	float lip = max(vLip, 1.0);
	float below = max(dep - lip - outlinePx, 0.0);
	float shadeLen = max(min(11.0, h - lip - outlinePx), 1.0);
	float footLen = min(10.0, h * 0.35);
	col *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, shadeLen, below));
	col *= 1.0 - 0.40 * smoothstep(h - footLen, h - 0.5, dep);
	if (isWater) {
		float foam = smoothstep(h - 7.0, h - 4.0, dep) * (1.0 - smoothstep(h - 1.5, h + 0.5, dep));
		foam *= 0.55 + 0.45 * valueNoise(vec2(xRel * 0.12, 1.7 + TIME * 0.5));
		col = mix(col, vec3(0.95, 0.98, 1.0), foam * 0.85);
	}
	return vec4(col, 1.0);
}

void vertex() {
	vUv = UV;
	vLocal = VERTEX;
	// 0 台顶  0.2 土坡带  0.5 崖沿窄带  1 崖壁 / 崖脚投影带
	vCat = step(0.0625, COLOR.r) * 0.2 + step(0.1875, COLOR.r) * 0.3 + step(0.375, COLOR.r) * 0.5;
	vAux = COLOR.g;
	vFlag = COLOR.b;
	vLip = COLOR.a * 64.0;
}

void fragment() {
	if (vCat < 0.1) {
		COLOR = vec4(topColor(vUv, vFlag > 0.5), 1.0);
	} else if (vCat < 0.35) {
		COLOR = vec4(bankColor(vUv, vAux, vFlag, clamp(vLip / 64.0, 0.0, 1.0)), 1.0);
	} else if (vCat < 0.75) {
		COLOR = vec4(stripColor(vUv, vAux, int(vFlag * 2.0 + 0.5)), 1.0);
	} else {
		COLOR = wallColor(vUv.x, vUv.y * 2048.0, vAux * 2.0 - 1.0, vFlag > 0.5);
	}
}
