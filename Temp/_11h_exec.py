import io, os, sys, json

DRY = "--dry" in sys.argv

STR_MAP = {
    # BirdBrain 自有状态值（只在文件内比较/赋值，AI 图状态名是另外的值，不动）
    "entry_circle": "entryCircle",
    "entry_exit": "entryExit",
    # 对象池键（内容 id）
    "bird_fly": "birdFly",
    # BirdPath 轨迹配置键（生产与消费都在本文件）
    "screen_len": "screenLen",
    # BirdLayer 轨迹调试字典键
    "loop_rx": "loopRx",
    "loop_ry": "loopRy",
    "loop_type": "loopType",
    "style_id": "styleId",
    # FishLayer 鱼窝键
    "hold_cd": "holdCd",
    # 贴图路径（内容 id + 文件名，同批 webp + .import）
    "bird_flap_up": "birdFlapUp",
    "bird_flap_spread": "birdFlapSpread",
    "bird_flap_down": "birdFlapDown",
    "fish_leap_bend": "fishLeapBend",
    "fish_leap_straight": "fishLeapStraight",
}

OWN = [
    "Assets/Scripts/Adventure/BirdBrain.gd",
    "Assets/Scripts/Adventure/BirdLayer.gd",
    "Assets/Scripts/Adventure/BirdPath.gd",
    "Assets/Scripts/Adventure/BirdFlyFx.gd",
    "Assets/Scripts/Adventure/FishLayer.gd",
    "Assets/Scripts/Adventure/FishJumpFx.gd",
    "Assets/Scripts/Adventure/FishSpotMarker.gd",
    "Assets/Scripts/Adventure/FishingRig.gd",
    "Assets/Scripts/Adventure/FishingRules.gd",
]

# 探针只同步被迫的键；探针自身蛇形命名不动。
PROBES = {
    "tests/_bird_cfg_probe.gd": ["style_id"],
    "tests/_fish_hold_probe.gd": ["hold_cd"],
}

TEXTURES = [
    "Assets/Resources/Texture/world/props/bird_flap_up.webp",
    "Assets/Resources/Texture/world/props/bird_flap_spread.webp",
    "Assets/Resources/Texture/world/props/bird_flap_down.webp",
    "Assets/Resources/Texture/world/props/fish_leap_bend.webp",
    "Assets/Resources/Texture/world/props/fish_leap_straight.webp",
]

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

def apply(p, keys, check_json=False):
    old = read(p)
    new = old
    counts = {}
    for k in keys:
        needle = '&"bird_fly"' if k == "bird_fly" else k
        repl = '&"birdFly"' if k == "bird_fly" else STR_MAP[k]
        c = new.count(needle)
        if c:
            counts[k] = c
            new = new.replace(needle, repl)
    if new == old:
        return counts
    if check_json:
        json.loads(new)
    if not DRY:
        write(p, new)
    return counts

allkeys = list(STR_MAP.keys())
total = 0
print("=== OWN ===")
for p in OWN:
    c = apply(p, allkeys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== FOG GATE (product field renamed in 11B) ===")
p = "Assets/Scripts/Adventure/BirdLayer.gd"
s = read(p)
c = s.count('set("fog_on"')
if c:
    total += c
    print("%4d %s fog_on->FogOn" % (c, p))
    if not DRY:
        write(p, s.replace('set("fog_on"', 'set("FogOn"'))
print("=== PROBES (forced sync) ===")
for p, keys in PROBES.items():
    if not os.path.exists(p): continue
    c = apply(p, keys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== TEXTURES ===")
for p in TEXTURES:
    if not os.path.exists(p):
        print("MISSING", p); continue
    rel = p.replace("Assets/Resources/Texture/world/props/", "art/world/props/")
    for k in allkeys:
        if k in rel:
            stem = k
            break
    else:
        continue
    target = p.replace(stem, STR_MAP[stem])
    imp = p + ".import"
    targetImp = target + ".import"
    print("RENAME", p, "->", target)
    total += 1
    if not DRY:
        os.rename(p, target)
        if os.path.exists(imp):
            os.rename(imp, targetImp)
        if os.path.exists(targetImp):
            s = read(targetImp)
            s2 = s.replace(stem, STR_MAP[stem])
            if s2 != s:
                write(targetImp, s2)
print("TOTAL replacements:", total, "DRY" if DRY else "APPLIED")
