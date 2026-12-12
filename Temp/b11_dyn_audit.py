import re, os, sys, json

ROOT = r'E:\GodotProject\WebGameGD\XunHuanGD'

# 1) 收集全部 .gd：文件 -> 方法集合、信号集合、顶层 var/const 集合
gd_files = {}
func_names = {}
signal_names = {}
for dirpath, _, filenames in os.walk(ROOT):
    if '.godot' in dirpath or 'Temp' in dirpath or '.git' in dirpath:
        continue
    for fn in filenames:
        if not fn.endswith('.gd'):
            continue
        p = os.path.join(dirpath, fn)
        try:
            text = open(p, encoding='utf-8', errors='replace').read()
        except Exception:
            continue
        gd_files[p] = text
        funcs = set(re.findall(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', text, re.M))
        sigs = set(re.findall(r'^\s*signal\s+([A-Za-z_]\w*)', text, re.M))
        func_names[p] = funcs
        signal_names[p] = sigs

all_funcs = set()
for s in func_names.values():
    all_funcs |= s
all_signals = set()
for s in signal_names.values():
    all_signals |= s

# 内置/引擎方法白名单（粗放，宁可漏报不要误杀）
BUILTIN = set('''
get_instance_id queue_free free is_instance_valid get_tree get_node get_parent add_child remove_child
call_deferred deferred call callv has_method get set emit_signal connect disconnect is_connected
notify set_meta get_meta has_meta remove_meta set_script get_script duplicate new instance_from_id
tween_method create_tween bind unbind connect_threaded start_finish is_valid is_null callable
get_child get_children get_node_or_null find_child move_child add_sibling set_process set_physics_process
process_mode set_block_signals show hide queue_redraw update_minimum_size get_global_position get_position
set_position set_global_position get_size set_size get_viewport get_window is_inside_tree is_node_ready
to_string str int float bool abs sign min max print push_error push_warning load preload
play stop pause set_speed_scale seek get_animation get_animation_length
on_hide
'''.split())

# 2) 字符串动态调用扫描
patterns = [
    (re.compile(r'\.call_deferred\(\s*"([A-Za-z_]\w*)"'), 'call_deferred'),
    (re.compile(r'(?<![\w.])call_deferred\(\s*"([A-Za-z_]\w*)"'), 'call_deferred'),
    (re.compile(r'\.has_method\(\s*"([A-Za-z_]\w*)"'), 'has_method'),
    (re.compile(r'\.call\(\s*"([A-Za-z_]\w*)"'), '.call'),
    (re.compile(r'Callable\([^,]+,\s*"([A-Za-z_]\w*)"\s*\)'), 'Callable'),
    (re.compile(r'\.set_deferred\(\s*"([A-Za-z_]\w*)"'), 'set_deferred'),
    (re.compile(r'emit_signal\(\s*"([A-Za-z_]\w*)"'), 'emit_signal'),
]
print('== 动态字符串调用审计（全库 .gd）==')
stale = 0
for p, text in gd_files.items():
    rel = os.path.relpath(p, ROOT)
    if rel.startswith('tests') or rel.startswith('tools'):
        continue
    for i, line in enumerate(text.splitlines(), 1):
        for pat, kind in patterns:
            for m in pat.finditer(line):
                name = m.group(1)
                if name in all_funcs:
                    continue
                if kind == 'emit_signal' and name in all_signals:
                    continue
                if name in BUILTIN:
                    continue
                stale += 1
                print('STALE %s:%d [%s] %s' % (rel, i, kind, line.strip()))
print('stale_count=', stale)

# 3) .tscn 信号连接审计：method / signal 是否存在于目标脚本
print()
print('== .tscn 信号连接审计 ==')
script_cache = {}
conn_bad = 0
conn_total = 0
for dirpath, _, filenames in os.walk(os.path.join(ROOT, 'Assets')):
    for fn in filenames:
        if not fn.endswith('.tscn'):
            continue
        p = os.path.join(dirpath, fn)
        rel = os.path.relpath(p, ROOT)
        try:
            text = open(p, encoding='utf-8', errors='replace').read()
        except Exception:
            continue
        if '[connection ' not in text:
            continue
        # ext_resource id -> path（只关心 Script）
        ext = {}
        for m in re.finditer(r'\[ext_resource[^\]]*?type="Script"[^\]]*?path="([^"]+)"[^\]]*?id="([^"]+)"\]', text):
            ext[m.group(2)] = m.group(1)
        for m in re.finditer(r'\[ext_resource[^\]]*?id="([^"]+)"[^\]]*?type="Script"[^\]]*?path="([^"]+)"\]', text):
            ext[m.group(1)] = m.group(2)
        # 节点的脚本挂载：node name -> ext id
        node_script = {}
        node_paths = {}
        nodes = re.findall(r'\[node name="([^"]+)"[^\]]*\](.*?)(?=\n\[|\Z)', text, re.S)
        for name, body in nodes:
            sm = re.search(r'script\s*=\s*ExtResource\("([^"]+)"\)', body)
            if sm:
                node_script[name] = sm.group(1)
        for m in re.finditer(r'\[connection signal="([^"]+)" from="([^"]+)" to="([^"]+)" method="([^"]+)"', text):
            sig, frm, to, method = m.group(1), m.group(2), m.group(3), m.group(4)
            conn_total += 1
            # to 节点名（可能带子路径）
            to_name = to.split('/')[-1].split(':')[0]
            sid = node_script.get(to_name)
            if sid is None:
                continue
            spath = ext.get(sid)
            if spath is None:
                continue
            full = os.path.join(ROOT, spath.replace('res://', ''))
            if full not in func_names:
                continue
            if method not in func_names[full]:
                conn_bad += 1
                print('BAD_CONN %s [%s] from=%s to=%s method=%s (script %s)' % (
                    rel, sig, frm, to, method, spath))
print('connections=', conn_total, 'bad=', conn_bad)
