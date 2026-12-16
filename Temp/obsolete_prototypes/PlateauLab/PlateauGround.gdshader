shader_type canvas_item;

// 独立试验模块：平原 + 一级断崖（乱石挡墙，材质裁自用户参考图）+ 嵌墙石阶。
// 地面仍是一张平面着色器：G 通道存高度位，双线性插值出平滑高度场，
// 逐像素沿屏幕竖直方向求可见面——台顶，崖壁，平地三分支。
// 崖壁/石阶不程序作画：直接采样参考图裁出的去斜材质条（行=高度）。

uniform sampler2D type_map : repeat_disable, filter_nearest;   // R=地形号 G=高度位(255/0) B=楼梯位(64)
uniform vec2 map_size = vec2(28.0, 28.0);
uniform vec2 rect_size = vec2(2464.0, 1232.0);
uniform vec2 origin_offset = vec2(1232.0, 44.0);
uniform float half_w = 88.0;
uniform float half_h = 44.0;
uniform float rise = 44.0;

uniform sampler2D tex_grass_plain : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_grass_tufts : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_grass_flowers : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_dirt : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_forest : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_path_dirt : repeat_enable, filter_linear_mipmap;

// 参考图裁条：墙面（乱石挡墙）与石阶
uniform sampler2D tex_wall : repeat_disable, filter_linear_mipmap;
uniform sampler2D tex_stair : repeat_disable, filter_linear_mipmap;
uniform float wall_tile_px = 142.0;                  // 墙面条带沿墙平铺宽度（世界像素）
uniform vec2 stair_lane = vec2(0.0, 176.0);          // 石阶带的 lane 像素范围
uniform float stair_boundary = -1.0;                 // 石阶所贴 +y 面的格边界（如 15.5）
uniform float stair_on = 0.0;

uniform float tex_cells = 4.0;
uniform float blend_radius = 1.45;
uniform float warp_amount = 0.75;
uniform float brightness = 1.0;
uniform float debug_hits = 0.0;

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

// 边一致镜像平铺：相邻块翻转态只随块奇偶变化，纹理边缘永远连续。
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

float mirror_u(float u) {
	float f = fract(u);
	if (mod(floor(u), 2.0) > 0.5) {
		f = 1.0 - f;
	}
	return f;
}

int type_at(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), map_size - vec2(1.0));
	return int(floor(texture(type_map, (safe + vec2(0.5)) / map_size).r * 255.0 + 0.5));
}

int flag_b(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), map_size - vec2(1.0));
	return int(floor(texture(type_map, (safe + vec2(0.5)) / map_size).b * 255.0 + 0.5));
}

// 硬阶高度场（0/1）：台地边缘是直壁，格边界就是立面底边。
float field_at(vec2 cell) {
	vec2 safe = clamp(cell, vec2(0.0), map_size - vec2(1.0));
	return step(0.5, texture(type_map, (safe + vec2(0.5)) / map_size).g);
}

vec2 cell_of_uv(vec2 u) {
	return vec2(
		(u.x / half_w + u.y / half_h) * 0.5,
		(u.y / half_h - u.x / half_w) * 0.5
	);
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

vec3 terrain_color(int t, vec2 sp, vec2 uv) {
	if (t == 0) {
		return grass_color(sp, uv);
	} else if (t == 1) {
		return texture(tex_dirt, mirror_uv(uv + vec2(0.17, 0.33))).rgb * 0.98;
	} else if (t == 2) {
		vec3 forest = texture(tex_forest, mirror_uv(uv + vec2(0.53, 0.11))).rgb;
		float luma = dot(forest, vec3(0.299, 0.587, 0.114));
		return mix(vec3(luma), forest, 1.08) * 0.84;
	} else if (t == 5) {
		return texture(tex_path_dirt, mirror_uv(uv + vec2(0.13, 0.41))).rgb;
	}
	return texture(tex_dirt, mirror_uv(uv + vec2(0.17, 0.33))).rgb * 1.06;
}

// 一块地表面的着色（地形融合 + 路面收窄）。台顶传"整体下移 rise 后"的格坐标。
vec3 surface_color(vec2 cellc) {
	float warp_x = (value_noise(cellc * 0.33 + vec2(3.7, 9.1)) - 0.5) * warp_amount
		+ (value_noise(cellc * 0.85 + vec2(17.3, 4.2)) - 0.5) * warp_amount * 0.35;
	float warp_y = (value_noise(cellc * 0.33 + vec2(31.7, 11.3)) - 0.5) * warp_amount
		+ (value_noise(cellc * 0.85 + vec2(7.1, 19.2)) - 0.5) * warp_amount * 0.35;
	vec2 sp = cellc + vec2(warp_x, warp_y);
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
	for (int dx = -1; dx <= 1; dx++) {
		for (int dy = -1; dy <= 1; dy++) {
			vec2 neighbor = base + vec2(float(dx), float(dy));
			float d = length(sp - neighbor);
			float w = clamp(1.0 - d / blend_radius, 0.0, 1.0);
			w = w * w * (3.0 - 2.0 * w);
			if (w <= 0.0001) {
				continue;
			}
			acc += terrain_color(type_at(neighbor), sp, uv) * w;
			sum_w += w;
		}
	}
	vec3 color = acc / max(sum_w, 0.0001) * brightness;
	// 路面只画在自己那一格里，边缘收窄。
	int center_type = type_at(base);
	if (center_type == 5) {
		vec3 path_color = terrain_color(center_type, sp, uv);
		float l1 = abs(sp.x - base.x) + abs(sp.y - base.y);
		float path_mask = 1.0 - smoothstep(0.40, 0.50, l1);
		color = mix(color, path_color, path_mask);
	}
	return color;
}

// 该像素落在石阶所贴的 +y 面上：+y 面上 hit.y 恒贴着该面的格边界。
// 拐角格朝 +x 的另一面 hit.y 全程偏离该边界，自然落到墙面材质。
bool on_stair_face(vec2 hit) {
	return abs(hit.y - stair_boundary) < 0.03;
}

// 靠近断崖的平地着色：只撒贴根碎点，不画任何整条影带（影带会读成悬空）。
// 注意"沿墙"方向用 s=x+y 作噪声坐标（x-y 的等值线在屏幕上恰好是竖直线条）。
// 取色用抖动后的落点 uw（和墙带挖空区同一坐标），接缝两侧才无缝。
vec3 ground_near_wall(vec2 uw) {
	vec3 ground = surface_color(uw);
	float e_back = field_at(uw - vec2(0.12, 0.12));
	if (e_back < 0.02) {
		return ground;
	}
	float rub = value_noise(uw * 9.0 + vec2(7.3, 1.9)) * value_noise(uw * 17.0 + vec2(2.7, 8.1));
	float rubble = smoothstep(0.50, 0.62, rub) * smoothstep(0.02, 0.12, e_back);
	ground = mix(ground, vec3(0.36, 0.33, 0.26), rubble * 0.45);
	return ground;
}

// 断崖立面 / 石阶：直接采样参考图裁条（已等距去斜，行=高度）。
// 墙面贴图带透明度：裁掉砂土衬底，石头用自己的轮廓咬进上方草沿，散在下方地面上，
// 没有上下两条切线。挖空处按"像素自己的位置"取样后景（t 高=台顶草面，
// t 低=墙脚本地平地）——取样点和周围草地同一坐标，接缝才无缝。
// hit=可见面所在连续格坐标，z=该面高度（0=墙脚，rise=台沿），uw=像素零高度落点。
vec3 wall_color(vec2 hit, float z, vec2 uw) {
	vec2 hc = floor(hit + 0.5);
	float t = clamp(z / (rise - 2.0), 0.0, 1.0);
	float lane = (hit.x - hit.y) * half_w;
	bool stair_face = stair_on > 0.5 && on_stair_face(hit) && flag_b(hc) >= 32;
	if (stair_face) {
		float u = clamp((lane - stair_lane.x) / max(stair_lane.y - stair_lane.x, 1.0), 0.0, 1.0);
		vec4 st = texture(tex_stair, vec2(u, t));
		// 楼梯贴图也带透明度：台阶用自身墨线轮廓咬进草沿/地面，挖空处透后景。
		vec3 behind = mix(ground_near_wall(uw), surface_color(uw + vec2(0.5, 0.5)), step(0.55, t));
		return mix(behind, st.rgb, st.a);
	}
	float warp = (value_noise(vec2(lane * 0.012, 4.3)) - 0.5) * 40.0
		+ (value_noise(vec2(lane * 0.05, 9.1)) - 0.5) * 14.0;
	vec4 rock = texture(tex_wall, vec2(mirror_u((lane + warp) / wall_tile_px), t));
	// 挖空处的后景：与周围草地在同一采样坐标上取色，无缝衔接。
	vec3 behind_top = surface_color(uw + vec2(0.5, 0.5));
	vec3 behind_low = ground_near_wall(uw);
	vec3 behind = mix(behind_low, behind_top, step(0.55, t));
	vec3 stone = mix(behind, rock.rgb, rock.a);
	// 朝 +x 的面略背光，拐角两侧有受光差。
	if (abs(fract(hit.x) - 0.5) < abs(fract(hit.y) - 0.5)) {
		stone *= vec3(0.92, 0.92, 0.94);
	}
	return stone;
}

// 地面单像素取色：平地 / 台顶 / 断崖立面三选一。
vec3 ground_color_at(vec2 cell) {
	// 手绘感：查场位置加一点像素级扰动，轮廓不是死格子线。
	vec2 jitter = vec2(
		value_noise(cell * 1.3 + vec2(3.1, 7.7)) - 0.5,
		value_noise(cell * 1.3 + vec2(9.4, 2.2)) - 0.5
	) * 0.068;
	vec2 uw = cell + jitter;
	float k_half = rise / (half_h * 2.0);
	float e_half = field_at(uw + vec2(k_half, k_half));
	float e_here = field_at(uw);
	// 平地快路径：本像素与半格下方采样都不在台面上，march 必不命中。
	if (e_half < 0.02 && e_here < 0.02) {
		if (debug_hits > 1.5) { return vec3(0.1, 0.5, 0.1); }
		return ground_near_wall(uw);
	}
	// 沿屏幕竖直方向自上而下找可见面；台顶像素在第一步（z=rise）即命中。
	float z_hit = -1.0;
	vec2 hit = uw;
	float z = rise;
	while (z > 0.0) {
		float k = z / (half_h * 2.0);
		vec2 g = uw + vec2(k, k);
		if (field_at(g) * rise >= z) {
			z_hit = z;
			hit = g;
			break;
		}
		z -= 1.0;
	}
	if (z_hit < 0.0) {
		return ground_near_wall(uw);
	}
	if (z_hit >= rise - 2.0) {
		if (debug_hits > 1.5) { return vec3(0.0, 0.5, 0.5); }
		return surface_color(hit);
	}
	// 只画真实朝镜头的墙带：命中格必须抬高，且 +x / +y 方向要有外邻（背面斜叠不画）。
	vec2 hc = floor(hit + 0.5);
	if (field_at(hc) < 0.995) {
		if (debug_hits > 1.5) { return vec3(0.6, 0.2, 0.6); }
		return surface_color(hit);
	}
	bool front_x = field_at(hc + vec2(1.0, 0.0)) < 0.02;
	bool front_y = field_at(hc + vec2(0.0, 1.0)) < 0.02;
	if (!front_x && !front_y) {
		if (debug_hits > 1.5) { return vec3(0.2, 0.2, 0.8); }
		return surface_color(hit);
	}
	if (debug_hits > 0.5) {
		return vec3(fract(hit.x), fract(hit.y), clamp(z_hit / rise, 0.0, 1.0));
	}
	return wall_color(hit, z_hit, uw);
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 u = px - origin_offset;
	vec2 cell = cell_of_uv(u);
	if (cell.x < -0.5 || cell.y < -0.5 || cell.x > map_size.x - 0.5 || cell.y > map_size.y - 0.5) {
		discard;
	}
	COLOR = vec4(ground_color_at(cell), 1.0);
}
