shader_type canvas_item;
render_mode blend_mul;

// 云影：铺在地图上的世界空间一层，位置由脚本维护（脚本让新云从玩家屏幕右侧生出来）。
// cloudN = (x, y, 横向半长, 浓度)，x/y 是地图像素坐标；半长为 0 表示空位。
// 形状用 12 张独立的 64×32 云剪影（灰度 WebP，只取 .r），每个槽位绑一张，出生时随机。
// 世界矩形 = 2×半长 宽、半长 高；云在纹理中间 60% 的内容区，四周留白给形变，不会切边。
uniform vec2 map_size = vec2(1.0);
uniform sampler2D cloud_tex0 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex1 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex2 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex3 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex4 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex5 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex6 : repeat_disable, filter_linear;
uniform sampler2D cloud_tex7 : repeat_disable, filter_linear;
uniform vec4 cloud0 = vec4(0.0);
uniform vec4 cloud1 = vec4(0.0);
uniform vec4 cloud2 = vec4(0.0);
uniform vec4 cloud3 = vec4(0.0);
uniform vec4 cloud4 = vec4(0.0);
uniform vec4 cloud5 = vec4(0.0);
uniform vec4 cloud6 = vec4(0.0);
uniform vec4 cloud7 = vec4(0.0);
// 每朵云的形状序号（0..11），只用来错开形变噪声的相位。
uniform float cloud0_variant = 0.0;
uniform float cloud1_variant = 0.0;
uniform float cloud2_variant = 0.0;
uniform float cloud3_variant = 0.0;
uniform float cloud4_variant = 0.0;
uniform float cloud5_variant = 0.0;
uniform float cloud6_variant = 0.0;
uniform float cloud7_variant = 0.0;
// 形变：低频噪声缓慢推采样坐标，云影边缘慢慢鼓/收，不整体位移。
uniform float morph_strength = 0.20;
uniform float morph_rate = 0.09;
// 云在纹理中间 60% 的内容区（上下左右各 20% 留白给形变）。
const vec2 CONTENT_MIN = vec2(0.20, 0.20);
const vec2 CONTENT_SPAN = vec2(0.60, 0.60);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 算出这朵云该采纹理的哪个 UV；空位或出界返回 (-1, -1)。
vec2 cloud_uv(vec2 world, vec4 cloud, float variant) {
	if (cloud.z <= 0.0) {
		return vec2(-1.0);
	}
	// 本地坐标：x ∈ [-1, 1] 是整朵宽，y ∈ [-1, 1] 是云高（半长）。
	// 裁剪放宽到 2.2：形变（含翻滚/呼吸）最多把云推到名义矩形的约 1.5 倍，
	// 卡在 1.0 就是一条直线切口；2.2 处采到的已经是纹理透明留白，不会画出边。
	vec2 d = (world - cloud.xy) / vec2(cloud.z, cloud.z * 0.5);
	if (abs(d.x) > 2.2 || abs(d.y) > 2.2) {
		return vec2(-1.0);
	}
	vec2 uv = d * 0.5 + 0.5;
	// 奇偶形状左右镜像，减少重复感。
	if (mod(variant, 2.0) < 1.0) {
		uv.x = 1.0 - uv.x;
	}
	// 软绵绵的翻滚：大鼓包 + 小蠕动 + 横/纵行波 + 很慢的翻滚与呼吸。
	float t = TIME * morph_rate;
	vec2 p = uv * 1.6;
	vec2 wobble = vec2(
		vnoise(p + vec2(11.0, t)),
		vnoise(p + vec2(3.0, -t * 0.8))
	) - 0.5;
	vec2 churn = vec2(
		vnoise(p * 2.6 + vec2(5.0, -t * 1.4)),
		vnoise(p * 2.6 + vec2(8.0, t * 1.2))
	) - 0.5;
	float tilt = sin(TIME * 0.11 + variant * 1.7) * 0.16;
	float breath = 1.0 + sin(TIME * 0.08 + variant * 0.9) * 0.04;
	vec2 c = uv - 0.5;
	float cs = cos(tilt);
	float sn = sin(tilt);
	uv = vec2(c.x * cs - c.y * sn, c.x * sn + c.y * cs) * breath + 0.5;
	uv += wobble * morph_strength + churn * morph_strength * 0.35;
	// 两道缓慢行波：横波让上下边起伏，纵波让左右边蠕动，像软云在慢慢滚。
	uv.y += sin(uv.x * 4.0 + TIME * 0.25 + variant) * 0.025;
	uv.x += sin(uv.y * 5.0 + TIME * 0.20 + variant * 1.3) * 0.02;
	// 映射进纹理中间的内容区：形变偏移也按同一比例缩，始终落在 20% 留白里。
	return clamp(CONTENT_MIN + uv * CONTENT_SPAN, 0.002, 0.998);
}

void fragment() {
	vec2 world = UV * map_size;
	float shade = 0.0;
	vec2 uv;
	uv = cloud_uv(world, cloud0, cloud0_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex0, uv).r * cloud0.w);
	}
	uv = cloud_uv(world, cloud1, cloud1_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex1, uv).r * cloud1.w);
	}
	uv = cloud_uv(world, cloud2, cloud2_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex2, uv).r * cloud2.w);
	}
	uv = cloud_uv(world, cloud3, cloud3_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex3, uv).r * cloud3.w);
	}
	uv = cloud_uv(world, cloud4, cloud4_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex4, uv).r * cloud4.w);
	}
	uv = cloud_uv(world, cloud5, cloud5_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex5, uv).r * cloud5.w);
	}
	uv = cloud_uv(world, cloud6, cloud6_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex6, uv).r * cloud6.w);
	}
	uv = cloud_uv(world, cloud7, cloud7_variant);
	if (uv.x >= 0.0) {
		shade = max(shade, texture(cloud_tex7, uv).r * cloud7.w);
	}
	COLOR = vec4(vec3(1.0 - shade), 1.0);
}
