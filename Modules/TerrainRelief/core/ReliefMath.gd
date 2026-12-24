class_name TerrainReliefMath
extends RefCounted
## TerrainRelief 公共纯数学、噪声、等值面提取与缓坡算法库。
## 所有生成器、数据层、渲染节点共享此文件中的无状态静态函数，杜绝多脚本重复实现。

# 四向步进偏移（与坡道方向码 1..4 对应）。
const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]


## 确定性二维哈希，输出 [0, 1)。
static func hash01(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + 0.37) * 43758.5453, 1.0)


## 一维平滑值噪声，输出 [-1, 1]。
static func noise1(t: float, seed_a: float, seed_b: float) -> float:
	var i := floori(t)
	var f := t - float(i)
	var u := f * f * (3.0 - 2.0 * f)
	var v0 := hash01(float(i) + seed_a, seed_b)
	var v1 := hash01(float(i + 1) + seed_a, seed_b)
	return lerpf(v0, v1, u) * 2.0 - 1.0


## 二维平滑值噪声，输出 [-1, 1]。
static func noise2(x: float, y: float, seed_a: float) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - float(ix)
	var fy := y - float(iy)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var v00 := hash01(float(ix) + seed_a, float(iy) + seed_a * 1.7)
	var v10 := hash01(float(ix + 1) + seed_a, float(iy) + seed_a * 1.7)
	var v01 := hash01(float(ix) + seed_a, float(iy + 1) + seed_a * 1.7)
	var v11 := hash01(float(ix + 1) + seed_a, float(iy + 1) + seed_a * 1.7)
	return lerpf(lerpf(v00, v10, ux), lerpf(v01, v11, ux), uy) * 2.0 - 1.0


## 二次贝塞尔曲线插值。
static func bezier(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var m := 1.0 - t
	return a * (m * m) + ctrl * (2.0 * m * t) + b * (t * t)


## 计算连续格坐标点 p 在第 lv 层受到自然缓坡过渡口影响后的高度系数（1.0 = 完整台高，0.0 = 融入下层）。
static func pass_height_factor(p: Vector2, lv: int, active_passes: Array[Dictionary]) -> float:
	var factor := 1.0
	for ps in active_passes:
		if int(ps.level) != lv:
			continue
		var lo: Vector2 = ps.low
		var hi: Vector2 = ps.high
		var reach: float = float(ps.width) * 0.5 + float(ps.taper) + 2.0
		if p.x < minf(lo.x, hi.x) - reach or p.x > maxf(lo.x, hi.x) + reach:
			continue
		if p.y < minf(lo.y, hi.y) - reach or p.y > maxf(lo.y, hi.y) + reach:
			continue
		var seg := hi - lo
		var slen := seg.length()
		if slen < 0.1:
			continue
		var dir := seg / slen
		var perp := Vector2(-dir.y, dir.x)
		var rel := p - lo
		var u := rel.dot(dir) / slen
		if u >= 1.0:
			continue
		var lat := absf(rel.dot(perp))
		var hw := float(ps.width) * 0.5
		var tp := float(ps.taper)
		if lat >= hw + tp or u < -1.1:
			continue
		var u_back := 1.0 - smoothstep(0.25, 1.1, maxf(-u, 0.0))
		var blend := (1.0 - smoothstep(hw, hw + tp, lat)) * u_back
		var ramp_h := smoothstep(0.0, 1.0, clampf(u, 0.0, 1.0))
		factor = minf(factor, lerpf(1.0, ramp_h, blend))
	return factor


## 在局部亚格标量场区域上执行 Marching Squares，同时返回：
##   - "polys": Array[PackedVector2Array]（所有顶面凸多边形，已转为世界连续格坐标）
##   - "loops": Array（每项 [PackedVector2Array, bool closed]，按 CW 定向、外法线指向台外）
## 仅提取轮廓环时可将 collect_polys 设为 false，供生成器选坡口高速复用。
static func extract_marching_squares(region: Dictionary, sub: int, collect_polys := true) -> Dictionary:
	var field: PackedFloat32Array = region.values
	var nx: int = region.nx
	var ny: int = region.ny
	var rect: Rect2i = region.rect
	var step := 1.0 / float(sub)
	var ox := float(rect.position.x) - 0.5
	var oy := float(rect.position.y) - 0.5
	var polys: Array[PackedVector2Array] = []
	var segs: Array = []

	for sy in range(ny - 1):
		var fy0 := oy + float(sy) * step
		var fy1 := fy0 + step
		var r0 := sy * nx
		var r1 := (sy + 1) * nx
		for sx in range(nx - 1):
			var f0 := field[r0 + sx]
			var f1 := field[r0 + sx + 1]
			var f2 := field[r1 + sx + 1]
			var f3 := field[r1 + sx]
			var mask := (1 if f0 >= 0.0 else 0) | (2 if f1 >= 0.0 else 0) \
				| (4 if f2 >= 0.0 else 0) | (8 if f3 >= 0.0 else 0)
			if mask == 0:
				continue
			var fx0 := ox + float(sx) * step
			var fx1 := fx0 + step
			var p0 := Vector2(fx0, fy0)
			var p1 := Vector2(fx1, fy0)
			var p2 := Vector2(fx1, fy1)
			var p3 := Vector2(fx0, fy1)
			if mask == 15:
				if collect_polys:
					polys.append(PackedVector2Array([p0, p1, p2, p3]))
				continue
			var e0 := p0.lerp(p1, clampf(f0 / (f0 - f1), 0.04, 0.96)) if (f0 >= 0.0) != (f1 >= 0.0) else Vector2.ZERO
			var e1 := p1.lerp(p2, clampf(f1 / (f1 - f2), 0.04, 0.96)) if (f1 >= 0.0) != (f2 >= 0.0) else Vector2.ZERO
			var e2 := p2.lerp(p3, clampf(f2 / (f2 - f3), 0.04, 0.96)) if (f2 >= 0.0) != (f3 >= 0.0) else Vector2.ZERO
			var e3 := p3.lerp(p0, clampf(f3 / (f3 - f0), 0.04, 0.96)) if (f3 >= 0.0) != (f0 >= 0.0) else Vector2.ZERO
			var k0 := Vector3i(sx, sy, 0)
			var k1 := Vector3i(sx + 1, sy, 1)
			var k2 := Vector3i(sx, sy + 1, 0)
			var k3 := Vector3i(sx, sy, 1)
			match mask:
				1:
					if collect_polys:
						polys.append(PackedVector2Array([p0, e0, e3]))
					segs.append([k0, e0, k3, e3])
				2:
					if collect_polys:
						polys.append(PackedVector2Array([e0, p1, e1]))
					segs.append([k1, e1, k0, e0])
				3:
					if collect_polys:
						polys.append(PackedVector2Array([p0, p1, e1, e3]))
					segs.append([k1, e1, k3, e3])
				4:
					if collect_polys:
						polys.append(PackedVector2Array([e1, p2, e2]))
					segs.append([k2, e2, k1, e1])
				5:
					if (f0 + f1 + f2 + f3) >= 0.0:
						if collect_polys:
							polys.append(PackedVector2Array([p0, e0, e1, p2]))
							polys.append(PackedVector2Array([p0, p2, e2, e3]))
						segs.append([k0, e0, k1, e1])
						segs.append([k2, e2, k3, e3])
					else:
						if collect_polys:
							polys.append(PackedVector2Array([p0, e0, e3]))
							polys.append(PackedVector2Array([e1, p2, e2]))
						segs.append([k0, e0, k3, e3])
						segs.append([k2, e2, k1, e1])
				6:
					if collect_polys:
						polys.append(PackedVector2Array([e0, p1, p2, e2]))
					segs.append([k2, e2, k0, e0])
				7:
					if collect_polys:
						polys.append(PackedVector2Array([p0, p1, p2, e2, e3]))
					segs.append([k2, e2, k3, e3])
				8:
					if collect_polys:
						polys.append(PackedVector2Array([e3, e2, p3]))
					segs.append([k3, e3, k2, e2])
				9:
					if collect_polys:
						polys.append(PackedVector2Array([p0, e0, e2, p3]))
					segs.append([k0, e0, k2, e2])
				10:
					if (f0 + f1 + f2 + f3) >= 0.0:
						if collect_polys:
							polys.append(PackedVector2Array([e0, p1, e1, e2]))
							polys.append(PackedVector2Array([e0, e2, p3, e3]))
						segs.append([k1, e1, k2, e2])
						segs.append([k3, e3, k0, e0])
					else:
						if collect_polys:
							polys.append(PackedVector2Array([e0, p1, e1]))
							polys.append(PackedVector2Array([e3, e2, p3]))
						segs.append([k1, e1, k0, e0])
						segs.append([k3, e3, k2, e2])
				11:
					if collect_polys:
						polys.append(PackedVector2Array([p0, p1, e1, e2, p3]))
					segs.append([k1, e1, k2, e2])
				12:
					if collect_polys:
						polys.append(PackedVector2Array([e3, e1, p2, p3]))
					segs.append([k3, e3, k1, e1])
				13:
					if collect_polys:
						polys.append(PackedVector2Array([p0, e0, e1, p2, p3]))
					segs.append([k0, e0, k1, e1])
				14:
					if collect_polys:
						polys.append(PackedVector2Array([e0, p1, p2, p3, e3]))
					segs.append([k3, e3, k0, e0])

	return {
		"polys": polys,
		"loops": chain_contour_segments(segs),
	}


## 按拓扑边键将轮廓段串接成连续闭合轮廓环（或触边开链）。
static func chain_contour_segments(segs: Array) -> Array:
	var adj := {}
	for i in segs.size():
		var k_from: Vector3i = segs[i][0]
		if not adj.has(k_from):
			adj[k_from] = []
		adj[k_from].append(i)
	var used := PackedByteArray()
	used.resize(segs.size())
	var loops: Array = []
	for start_i in segs.size():
		if used[start_i] != 0:
			continue
		used[start_i] = 1
		var start_k: Vector3i = segs[start_i][0]
		var cur_k: Vector3i = segs[start_i][2]
		var pts := PackedVector2Array([segs[start_i][1], segs[start_i][3]])
		var closed := false
		while true:
			if cur_k == start_k:
				closed = true
				pts.remove_at(pts.size() - 1)
				break
			if not adj.has(cur_k):
				break
			var next_i := -1
			for cand in adj[cur_k]:
				if used[cand] == 0:
					next_i = cand
					break
			if next_i < 0:
				break
			used[next_i] = 1
			pts.append(segs[next_i][3])
			cur_k = segs[next_i][2]
		if pts.size() >= 2:
			loops.append([pts, closed])
	return loops


## 计算轮廓环每顶点的平滑外法线（假定环为 CW 定向，外法线指向台外）。
static func loop_vertex_normals(pts: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var n := pts.size()
	var seg_count := n if closed else n - 1
	var out := PackedVector2Array()
	out.resize(n)
	if seg_count <= 0:
		out.fill(Vector2(0.0, 1.0))
		return out
	var seg_nrm := PackedVector2Array()
	seg_nrm.resize(seg_count)
	for i in seg_count:
		var j := (i + 1) % n
		var d := pts[j] - pts[i]
		var dl := d.length()
		seg_nrm[i] = Vector2(d.y / dl, -d.x / dl) if dl > 1e-5 else Vector2(0.0, 1.0)
	for i in n:
		var acc := Vector2.ZERO
		if closed or i > 0:
			acc += seg_nrm[(i - 1 + seg_count) % seg_count]
		if closed or i < seg_count:
			acc += seg_nrm[i % seg_count]
		out[i] = acc.normalized() if acc.length_squared() > 1e-6 else Vector2(0.0, 1.0)
	return out


## 计算闭合多边形的有符号面积（绝对值代表所占格数面积，用于区分主体台地与微小点缀岩墩）。
static func polygon_area(pts: PackedVector2Array) -> float:
	var n := pts.size()
	if n < 3:
		return 0.0
	var s := 0.0
	for i in n:
		var j := (i + 1) % n
		s += pts[i].x * pts[j].y - pts[j].x * pts[i].y
	return absf(s) * 0.5


## 把一组有重叠或紧邻的整数包围盒（Rect2i）合并成互不相交的最小局部区域列表，供大地图局部加速。
static func merge_rects(rects: Array[Rect2i], gap := 1) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for r in rects:
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		out.append(r)
	var changed := true
	while changed:
		changed = false
		var i := 0
		while i < out.size():
			var j := i + 1
			while j < out.size():
				if out[i].grow(gap).intersects(out[j]):
					out[i] = out[i].merge(out[j])
					out.remove_at(j)
					changed = true
				else:
					j += 1
			i += 1
	return out
