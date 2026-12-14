# 一次性拼接脚本：把 tools/_tail.txt（新的网格生成部分）合进 TerrainRelief.gd。用完即删。
import io
import sys

ROOT = "E:/GodotProject/WebGameGD/XunHuanGD/Modules/TerrainRelief/"
MAIN = ROOT + "TerrainRelief.gd"
TAIL = ROOT + "tools/_tail.txt"

with io.open(MAIN, "r", encoding="utf-8", newline="") as f:
    s = f.read()
with io.open(TAIL, "r", encoding="utf-8", newline="") as f:
    tail = f.read()

assert "\r" not in s and "\r" not in tail, "unexpected CR"
assert tail.endswith("\n")


def rep(old, new, count=1):
    global s
    got = s.count(old)
    assert got == count, "expected %d, found %d: %r" % (count, got, old[:70])
    s = s.replace(old, new)


# 1. 替换末尾旧的网格生成部分
marker = "# 往条带里加一个凸多边形（顶点按顺序绕一圈），从 0 号顶点扇形三角化。\n"
assert s.count(marker) == 1
s = s[: s.index(marker)] + tail

# 2. 文件头的说明
rep("台顶 + 朝镜头的两个崖壁面 + 崖脚投影", "台顶 + 朝镜头的崖壁面 + 崖脚投影")
anchor = "##   让条带和物件按 y 一起排序，崖壁就能正确挡住后面的树、台面上的东西也能盖在崖壁上。\n"
rep(anchor, anchor + (
    "##   崖沿不是笔直的格边：有高差的格边按噪声左右摆（warp_amp），伸出去的凸角切圆（corner_round），\n"
    "##   内角补圆（fillet_round）。层级和能不能走仍然按格子算，只有画出来的边界是弯的。\n"))

# 3. 顶点色常量
rep(
    "# 顶点色不用来上色，只用 0 / 1 两个值告诉着色器这是哪种面（见 TerrainRelief.gdshader 开头）：\n"
    "#   r = 1 崖壁 / 崖脚投影带（r = 0 是台顶）；g = 1 表示 +y 面（否则是 +x 面）\n"
    "const COL_TOP := Color(0.0, 0.0, 0.0, 1.0)\n"
    "const COL_WALL_X := Color(1.0, 0.0, 0.0, 1.0)\n"
    "const COL_WALL_Y := Color(1.0, 1.0, 0.0, 1.0)\n",
    "# 顶点色不用来上色，只用几个固定值告诉着色器这是哪种面（见 TerrainRelief.gdshader 开头）：\n"
    "#   r = 0   台顶 / 坡面 / 石阶面\n"
    "#   r = 0.25 崖沿窄带，b = 带的种类（下面三个），g = 0 贴着崖沿 … 1 带的另一头\n"
    "#   r = 0.5  崖壁 / 崖脚投影带，g = (t + 1) / 2，b = 崖脚下是不是水\n"
    "const COL_TOP := Color(0.0, 0.0, 0.0, 1.0)\n"
    "const STRIP_RIM_INK := 0.0     # 台顶内侧的深色边，外缘带墨线（背面、看不见崖壁的崖沿）\n"
    "const STRIP_RIM := 0.5         # 台顶内侧的深色边，不带墨线（正面，墨线画在草皮上）\n"
    "const STRIP_LIP := 1.0         # 悬挑在崖壁上的草皮，外缘一条起伏的墨线\n"
    "\n"
    "# 崖壁的受光系数（和着色器里的 uniform shade_x / shade_y 默认值一致；材质上改了以材质为准）\n"
    "const SHADE_X := 0.84\n"
    "const SHADE_Y := 0.95\n")

# 4. 角、边的编号表
anchor = "const OPPOSITE: Array[int] = [0, 2, 1, 4, 3]\n"
rep(anchor, anchor + (
    "\n"
    "# 格子的四个角，行优先：0 T 上、1 R 右、2 L 左、3 B 下（偏移是相对格心的，单位格）\n"
    "const CORNER_OFF: Array[Vector2] = [\n"
    "\tVector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5),\n"
    "]\n"
    "# 格子的四条边：0 上边 T→R，1 右边 R→B，2 下边 B→L，3 左边 L→T\n"
    "const SIDE_START: Array[int] = [0, 1, 3, 2]      # 每条边的起点在哪个角上\n"
    "const SIDE_END: Array[int] = [1, 3, 2, 0]        # 每条边的终点在哪个角上\n"
    "const SIDE_AT_START: Array[int] = [0, 1, 3, 2]  # 从每个角出发的边\n"
    "const SIDE_AT_END: Array[int] = [3, 0, 2, 1]    # 到每个角结束的边\n"))

# 5. 可调参数
anchor = "## 崖脚投影带的高度（像素）\nvar skirt_px := 16.0\n"
rep(anchor, anchor + (
    "## 崖沿摆动的幅度（格）：有高差的格边按噪声左右摆，0 是笔直的格边\n"
    "var warp_amp := 0.24\n"
    "## 伸出去的凸角切圆的大小（沿两条边各让出多少格），0 是尖角\n"
    "var corner_round := 0.42\n"
    "## 内角补圆的大小（格），0 是尖角\n"
    "var fillet_round := 0.34\n"
    "## 每条格边分成几段来摆动\n"
    "var edge_segments := 6\n"
    "## 悬挑在崖壁上的草皮高度（像素）\n"
    "var lip_px := 8.0\n"
    "## 崖沿墨线的粗细（像素）\n"
    "var outline_px := 2.6\n"
    "## 台顶内侧深色边的宽度（像素）\n"
    "var rim_px := 9.0\n"
    "## 查某个格子的地形 id（和 IsoGround 的 type_map 一样，3 = 水）。崖脚在水里时画浪花和深色倒影。\n"
    "var terrain_at := Callable()\n"))

# 6. 缓存
anchor = "var _dirty := false\n"
rep(anchor, anchor + (
    "# 一次 rebuild 里的缓存：格边、角\n"
    "var _edge_cache := {}\n"
    "var _cut_cache := {}\n"
    "var _fillet_cache := {}\n"
    "var _shade_x := SHADE_X\n"
    "var _shade_y := SHADE_Y\n"))

# 7. _Edge 类
anchor = (
    "class _Bucket:\n"
    "\tvar verts := PackedVector2Array()\n"
    "\tvar uvs := PackedVector2Array()\n"
    "\tvar cols := PackedColorArray()\n"
    "\tvar idx := PackedInt32Array()\n")
rep(anchor, anchor + (
    "\n"
    "\n"
    "# 一条格边（两个相邻格的公共边）的崖沿线\n"
    "class _Edge:\n"
    "\tvar p0 := Vector2.ZERO        # 边的起点（格坐标）\n"
    "\tvar p1 := Vector2.ZERO        # 边的终点\n"
    "\tvar normal := Vector2.UP      # 指向 + 侧那一格\n"
    "\tvar ca := Vector2i.ZERO       # - 侧的格子\n"
    "\tvar cb := Vector2i.ZERO       # + 侧的格子\n"
    "\tvar cliff := false            # 两端有一端有高差\n"
    "\tvar free0 := false            # p0 端有高差\n"
    "\tvar free1 := false            # p1 端有高差\n"
    "\tvar cut0 := 0.0               # p0 端被凸角切圆让出的长度\n"
    "\tvar cut1 := 0.0               # p1 端被凸角切圆让出的长度\n"
    "\tvar strip0 := 0.0             # p0 端被凹角补块盖住的长度\n"
    "\tvar strip1 := 0.0             # p1 端被凹角补块盖住的长度\n"
    "\tvar seed := 0.0               # 噪声种子\n"
    "\tvar amp := 0.0                # 摆动幅度（格）\n"))

# 8. _is_water
anchor = (
    "func is_stair(cell: Vector2i) -> bool:\n"
    "\treturn get_ramp(cell) & RAMP_STAIR != 0\n")
rep(anchor, anchor + (
    "\n"
    "\n"
    "func _is_water(cell: Vector2i) -> bool:\n"
    "\treturn terrain_at.is_valid() and int(terrain_at.call(cell)) == 3\n"))

# 9. 着色器参数
anchor = '\trelief_material.set_shader_parameter("skirt_px", skirt_px)\n'
rep(anchor, anchor + (
    '\trelief_material.set_shader_parameter("lip_px", lip_px)\n'
    '\trelief_material.set_shader_parameter("outline_px", outline_px)\n'
    '\trelief_material.set_shader_parameter("rim_px", rim_px)\n'))

# 10. rebuild
rep(
    "\tvar buckets: Dictionary = {}\n"
    "\tfor cy in range(map_size.y):\n"
    "\t\tfor cx in range(map_size.x):\n"
    "\t\t\t_emit_cell(Vector2i(cx, cy), buckets)\n"
    "\tfor key in buckets:\n",
    "\tvar buckets: Dictionary = {}\n"
    "\t_edge_cache.clear()\n"
    "\t_cut_cache.clear()\n"
    "\t_fillet_cache.clear()\n"
    "\t_read_shades()\n"
    "\tfor cy in range(map_size.y):\n"
    "\t\tfor cx in range(map_size.x):\n"
    "\t\t\t_emit_cell(Vector2i(cx, cy), buckets)\n"
    "\t# 凹角补块要等它周围三块高平台的崖沿都定下来，所以放在最后\n"
    "\tfor cy in range(map_size.y):\n"
    "\t\tfor cx in range(map_size.x):\n"
    "\t\t\tfor k in 4:\n"
    "\t\t\t\t_emit_fillet(Vector2i(cx, cy), k, buckets)\n"
    "\tfor key in buckets:\n")

# 11. 不再用的函数
old = (
    "func _neighbor_z(cell: Vector2i, p: Vector2) -> float:\n"
    "\treturn surface_height(cell, p) if in_bounds(cell) else 0.0\n"
    "\n"
    "\n")
if s.count("_neighbor_z(") == 1:
    rep(old, "")

for name in ("COL_WALL_X", "COL_WALL_Y", "_poly(", "_emit_face"):
    assert name not in s, "stale reference: " + name

with io.open(MAIN, "w", encoding="utf-8", newline="") as f:
    f.write(s)

print("ok, lines:", s.count("\n"))
