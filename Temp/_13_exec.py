import io, os, sys, re, json

DRY = "--dry" in sys.argv
AUD = "Assets/Scripts/Audio/"

# 文件名映射（5 个蛇形 → Pascal）
FILEMAP = {
 "audio_mgr.gd": "AudioMgr.gd",
 "audio_prefs.gd": "AudioPrefs.gd",
 "audio_service.gd": "AudioService.gd",
 "module.gd": "Module.gd",
 "null_audio_service.gd": "NullAudioService.gd",
}

def pascal(n):
    return ''.join(p[:1].upper() + p[1:] for p in n.split('_') if p)

def camel(n):
    parts = n.split('_')
    return parts[0] + ''.join(p[:1].upper() + p[1:] for p in parts[1:] if p)

ENGINE_CB = {"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"}

# === 收集方法映射 ===
method_map = {}
private_method_map = {}
for f in FILEMAP:
    s = io.open(AUD + f, encoding='utf-8').read()
    for m in re.finditer(r'\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', s):
        n = m.group(1)
        if n in ENGINE_CB: continue
        if n.startswith('_'):
            private_method_map[n] = pascal(n)
        elif '_' in n:
            method_map[n] = pascal(n)

# === 成员/局部/参数 snake → camel（含 _ 前缀成员去下划线） ===
# 从扫描结果列出所有 snake 标识符，排除方法名、引擎 API、全大写常量、外部豁免
EXTERNAL = {
 "add_child","begins_with","has_method","call","call_deferred","class_exists","class_name",
 "connect","disconnect","is_connected","is_instance_valid","queue_free","is_empty","is_valid",
 "get_node_or_null","strip_edges","to_lower","tween_property","set_shader_parameter",
 "db_to_linear","linear_to_db","is_inside_tree","get_bus_volume_db","set_bus_volume_db",
 "volume_db","to_db","from_db","target_db","falloff_db","get_bus_effect","set_bus_effect",
 "create_video_stream",  # 抖音 SDK
 "get_save","put_save",   # 块15
}
ident_map = {}
for f in FILEMAP:
    s = io.open(AUD + f, encoding='utf-8').read()
    for m in re.finditer(r'\b([A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+)\b', s):
        n = m.group(1)
        if n in ENGINE_CB or n in method_map or n in private_method_map: continue
        if n in EXTERNAL: continue
        if re.fullmatch(r'[A-Z][A-Z0-9_]*', n): continue  # 常量合规
        if n.startswith('_'):
            ident_map[n] = '_' + camel(n[1:])  # 私有成员 _foo_bar -> _fooBar
        else:
            ident_map[n] = camel(n)

# === 字符串键映射（本块自有选项键；引擎属性/SDK 豁免） ===
STR_MAP = {
 "fade_in": "fadeIn",       # 音乐淡入（外部消费同步）
 "fade_out": "fadeOut",     # 音乐淡出
 "on_finished": "onFinished", # 视频回调
 "base_db": "baseDb",       # 3D 音量基准
 "max_db": "maxDb",         # 3D 音量上限
 "panning_strength": "panningStrength", # 声像强度
 # inverse_square 是 attenuation 枚举值（对外契约值？保留）
 # volume_db 是引擎 AudioStreamPlayer 属性，保留
}

def read(p):
    for _ in range(4):
        try:
            with io.open(p, "r", encoding="utf-8", newline="") as f:
                return f.read()
        except OSError:
            pass
    raise RuntimeError("read: " + p)

def write(p, s):
    for _ in range(4):
        try:
            with io.open(p, "w", encoding="utf-8", newline="") as f:
                f.write(s)
            return
        except OSError:
            pass
    raise RuntimeError("write: " + p)

def apply_idents(s, mapping):
    counts = {}
    # 长名优先，词边界替换，避免短名先替换造成连锁
    for old in sorted(mapping, key=len, reverse=True):
        new = mapping[old]
        n = len(re.findall(r'\b' + re.escape(old) + r'\b', s))
        if n:
            counts[old] = n
            s = re.sub(r'\b' + re.escape(old) + r'\b', new, s)
    return s, counts

total = {}
print("=== AUDIO SOURCE FILES ===")
for f in FILEMAP:
    p = AUD + f
    s = read(p)
    orig = s
    c1 = {}
    # 字符串键先改（带引号精确替换），避免 ident_map 后续重复处理
    for k, v in STR_MAP.items():
        needle = '"' + k + '"'
        c = s.count(needle)
        if c:
            c1[needle] = c
            s = s.replace(needle, '"' + v + '"')
    for m, lbl in [(method_map,'M'),(private_method_map,'P'),(ident_map,'I')]:
        s, c = apply_idents(s, m)
        c1.update(c)
    # 注释里的旧方法名（文档字符串）也随方法名同步（词边界替换已覆盖）
    if s != orig:
        total[p] = sum(c1.values())
        print("%4d %s" % (total[p], p))
        if not DRY:
            write(p, s)

print("=== EXTERNAL CONSUMERS (AudioMgr./AudioPrefs./AudioService method refs) ===")
all_method = dict(method_map); all_method.update(private_method_map)
roots = ['Assets/Scripts','Assets/Config','Addons','tests']
for root in roots:
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in ('.godot','import','__pycache__')]
        if root.startswith('Assets/Scripts') and dp.startswith('Assets/Scripts/Audio'):
            continue
        for fnm in fn:
            if not fnm.endswith(('.gd','.json','.tscn','.tres','.cfg')): continue
            p = os.path.join(dp, fnm)
            if '_backup' in p or 'pre_apply' in p or '.bak' in p: continue
            s = read(p)
            orig = s
            # AudioMgr.<snake> / AudioPrefs.<snake> / Instance.<snake from audio service>
            for old, new in sorted(all_method.items(), key=lambda x: len(x[0]), reverse=True):
                s = s.replace('AudioMgr.' + old, 'AudioMgr.' + new)
                s = s.replace('AudioPrefs.' + old, 'AudioPrefs.' + new)
            # fade_in 字符串键
            for k, v in STR_MAP.items():
                s = s.replace('"' + k + '"', '"' + v + '"')
            if s != orig:
                total[p] = total.get(p, 0) + 1
                print("   ", p)
                if not DRY:
                    write(p, s)

print("=== FILE RENAMES ===")
for old, new in FILEMAP.items():
    op, np_ = AUD + old, AUD + new
    print(" RENAME", op, "->", np_)
    if not DRY:
        if os.path.exists(op): os.rename(op, np_)
        # 同步全库路径引用
        for root in ['Assets','Addons','tests','project.godot']:
            targets=[]
            if os.path.isfile(root): targets=[root]
            else:
                for dp,dn,fn in os.walk(root):
                    dn[:]=[d for d in dn if d not in ('.godot','import','__pycache__')]
                    for fnm in fn:
                        if fnm.endswith(('.gd','.json','.tscn','.tres','.cfg','.godot')):
                            targets.append(os.path.join(dp,fnm))
            for p in targets:
                if '_backup' in p or 'pre_apply' in p or '.bak' in p: continue
                try: ss = read(p)
                except: continue
                ss2 = ss.replace('Audio/' + old, 'Audio/' + new)
                if ss2 != ss: write(p, ss2)

print("TOTAL files changed:", len(total), "DRY" if DRY else "APPLIED")
