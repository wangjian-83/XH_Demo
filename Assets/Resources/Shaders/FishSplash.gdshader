shader_type canvas_item;

// 鱼跳水用的水，一张水花图都不放，全部按抛物线算出来。
// mode 0 = 水花：起爆点一个白团 + 一圈压扁的涟漪环 + 甩出去的水滴。
//          水滴走完整抛物线（起点和终点都钉在水面线上），落回水面就收掉；
//          因为每滴水的飞行时长不一样，后半段会密成往下淌的水帘。
// mode 1 = 拖尾：鱼在空中一路往下掉水。每滴水记住自己是第几秒从鱼身上脱落的，
//          再用鱼自己的抛物线反推那一刻鱼在哪，所以拖尾留在世界里，不会跟着鱼跑。

const int DROPS = 30;
// 入水之后往外推的涟漪圈数。
const int RINGS = 3;

uniform vec2 rect_size = vec2(240.0, 240.0);
uniform vec4 tint : source_color = vec4(0.86, 0.91, 0.97, 1.0);

instance uniform float mode = 0.0;
// 本次水花的进度 0..1；水花从水面线 origin_px.y 起爆。
instance uniform float phase = 0.0;
instance uniform float seed = 0.0;
instance uniform float strength = 1.0;
instance uniform vec2 origin_px = vec2(120.0, 168.0);
// 下面这些是整套水花的固定口味，出场水花，拖尾，入水水花三块方子共用一份，
// 所以走普通 uniform：Godot 一个 shader 最多 16 个 instance uniform，全塞进去编译直接报错。
uniform float ring_max = 70.0;
// 等距地面是 176x88，圆在这一层里本来就是 2:1 的椭圆。
uniform float iso_squash = 0.5;
uniform float drop_speed = 150.0;
uniform float spread = 1.15;
uniform float trail_life = 0.5;
// 涟漪串：后一圈比前一圈晚起多久，每一圈自己摊多久。
uniform float ring_gap = 0.17;
uniform float ring_span = 0.72;

// 拖尾：鱼起跳的初速/重力/横向漂移，这一跳已经过几秒，一整跳几秒，鱼身半宽，一串水珠活几秒。
instance uniform float arc_v0 = 420.0;
instance uniform float arc_g = 900.0;
instance uniform float arc_vx = 0.0;
instance uniform float arc_now = 0.0;
instance uniform float arc_dur = 1.05;
// 鱼起跳前先在水下这么深，拖尾的起点要和脚本看到的鱼头对得上。
instance uniform float emerge = 34.0;
instance uniform float body_half_w = 11.0;
// 水柱：最高能顶多高，根部多宽，往哪边歪（跟着鱼出水的那点横向速度）。
instance uniform float col_h_max = 74.0;
instance uniform float col_w = 9.0;
instance uniform float col_lean = 0.10;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 点到线段的距离：水珠沿速度方向拉成一条短丝，比画圆点更像水。
float sd_seg(vec2 a, vec2 b, vec2 p) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 p = UV * rect_size;
	float acc = 0.0;
	if (mode < 0.5) {
		float t = clamp(phase, 0.0, 1.0);
		vec2 q = (p - origin_px) / vec2(1.0, iso_squash);
		float r = length(q);
		// 起爆这一圈也按角度起伏，和后面的涟漪串一个路子，不然整圈太"尺子画出来的"。
		float ang0 = atan(q.y, q.x);
		float ring = t * ring_max * (1.0 + 0.09 * sin(ang0 * 3.0 + seed * 4.1)
				+ 0.05 * sin(ang0 * 6.0 - seed * 2.7));
		float thick = mix(11.0, 2.2, t) * (1.0 + 0.28 * sin(ang0 * 4.0 + seed * 3.1));
		acc += (1.0 - smoothstep(0.0, thick, abs(r - ring))) * (1.0 - t) * 0.7;
		float core_r = mix(21.0, 6.0, t);
		float core = 1.0 - smoothstep(0.0, core_r, length(p - origin_px - vec2(0.0, -9.0 * t)));
		acc += core * (1.0 - smoothstep(0.0, 0.24, t));
		// 水柱：鱼顶开水面那一瞬间，水面跟着拔起一根柱子。先往上长，长到顶之后
		// 柱头鼓一下，再从顶上往下散掉——散掉的那截正好由下面的水滴接上。
		float grow = 1.0 - exp(-phase / 0.085);
		float drain = 1.0 - smoothstep(0.24, 0.62, phase);
		float col_h = col_h_max * grow * max(drain, 0.05);
		float dy = origin_px.y - p.y;
		if (col_h > 2.0 && dy > -6.0 && dy < col_h) {
			float v = dy / col_h;
			float dx = abs(p.x - origin_px.x - col_lean * dy);
			float wob = 1.0 + 0.22 * sin(dy * 0.30 + seed * 6.0)
					+ 0.12 * sin(dy * 0.71 - seed * 3.0);
			float hw = mix(col_w, col_w * 0.45, v) * wob;
			float body = (1.0 - smoothstep(hw * 0.55, hw, dx)) * (1.0 - smoothstep(0.66, 1.0, v));
			vec2 cq = vec2(dx, (dy - col_h) / 0.8);
			float cap = 1.0 - smoothstep(col_w * 0.45, col_w * 1.2, length(cq));
			acc += max(body, cap * 0.95) * drain;
		}
		// 柱根压在水面上的那一圈白
		acc += (1.0 - smoothstep(0.0, col_w * 1.6, r)) * drain * 0.55;
		for (int i = 0; i < DROPS; i++) {
			float fi = float(i);
			float h1 = hash21(vec2(fi, seed));
			float h2 = hash21(vec2(fi + 7.3, seed + 1.7));
			float h3 = hash21(vec2(fi * 1.7 + 2.1, seed + 4.9));
			float life = mix(0.40, 1.0, h3);
			if (phase > life) {
				continue;
			}
			float tl = phase / life;
			float ang = (h1 * 2.0 - 1.0) * spread;
			float spd = drop_speed * (0.30 + h2 * 1.10);
			float up = cos(ang) * spd;
			vec2 dp = origin_px + vec2(sin(ang) * spd * tl, up * (tl * tl - tl));
			vec2 vel = vec2(sin(ang) * spd, up * (2.0 * tl - 1.0));
			float rad = mix(2.9, 1.0, h2);
			float seg = sd_seg(dp - vel * 0.030, dp, p);
			float a = 1.0 - smoothstep(rad * 0.40, rad, seg);
			a *= smoothstep(0.0, 0.05, tl) * (1.0 - smoothstep(0.82, 1.0, tl));
			acc += a;
		}
	} else if (mode < 1.5) {
		for (int i = 0; i < DROPS; i++) {
			float fi = float(i);
			float h1 = hash21(vec2(fi, seed + 11.0));
			float h2 = hash21(vec2(fi + 5.7, seed + 2.3));
			float k = pow(h1, 0.7) * trail_life;
			float tr = arc_now - k;
			if (tr < 0.0 || tr > arc_dur) {
				continue;
			}
			float fy = -arc_v0 * tr + 0.5 * arc_g * tr * tr + emerge * (1.0 - tr / arc_dur);
			float vy = -arc_v0 + arc_g * tr - emerge / arc_dur;
			// 水珠脱离鱼身时只带走一小部分鱼速。全带上会和重力项互相抵掉，
			// 一排珠子排成等高的一条线，看着像尺子不像水。
			float carry = mix(0.08, 0.30, h1);
			vec2 dp = origin_px + vec2(arc_vx * tr + (h2 - 0.5) * body_half_w * 1.2, fy);
			dp.y += vy * carry * k + 0.5 * arc_g * k * k;
			if (dp.y > origin_px.y) {
				continue;
			}
			float fall_v = vy * carry + arc_g * k;
			float rad = mix(2.6, 0.8, h2);
			float seg = sd_seg(dp - vec2(0.0, fall_v * mix(0.010, 0.036, h1)), dp, p);
			float a = 1.0 - smoothstep(rad * 0.40, rad, seg);
			a *= 1.0 - smoothstep(trail_life * 0.35, trail_life, k);
			acc += a * mix(0.55, 0.95, h2);
		}
	} else {
		// 鱼落回水面之后往外推的涟漪：连着 RINGS 圈，从小扩到大，越推越弱。
		// 透视是 176x88 的等距格，地面上的圆到屏幕上就是 2:1 的椭圆，
		// 这个比例由 iso_squash 压（实测渲染出来 2.02:1）。
		// 但真水纹不是标准椭圆：同一圈的半径随角度起伏，圈和圈的间隔也不均匀，
		// 所以叠三个不同频率的角度扰动，起爆时刻再按 seed 各自打散一点。
		for (int i = 0; i < RINGS; i++) {
			float fi = float(i);
			float stagger = ring_gap * (0.72 + 0.56 * hash21(vec2(fi, seed + 5.0)));
			float rt = (phase - fi * stagger) / ring_span;
			if (rt < 0.0 || rt > 1.0) {
				continue;
			}
			vec2 rq = (p - origin_px) / vec2(1.0, iso_squash);
			float rr = length(rq);
			float ang = atan(rq.y, rq.x);
			float wob = 1.0
					+ (0.10 + 0.05 * fi) * sin(ang * 3.0 + seed * 5.17 + fi * 2.1)
					+ (0.06 + 0.04 * fi) * sin(ang * 5.0 - seed * 2.31 + fi * 4.7)
					+ 0.035 * sin(ang * 8.0 + seed * 1.7);
			float rad = ring_max * (1.0 - (1.0 - rt) * (1.0 - rt)) * wob;
			float thick = mix(6.5, 1.5, rt) * (1.0 + 0.30 * sin(ang * 4.0 + seed * 3.3));
			float band = 1.0 - smoothstep(0.0, thick, abs(rr - rad));
			acc += band * smoothstep(0.0, 0.10, rt) * (1.0 - rt)
					* mix(0.9, 0.45, fi / float(RINGS - 1));
		}
	}
	COLOR = vec4(tint.rgb, clamp(acc * strength, 0.0, 1.0) * tint.a);
}
