shader_type canvas_item;

// 树的自主摆动：相位、摆幅、吃到的风强都是每棵树自己的 instance uniform，
// 时间用引擎 TIME + 固定频率。外部只在"起风/停风/换档"时发一条消息，
// 不逐帧驱动，也不读任何屏幕坐标（MODEL_MATRIX）——角色怎么走都影响不到这里。
//
// 换档不能把 TIME 乘一个变化的 rate（TIME 已经几百秒，乘数一变整排树会瞬间抽相位），
// 所以慢档（微风）/快档（中风）是两套固定频率的振荡器，用 wind_fast 混合权重平滑过渡。
// 三个实例槽，远低于 canvas_item 每 shader 16 个的上限；鱼跳是另一个 shader，互不占槽。
uniform float wind = 0.0;       // 全局风包络 0..1：物件件按风消息淡入/淡出，只在过渡期写
uniform float wind_fast = 0.0;  // 中风混合权重 0..1（0 = 微风慢档，1 = 中风快档）
uniform float wind_dir = -1.0;  // 风往哪边吹：-1 向左、+1 向右
instance uniform float sway_phase = 0.0;     // 这棵树的相位（格子+树种散列，跨进出视野稳定）
instance uniform float sway_px = 13.0;       // 这棵树的最大摆幅（树高×比例，局部像素）
instance uniform float sway_strength = 0.0;  // 这棵树吃到的风强（档位倍率 × 范围衰减）

void vertex() {
	// UV.y = 0 在图片顶端、1 在底端；底部权重为 0，树根不会滑。
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend = up * up;
	float t = TIME;
	// 慢档（微风）：三个互不整除的慢周期叠加，再乘一个更慢的阵风包络。
	float slow = sin(t * 0.75 + sway_phase) * 0.55
			+ sin(t * 0.31 + sway_phase * 1.73) * 0.30
			+ sin(t * 0.13 + sway_phase * 0.61) * 0.15;
	float slow_gust = 0.65 + 0.35 * sin(t * 0.11 + sway_phase * 1.31);
	// 快档（中风）：同一组周期 ×1.5（原 TREE_SWAY_RATE_MODERATE）。
	float fast = sin(t * 1.125 + sway_phase) * 0.55
			+ sin(t * 0.465 + sway_phase * 1.73) * 0.30
			+ sin(t * 0.195 + sway_phase * 0.61) * 0.15;
	float fast_gust = 0.65 + 0.35 * sin(t * 0.165 + sway_phase * 1.31);
	// 两档是凸组合：权重连续变化时位移连续，换档不抽相位。
	float sway = mix(slow, fast, wind_fast);
	float gust = mix(slow_gust, fast_gust, wind_fast);
	VERTEX.x += wind_dir * wind * sway_strength * sway_px * bend * sway * gust;
}