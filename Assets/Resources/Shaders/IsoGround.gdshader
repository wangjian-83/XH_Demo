shader_type canvas_item;

// 等距地面：连续纹理铺设，地形边界用噪声互相侵蚀；纹理镜像平铺 + 旋转/扰动打散重复感。
// 参考 mdgz-fqcl terrain_blend_chunk 的镜像平铺与邻格加权，但融合半径收到约 1.5 格，保留细节。

uniform sampler2D type_map : repeat_disable, filter_nearest;
uniform vec2 map_size = vec2(64.0, 64.0);
uniform vec2 rect_size = vec2(11264.0, 5632.0);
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

// 边一致镜像平铺：相邻块翻转态只随块奇偶变化，纹理边缘永远连续（非无缝贴图也不会露缝）。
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

// 碎石（砖石路/石阶/石板地/石桥）按区域换石料大小：低频噪声切成大块区域，
// 同一区域内石料尺寸固定；跨区域时用一条窄带把两种尺寸交叉淡入淡出，避免硬接缝。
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
		// 熔岩缝微微呼吸，免得整块地像一张静止贴图。
		float pulse = 0.92 + 0.08 * sin(TIME * 1.1 + sp.x * 0.35 + sp.y * 0.27);
		return lava * pulse;
	}
	return texture(tex_dirt, mirror_uv(uv + vec2(0.17, 0.33))).rgb * 1.06;
}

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
	float warp_x = (value_noise(cell * 0.33 + vec2(3.7, 9.1)) - 0.5) * warp_amount
		+ (value_noise(cell * 0.85 + vec2(17.3, 4.2)) - 0.5) * warp_amount * 0.35;
	float warp_y = (value_noise(cell * 0.33 + vec2(31.7, 11.3)) - 0.5) * warp_amount
		+ (value_noise(cell * 0.85 + vec2(7.1, 19.2)) - 0.5) * warp_amount * 0.35;
	vec2 sp = cell + vec2(warp_x, warp_y);
	vec2 base = floor(sp + 0.5);

	// 纹理坐标：4 格一个重复；旋转 24° 并用低频噪声偏移，打散与格子的对齐。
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
	// 3×3 与 5×5 逐位等价：base 取 floor(sp+0.5)，±2 偏移的格距恒 ≥1.5 > blend_radius 1.45，权重恒 0、从不参与累计。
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
	// 水岸白线：水权重约 0.5 的位置就是水陆交界，噪声让线沿岸摆动。
	float water_ratio = water_weight / max(sum_w, 0.0001);
	float shore_wobble = (value_noise(sp * 2.2 + vec2(11.0, 5.0)) - 0.5) * 0.10;
	float shore_edge = abs(water_ratio - 0.5 + shore_wobble);
	// 白边按屏幕像素收带宽：拉近拉远都是一条清晰的海岸线，不会随格子忽粗忽细。
	float shore_band = clamp(fwidth(water_ratio) * 2.0, 0.010, 0.050);
	float foam = 1.0 - smoothstep(shore_band * 0.25, shore_band, shore_edge);
	foam *= 0.86 + 0.14 * (0.5 + 0.5 * sin(TIME * 1.3 + sp.x * 0.6 + sp.y * 0.4));
	color = mix(color, vec3(0.95, 0.98, 1.0), foam * 0.80);
	// 路面只画在自己那一格里，边缘收窄——路是“小径”，不像铺开的路面。
	int center_type = type_at(base);
	if (center_type >= 5 && center_type <= 9) {
		vec3 path_color = terrain_color(center_type, sp, uv);
		float l1 = abs(sp.x - base.x) + abs(sp.y - base.y);
		float path_mask = 1.0 - smoothstep(0.40, 0.50, l1);
		color = mix(color, path_color, path_mask);
	}
	COLOR = vec4(color, 1.0);
}
