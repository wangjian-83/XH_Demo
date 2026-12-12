import io, os, sys, re, glob

DRY = "--dry" in sys.argv
BASE = "Assets/Scripts/Locomotion/"

FILES = ["click_control.gd", "hero_controller.gd", "joystick_control.gd", "locomotion_medium.gd",
 "locomotion_model.gd", "locomotion_model_define.gd", "locomotion_mover.gd",
 "medium_air.gd", "medium_ground.gd", "medium_underground.gd", "medium_water.gd",
 "role_control_base.gd"]
FILEMAP = {f: re.sub(r'(^|_)([a-z])', lambda m: m.group(2).upper(), f[:-3]) + '.gd' for f in FILES}

CB = {"_ready","_process","_physics_process","_init","_static_init","_exit_tree","_enter_tree",
 "_notification","_draw","_to_string","_input","_unhandled_input"}
ENGINE = {"distance_to","is_connected","is_empty","is_point_solid","is_valid","parse_string",
 "strip_edges","has_method","call","call_deferred","get_node_or_null","set_process",
 "physics_frame","process_frame","is_instance_valid","queue_free","add_child","remove_child",
 "duplicate","to_lower","begins_with","ends_with","get_file_as_string","file_exists"}

def pascal(n): return ''.join(p[:1].upper() + p[1:] for p in n.split('_') if p)
def camel(n):
    parts = n.split('_')
    return parts[0] + ''.join(p[:1].upper() + p[1:] for p in parts[1:] if p)

# 方法名映射（全 Pascal）
method_map = {}
for f in FILES:
    for m in re.finditer(r'\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(',
                         io.open(BASE + f, encoding='utf-8').read()):
        n = m.group(1)
        if n not in CB and n not in ENGINE:
            method_map[n] = pascal(n)

# 成员/参数/其他 snake 标识符映射（不去局部：局部单独扫）
ident_map = {}
for f in FILES:
    s = io.open(BASE + f, encoding='utf-8').read()
    for m in re.finditer(r'\b([A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+)\b', s):
        n = m.group(1)
        if n in CB or n in ENGINE or n in method_map or re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
            continue
        # 路径/文件名旧名（注释里）：用 FILEMAP 映射
        if n + '.gd' in FILEMAP:
            ident_map[n] = FILEMAP[n + '.gd'][:-3]
            continue
        if n.startswith('_'):
            ident_map[n] = camel(n[1:])  # 成员去下划线
        else:
            ident_map[n] = camel(n)

def read(p):
    for _ in range(4):
        try:
            with io.open(p, "r", encoding="utf-8", newline="") as f: return f.read()
        except OSError: pass
    raise RuntimeError("read " + p)

def write(p, s):
    for _ in range(4):
        try:
            with io.open(p, "w", encoding="utf-8", newline="") as f: f.write(s); return
        except OSError: pass
    raise RuntimeError("write " + p)

def subst(s, m):
    c = {}
    for old in sorted(m, key=len, reverse=True):
        n = len(re.findall(r'\b' + re.escape(old) + r'\b', s))
        if n:
            c[old] = n
            s = re.sub(r'\b' + re.escape(old) + r'\b', m[old], s)
    return s, c

total = {}
print("=== SOURCE FILES ===")
for f in FILES:
    p = BASE + f
    s = read(p); orig = s
    c = {}
    # 路径字符串里的旧文件名先改
    for old, new in FILEMAP.items():
        s = s.replace('Locomotion/' + old, 'Locomotion/' + new)
    s1, c1 = subst(s, method_map); c.update(c1); s = s1
    s1, c1 = subst(s, ident_map); c.update(c1); s = s1
    if s != orig:
        total[p] = sum(c.values()); print("%4d %s" % (total[p], p))
        if not DRY: write(p, s)

print("=== EXTERNAL CONSUMERS ===")
# LOCOMOTION_MODEL.X 与 Locomotion/<old>.gd 路径
for root in ['Assets/Scripts', 'Addons', 'tests']:
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in ('.godot','import','__pycache__')]
        if dp.replace(chr(92), '/').startswith('Assets/Scripts/Locomotion'):
            continue
        for fnm in fn:
            if not fnm.endswith(('.gd','.json','.tscn','.tres','.cfg')): continue
            p = os.path.join(dp, fnm)
            if '_backup' in p or 'pre_apply' in p or '.bak' in p: continue
            s = read(p); orig = s
            for old, new in method_map.items():
                s = s.replace('LOCOMOTION_MODEL.' + old, 'LOCOMOTION_MODEL.' + new)
            for old, new in FILEMAP.items():
                s = s.replace('Locomotion/' + old, 'Locomotion/' + new)
            if s != orig:
                total[p] = total.get(p, 0) + 1; print("   ", p)
                if not DRY: write(p, s)

print("=== FILE RENAMES ===")
for old, new in FILEMAP.items():
    op, np_ = BASE + old, BASE + new
    print(" RENAME", old, "->", new)
    if not DRY:
        if os.path.exists(op): os.rename(op, np_)
        opu, npu = op + '.uid', np_ + '.uid'
        if os.path.exists(opu) and not os.path.exists(npu): os.rename(opu, npu)
print("TOTAL files:", len(total), "DRY" if DRY else "APPLIED")
