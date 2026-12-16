shader_type canvas_item;

// ============================================================================
// TerrainRelief 地形起伏着色器：台顶 / 崖壁 / 石阶 / 山坡 / 崖沿 / 崖脚投影
//
// 所有面混在一个网格里，用顶点色区分种类（顶点色不是拿来上色的）。
// 只用 0 / 0.25 / 0.5 / 1 这几个定值，不怕引擎对顶点色做色彩空间转换：
//   COLOR.r = 0     台顶 / 坡面 / 石阶面         UV = (fx, fy) 格坐标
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
uniform sampler2D type_map : repeat_disable, filter_nearest;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 origin_offset = vec2(5632.0, 44.0);
uniform float half_w = 88.0;
uniform float half_h = 44.0;

uniform sampler2D tex_grass_plain : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_grass_tufts : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_grass_flowers : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_dirt : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_forest : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_rock : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_water : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_path_dirt : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_path_cobble : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_ruin : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_lava : repeat_enable, filter_linear_mipmap;

uniform float tex_cells = 4.0;
uniform float blend_radius = 1.45;
uniform float warp_amount = 0.75;
uniform float brightness = 1.0;
uniform float region_seed = 0.0;

// ---- 起伏数据（R = 层级，G = 坡道码；由 TerrainRelief.gd 每次重建时上传）----
uniform sampler2D relief_map : repeat_disable, filter_nearest;
uniform vec2 relief_size = vec2(64.0, 64.0);
uniform float rise = 88.0;

// ---- 崖壁素材 ----
uniform sampler2D wall_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 wall_tex_size = vec2(1024.0, 512.0);
// x = 崖沿带高度  y = 主体纵向平铺周期  z = 崖脚带高度（与 build_textures.py 的分区一致）
uniform vec4 wall_zones = vec4(64.0, 384.0, 64.0, 0.0);
uniform vec3 wall_tint = vec3(1.0, 1.0, 1.0);
uniform float lip_px = 8.0;         // 崖沿草皮往下悬挑的厚度（屏幕竖向像素）
uniform float outline_px = 2.6;     // 崖沿黑墨线粗细
uniform float rim_px = 9.0;         // 崖沿内侧台顶的深绿边宽度
uniform vec3 ink_color = vec3(0.055, 0.043, 0.028);
uniform float shade_x = 0.84;       // +x 面朝屏幕右下，背光
uniform float shade_y = 0.95;       // +y 面朝屏幕左下
uniform float skirt_px = 16.0;      // 崖脚投影带高度
uniform float skirt_strength = 0.55;

// ---- 山坡：四个朝向的受光（光从屏幕左上来）----
uniform float slope_shade_px = 0.86;
uniform float slope_shade_py = 0.94;
uniform float slope_shade_nx = 1.10;
uniform float slope_shade_ny = 1.04;

// ---- 石阶 ----
uniform float stair_steps = 4.0;
uniform vec3 stair_tread = vec3(0.80, 0.77, 0.70);
uniform vec3 stair_riser = vec3(0.50, 0.46, 0.40);

varying vec2 v_uv;
varying vec2 v_local;
varying float v_cat;    // 0 台顶  0.25 崖沿窄带  0.5 崖壁 / 崖脚投影带
varying float v_aux;    // 窄带：0 贴着崖沿 → 1 另一头；崖壁：(t + 1) / 2
varying float v_flag;   // 窄带：0 / 0.5 / 1 = 带的种类；崖壁：崖脚下是不是水
varying float v_lip;    // 草皮厚度（像素）= 顶点色 alpha * 64

// ---------------------------------------------------------------------------
// 噪声与地表（移植自 IsoGround.gdshader）
// ---------------------------------------------------------------------------
float hash01(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash01(i);
	float b = hash01(i + vec2(1.0, 0.0));
	float c = hash01(i + vec2(0.0, 1.0));
	float d = hash01(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 mirror_uv(vec2 uv) {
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

int type_at(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), map_size - vec2(1.0));
	return int(floor(texture(type_map, (safe + vec2(0.5)) / map_size).r * 255.0 + 0.5));
}

vec3 grass_color(vec2 sp, vec2 uv) {
	vec3 plain = texture(tex_grass_plain, mirror_uv(uv)).rgb;
	vec3 tufts = texture(tex_grass_tufts, mirror_uv(uv + vec2(0.37, 0.21))).rgb;
	vec3 flowers = texture(tex_grass_flowers, mirror_uv(uv + vec2(0.71, 0.47))).rgb;
	float n1 = value_noise(sp * 0.13 + vec2(4.1, 2.7));
	float n2 = value_noise(sp * 0.13 + vec2(17.3, 21.9));
	vec3 color = mix(plain, tufts, smoothstep(0.42, 0.78, n1) * 0.72);
	color = mix(color, flowers, smoothstep(0.60, 0.90, n2) * 0.40);
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	return mix(vec3(luma), color, 1.10) * 0.86;
}

vec3 cobble_color(vec2 sp, vec2 base_uv, vec2 offset, float mul) {
	float n = value_noise(sp * 0.055 + vec2(region_seed, region_seed * 1.7) + vec2(13.7, 4.9));
	float k_small = smoothstep(0.655, 0.705, n);
	float k_large = 1.0 - smoothstep(0.295, 0.345, n);
	vec3 col = texture(tex_path_cobble, mirror_uv(base_uv + offset)).rgb;
	if (k_small > 0.002) {
		col = mix(col, texture(tex_path_cobble, mirror_uv(base_uv * 3.7 + offset)).rgb, k_small);
	}
	if (k_large > 0.002) {
		col = mix(col, texture(tex_path_cobble, mirror_uv(base_uv * 0.68 + offset)).rgb, k_large);
	}
	return col * mul;
}

vec3 terrain_color(int t, vec2 sp, vec2 uv) {
	if (t == 0) {
		return grass_color(sp, uv);
	} else if (t == 1) {
		return texture(tex_dirt, mirror_uv(uv + vec2(0.17, 0.33))).rgb * 0.98;
	} else if (t == 2) {
		vec3 forest = texture(tex_forest, mirror_uv(uv + vec2(0.53, 0.11))).rgb;
		float luma = dot(forest, vec3(0.299, 0.587, 0.114));
		return mix(vec3(luma), forest, 1.08) * 0.84;
	} else if (t == 3) {
		float tt = TIME;
		vec2 flow = uv + vec2(tt * 0.022, tt * 0.009);
		flow += vec2(sin(sp.y * 0.8 + tt * 0.9), cos(sp.x * 0.7 + tt * 0.8)) * 0.020;
		vec3 water = texture(tex_water, mirror_uv(flow + vec2(0.23, 0.67))).rgb;
		vec2 flow2 = uv + vec2(-tt * 0.013, tt * 0.018);
		vec3 water2 = texture(tex_water, mirror_uv(flow2 + vec2(0.71, 0.19))).rgb;
		water = mix(water, water2, 0.35);
		float ripple = sin(sp.x * 1.4 + sp.y * 0.9 + tt * 1.7) * 0.5 + 0.5;
		water += vec3(0.025, 0.045, 0.06) * ripple;
		return water * 0.96;
	} else if (t == 4) {
		return texture(tex_rock, mirror_uv(uv + vec2(0.41, 0.59))).rgb * 0.92;
	} else if (t == 5) {
		return texture(tex_path_dirt, mirror_uv(uv + vec2(0.13, 0.41))).rgb;
	} else if (t == 6) {
		return cobble_color(sp, uv, vec2(0.71, 0.23), 0.96);
	} else if (t == 7) {
		return cobble_color(sp, uv, vec2(0.33, 0.77), 0.86);
	} else if (t == 8) {
		return cobble_color(sp, uv, vec2(0.57, 0.19), 1.04);
	} else if (t == 9) {
		return cobble_color(sp, uv, vec2(0.47, 0.61), 0.90);
	} else if (t == 10) {
		return texture(tex_ruin, mirror_uv(uv + vec2(0.29, 0.61))).rgb * 0.94;
	} else if (t == 11) {
		vec3 lava = texture(tex_lava, mirror_uv(uv + vec2(0.19, 0.43))).rgb;
		float pulse = 0.92 + 0.08 * sin(TIME * 1.1 + sp.x * 0.35 + sp.y * 0.27);
		return lava * pulse;
	}
	return texture(tex_dirt, mirror_uv(uv + vec2(0.17, 0.33))).rgb * 1.06;
}

// 某个连续格坐标处的地表颜色，算法与 IsoGround.gdshader 的 fragment() 一致。
vec3 ground_color(vec2 cell) {
	float warp_x = (value_noise(cell * 0.33 + vec2(3.7, 9.1)) - 0.5) * warp_amount
		+ (value_noise(cell * 0.85 + vec2(17.3, 4.2)) - 0.5) * warp_amount * 0.35;
	float warp_y = (value_noise(cell * 0.33 + vec2(31.7, 11.3)) - 0.5) * warp_amount
		+ (value_noise(cell * 0.85 + vec2(7.1, 19.2)) - 0.5) * warp_amount * 0.35;
	vec2 sp = cell + vec2(warp_x, warp_y);
	vec2 base = floor(sp + 0.5);
	vec2 uv = sp / tex_cells;
	float ca = cos(0.42);
	float sa = sin(0.42);
	uv = vec2(uv.x * ca - uv.y * sa, uv.x * sa + uv.y * ca);
	uv += vec2(
		value_noise(sp * 0.07 + vec2(3.1, 9.7)),
		value_noise(sp * 0.07 + vec2(17.7, 5.3))
	) * 0.35;

	vec3 acc = vec3(0.0);
	float sum_w = 0.0;
	float water_weight = 0.0;
	for (int dx = -1; dx <= 1; dx++) {
		for (int dy = -1; dy <= 1; dy++) {
			vec2 neighbor = base + vec2(float(dx), float(dy));
			float d = length(sp - neighbor);
			float w = clamp(1.0 - d / blend_radius, 0.0, 1.0);
			w = w * w * (3.0 - 2.0 * w);
			if (w <= 0.0001) {
				continue;
			}
			int t = type_at(neighbor);
			if (t == 3) {
				water_weight += w;
			}
			acc += terrain_color(t, sp, uv) * w;
			sum_w += w;
		}
	}
	vec3 color = acc / max(sum_w, 0.0001) * brightness;
	float water_ratio = water_weight / max(sum_w, 0.0001);
	float shore_wobble = (value_noise(sp * 2.2 + vec2(11.0, 5.0)) - 0.5) * 0.10;
	float shore_edge = abs(water_ratio - 0.5 + shore_wobble);
	float shore_band = clamp(fwidth(water_ratio) * 2.0, 0.010, 0.050);
	float foam = 1.0 - smoothstep(shore_band * 0.25, shore_band, shore_edge);
	foam *= 0.86 + 0.14 * (0.5 + 0.5 * sin(TIME * 1.3 + sp.x * 0.6 + sp.y * 0.4));
	color = mix(color, vec3(0.95, 0.98, 1.0), foam * 0.80);
	int center_type = type_at(base);
	if (center_type >= 5 && center_type <= 9) {
		vec3 path_color = terrain_color(center_type, sp, uv);
		float l1 = abs(sp.x - base.x) + abs(sp.y - base.y);
		float path_mask = 1.0 - smoothstep(0.40, 0.50, l1);
		color = mix(color, path_color, path_mask);
	}
	return color;
}

// ---------------------------------------------------------------------------
// 起伏数据
// ---------------------------------------------------------------------------
// 格子数据：x = 层级，y = 坡道码。地图之外一律当成 0 层平地。
vec2 relief_data(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), relief_size - vec2(1.0));
	vec4 texel = texelFetch(relief_map, ivec2(safe), 0);
	return vec2(floor(texel.r * 255.0 + 0.5), floor(texel.g * 255.0 + 0.5));
}

// 坡道格内顺坡进度：0 = 低边 … 1 = 高边（l = p - cell）
float ramp_t(vec2 l, int r) {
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
float cell_z(vec2 data, vec2 p, vec2 cell) {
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
	return z - rise + rise * (float(k) + ramp_t(p - cell, r)) / n;
}

// ---------------------------------------------------------------------------
// 台顶
// ---------------------------------------------------------------------------
// 平台的顶面：和脚下地面同一套地表颜色。
// 崖沿内侧的深色边是一条单独的窄带（TerrainRelief.gd 沿着弯曲的崖沿发出来），这里不画。
vec3 flat_top_color(vec2 p) {
	return ground_color(p);
}

// 石阶：t = 0 低边 … 1 高边，沿阶向切出踏面 / 踢面。
// 踢面朝镜头时（向 -x / -y 方向爬升）画亮踏面 + 暗踢面；背对镜头时只看得到一级级踏面。
vec3 stair_color(float t, int r, vec2 p) {
	float q = t * stair_steps;
	float f = fract(q);
	float fw = max(fwidth(q), 1.0e-4);
	float grain = 0.94 + 0.12 * value_noise(p * 2.6);
	vec3 tread = stair_tread * grain;
	if (r == 1 || r == 3) {
		vec3 col = mix(tread, stair_riser * grain, step(0.5, f));
		// 鼻线：踏面前缘（级线处）
		float e = min(f, 1.0 - f);
		col = mix(col, ink_color, 1.0 - smoothstep(fw * 0.8, fw * 1.8, e));
		// 踢面底部（和下一级踏面的内角）压暗
		col *= 1.0 - 0.22 * smoothstep(0.68, 0.5, f) * step(0.5, f);
		return col;
	}
	float e = min(f, 1.0 - f);
	vec3 col = tread;
	col = mix(col, ink_color, 1.0 - smoothstep(fw * 0.7, fw * 1.6, e));
	// 级线正下方（低一级踏面靠里的内角）压暗
	col *= 1.0 - 0.20 * smoothstep(0.74, 1.0, f);
	return col;
}

// 山坡：地表色按朝向受光，加顺坡短笔触，坡顶亮边，坡脚暗线。
vec3 slope_color(vec2 p, vec2 c, vec2 l, float t, int r) {
	float shade = slope_shade_ny;
	if (r == 1) {
		shade = slope_shade_px;
	} else if (r == 2) {
		shade = slope_shade_nx;
	} else if (r == 3) {
		shade = slope_shade_py;
	}
	vec3 col = ground_color(p) * shade;

	// 坡面自己的坐标：across 沿等高线，down 顺坡向下，单位是屏幕像素
	float across = (r <= 2) ? l.y : l.x;
	vec2 sp = vec2(across * (1.118034 * half_w), (1.0 - t) * (3.6055513 * half_h));
	vec2 cell_size = vec2(26.0, 20.0);
	vec2 g2 = floor(sp / cell_size);
	vec2 f2 = sp / cell_size - g2;
	float h1 = hash01(g2 + vec2(3.1, 7.7));
	float h2 = hash01(g2 + vec2(17.3, 2.9));
	float h3 = hash01(g2 + vec2(29.7, 11.1));
	vec2 rel = (f2 - vec2(0.12 + 0.72 * h1, 0.08 + 0.30 * h2)) * cell_size;
	vec2 dir_px = normalize(vec2((h3 - 0.5) * 0.35, 1.0) * cell_size);
	float along_px = dot(rel, dir_px);
	float dist = length(rel - dir_px * clamp(along_px, 0.0, (0.34 + 0.40 * h3) * cell_size.y));
	float stroke = (1.0 - smoothstep(0.6, 1.6, dist)) * step(h2, 0.78);
	col = mix(col, col * vec3(0.60, 0.64, 0.52), stroke * 0.55);

	col *= 1.0 + 0.12 * smoothstep(0.80, 1.0, t);
	col *= 1.0 - 0.30 * smoothstep(0.075, 0.0, t);
	return col;
}

// 台顶任意一点的颜色：按格子数据分派到 平顶 / 石阶 / 山坡。
vec3 top_color(vec2 p) {
	vec2 c = floor(p + 0.5);
	vec2 data = relief_data(c);
	int code = int(data.y);
	int r = code & 7;
	if (r == 0) {
		return flat_top_color(p);
	}
	vec2 l = p - c;
	float t = ramp_t(l, r);
	if ((code & 8) != 0) {
		return stair_color(t, r, p);
	}
	// 山坡可能由好几格接成一道：把格内进度换算成整道坡的进度，亮边 / 坡脚暗线 / 笔触才不会在格子接缝处断开
	float whole = (float((code >> 4) & 3) + t) / float(((code >> 6) & 3) + 1);
	return slope_color(p, c, l, whole, r);
}

// ---------------------------------------------------------------------------
// 崖壁
// ---------------------------------------------------------------------------
// 采样崖壁贴图：上端锚定崖沿，下端锚定崖脚；比贴图还高的崖面中段循环主体。
vec3 wall_sample(float u, float dep, float h) {
	float tex_h = wall_tex_size.y;
	float uvx = u / wall_tex_size.x;
	if (h <= tex_h) {
		float m = smoothstep(h * 0.40, h * 0.60, dep);
		vec3 a = texture(wall_tex, vec2(uvx, dep / tex_h)).rgb;
		vec3 b = texture(wall_tex, vec2(uvx, (tex_h - (h - dep)) / tex_h)).rgb;
		return mix(a, b, m);
	}
	float zone_top = wall_zones.x;
	float zone_base = wall_zones.z;
	float period = wall_zones.y;
	float pm = (dep - zone_top) / period;
	float fa = fract(pm);
	float fb = fract(pm + 0.5);
	float wab = abs(fa * 2.0 - 1.0);
	vec3 mid = mix(
		texture(wall_tex, vec2(uvx, (zone_top + fa * period) / tex_h)).rgb,
		texture(wall_tex, vec2(uvx, (zone_top + fb * period) / tex_h)).rgb,
		wab);
	vec3 col = texture(wall_tex, vec2(uvx, dep / tex_h)).rgb;
	col = mix(col, mid, smoothstep(zone_top - 20.0, zone_top + 20.0, dep));
	col = mix(col, texture(wall_tex, vec2(uvx, (tex_h - (h - dep)) / tex_h)).rgb,
		smoothstep(h - zone_base - 20.0, h - zone_base + 20.0, dep));
	return col;
}

// 崖沿窄带。mode 0 = 台顶内侧的深色边，外缘带墨线（背面，看不见崖壁的崖沿）
//               1 = 台顶内侧的深色边，不带墨线（正面，墨线画在草皮上）
//               2 = 悬挑在崖壁上方的草皮，外缘附近一条起伏的墨线
// v：0 贴着崖沿 … 1 带的另一头
vec3 strip_color(vec2 q, float v, int mode) {
	vec3 col = top_color(q);
	float x_rel = v_local.x - origin_offset.x;
	float fw = max(fwidth(v), 1.0e-4);
	if (mode == 2) {
		// 墨线离草皮外缘多远（像素）沿崖沿慢慢起伏，像手绘的一笔；草皮厚度由顶点带进来
		float lip = max(v_lip, 1.0);
		float wave = 2.2 * sin(x_rel * 0.041 + 1.2 * sin(x_rel * 0.0157 + 0.6))
			+ 0.9 * sin(x_rel * 0.10 + 2.0);
		float pos = (1.0 - v) * lip;                  // 距外缘的像素
		float ink = smoothstep(wave - fw * lip, wave, pos)
			* (1.0 - smoothstep(wave + outline_px - fw * lip, wave + outline_px, pos));
		col *= 1.0 - 0.16 * v;
		return mix(col, ink_color, ink);
	}
	float pos = v * rim_px;                          // 距崖沿的像素
	col *= mix(vec3(0.62, 0.70, 0.56), vec3(1.0), smoothstep(0.0, rim_px, pos));
	if (mode == 0) {
		float ink = 1.0 - smoothstep(outline_px - fw * rim_px, outline_px, pos);
		col = mix(col, ink_color, ink);
	}
	return col;
}

// 崖壁（t：1 崖沿 → 0 崖脚）和崖脚投影带（t < 0）。
// shade 是这一面的受光系数，h 是这一段的崖高，都由顶点插值而来，不依赖崖沿的形状。
vec4 wall_color(float shade, float h, float t, bool is_water) {
	float x_rel = v_local.x - origin_offset.x;
	if (t < 0.0) {
		float k = clamp(-t, 0.0, 1.0);
		float a = (1.0 - smoothstep(0.0, 1.0, k)) * skirt_strength;
		vec3 sc = vec3(0.05, 0.045, 0.03);
		if (is_water) {
			sc = vec3(0.04, 0.11, 0.13);
			a *= 0.8;
		}
		return vec4(sc, a);
	}
	float dep = (1.0 - t) * h;
	vec3 col = wall_sample(x_rel, dep, h) * wall_tint * shade;
	// 崖沿下面一道软阴影，再把崖脚压暗接地。
	// 阴影从草皮底下开始；矮墙（坡道侧壁的尖角那一头）两道暗区按崖高缩短，免得整段发黑
	float lip = max(v_lip, 1.0);
	float below = max(dep - lip - outline_px, 0.0);
	float shade_len = max(min(11.0, h - lip - outline_px), 1.0);
	float foot_len = min(10.0, h * 0.35);
	col *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, shade_len, below));
	col *= 1.0 - 0.40 * smoothstep(h - foot_len, h - 0.5, dep);
	if (is_water) {
		float foam = smoothstep(h - 7.0, h - 4.0, dep) * (1.0 - smoothstep(h - 1.5, h + 0.5, dep));
		foam *= 0.55 + 0.45 * value_noise(vec2(x_rel * 0.12, 1.7 + TIME * 0.5));
		col = mix(col, vec3(0.95, 0.98, 1.0), foam * 0.85);
	}
	return vec4(col, 1.0);
}

void vertex() {
	v_uv = UV;
	v_local = VERTEX;
	v_cat = step(0.125, COLOR.r) * 0.25 + step(0.375, COLOR.r) * 0.25;
	v_aux = COLOR.g;
	v_flag = COLOR.b;
	v_lip = COLOR.a * 64.0;
}

void fragment() {
	if (v_cat < 0.125) {
		COLOR = vec4(top_color(v_uv), 1.0);
	} else if (v_cat < 0.375) {
		COLOR = vec4(strip_color(v_uv, v_aux, int(v_flag * 2.0 + 0.5)), 1.0);
	} else {
		COLOR = wall_color(v_uv.x, v_uv.y * 2048.0, v_aux * 2.0 - 1.0, v_flag > 0.5);
	}
}
