import io, os, sys

DRY = "--dry" in sys.argv

# 11I 自有字符串键。豁免（不改）：
#  - shader uniform: area_*/bolt_*/strike_time/wind_*/world_*/rect_px/explored_map/prop_mask/
#    half_w/half_h/map_zoom/map_screen_origin/fall_speed/base_radius/height_px/origin_offset/
#    glow_color/cloud_tex%d/cloud%d_variant、引擎信号 frame_post_draw、warning 名
#  - fade_in: Audio 模块（块13）参数键，11E 已判定保留
#  - DISASTER_SLOW: 日志前缀（诊断输出），不是数据键
STR_MAP = {
    # DisasterLayer 飞行件字典键
    "bob_amp": "bobAmp",
    "bob_freq": "bobFreq",
    "land_cell": "landCell",
    "land_offset": "landOffset",
    "land_scale": "landScale",
    "land_rotation": "landRotation",
    # DisasterLayer 天灾记录键
    "orbit_center": "orbitCenter",
    "until_hour": "untilHour",
}

OWN = [
    "Assets/Scripts/Adventure/WeatherLayer.gd",
    "Assets/Scripts/Adventure/DisasterLayer.gd",
    "Assets/Scripts/Adventure/MusicRegionLayer.gd",
    "Assets/Scripts/Adventure/DigGlowLayer.gd",
]
PROBES = {
    "tests/_aftermath_probe.gd": ["until_hour"],
    "tests/_clock_probe.gd": ["until_hour"],
    "tests/_disaster_probe.gd": ["orbit_center", "until_hour"],
}
# 云贴图：12 张 webp + import + 代码 preload + 探针夹具路径
CLOUD_DIR = "Assets/Resources/Texture/weather/clouds"
CLOUD_COUNT = 12

def read(p):
    for _ in range(4):
        try:
            with io.open(p, "r", encoding="utf-8", newline="") as f:
                return f.read()
        except OSError:
            pass
    raise RuntimeError("read failed: " + p)

def write(p, s):
    for _ in range(4):
        try:
            with io.open(p, "w", encoding="utf-8", newline="") as f:
                f.write(s)
            return
        except OSError:
            pass
    raise RuntimeError("write failed: " + p)

def apply(p, keys):
    old = read(p)
    new = old
    counts = {}
    for k in keys:
        c = new.count(k)
        if c:
            counts[k] = c
            new = new.replace(k, STR_MAP[k])
    if new != old and not DRY:
        write(p, new)
    return counts

allkeys = list(STR_MAP.keys())
total = 0
print("=== OWN ===")
for p in OWN:
    c = apply(p, allkeys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== PROBES (forced sync) ===")
for p, keys in PROBES.items():
    if not os.path.exists(p): continue
    c = apply(p, keys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== CLOUD TEXTURES ===")
for i in range(CLOUD_COUNT):
    stem = "cloud_%d" % i
    target = "cloud%d" % i
    oldwebp = os.path.join(CLOUD_DIR, stem + ".webp")
    newwebp = os.path.join(CLOUD_DIR, target + ".webp")
    oldimp = oldwebp + ".import"
    newimp = newwebp + ".import"
    print("RENAME", oldwebp, "->", newwebp)
    total += 1
    if not DRY:
        if os.path.exists(oldwebp): os.rename(oldwebp, newwebp)
        if os.path.exists(oldimp): os.rename(oldimp, newimp)
        for p in [newimp]:
            if os.path.exists(p):
                s = read(p)
                s2 = s.replace(stem, target)
                if s2 != s: write(p, s2)
print("=== CLOUD PATH REFS ===")
for p in ["Assets/Scripts/Adventure/WeatherLayer.gd", "tests/_cloud_atlas_probe.gd"]:
    if not os.path.exists(p): continue
    s = read(p)
    new = s
    count = 0
    for i in range(CLOUD_COUNT):
        old = "cloud_%d.webp" % i
        c = new.count(old)
        if c:
            count += c
            new = new.replace(old, "cloud%d.webp" % i)
    fmt = "cloud_%d.webp"
    c = new.count(fmt)
    if c:
        count += c
        new = new.replace(fmt, "cloud%d.webp")
    if count:
        total += count
        print("%4d %s cloud path refs" % (count, p))
        if not DRY:
            write(p, new)
print("TOTAL replacements:", total, "DRY" if DRY else "APPLIED")
