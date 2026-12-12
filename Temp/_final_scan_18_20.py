# -*- coding: utf-8 -*-
# 18A-20 全量复扫：五层声明 / 点号 / 门字符串 / preload / tscn 连接 / 文件名
import io, re, json, os, sys

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
ENG = set(x.strip() for x in io.open(ROOT + 'Temp/EngineNames.txt', encoding='utf-8') if x.strip())
m = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
BUILTIN = set(m['engineDot']) | set('''is_instance_of is_instance_valid absf maxi mini clampi clampf roundi floori
ceili maxf minf signf lerpf strip_edges is_valid_int is_valid_float distance_to to_byte_array trim_prefix
trim_suffix get_basename sort_custom begins_with ends_with affine_inverse to_lower to_upper remove_at is_empty
is_equal_approx encode_s16 from_angle basis_xform get_connections set_anchors_and_offsets_preset'''.split())
ENGINE_CB = set('''_ready _init _enter_tree _exit_tree _process _physics_process _input _unhandled_input
_unhandled_key_input _gui_input _draw _notification _to_string _get _set _get_property_list
_validate_property _property_can_revert _property_get_revert _input_event _shortcut_input
_integrate_forces _on_'''.split())

SCOPE_DIRS = ['tests/', 'Addons/DataEditor/', 'Addons/AiGraph/', 'Addons/EventEditor/',
              'Addons/RandomMapEditor/', 'Temp/']
EXTRA = ['Assets/PlateauLab/PlateauLab.gd', 'Assets/Resources/UI/Battle/BattleDefeat.gd']

def in_scope(p):
    return any(p.startswith(d) for d in SCOPE_DIRS) or p in EXTRA

def walk_gd():
    out = []
    for d in SCOPE_DIRS:
        base = ROOT + d
        for dp, _, fs in os.walk(base):
            for f in fs:
                if f.endswith('.gd'):
                    out.append(os.path.relpath(os.path.join(dp, f), ROOT).replace('\\', '/'))
    out.extend(EXTRA)
    return sorted(set(out))

def walk_tscn():
    out = []
    for d in SCOPE_DIRS:
        base = ROOT + d
        for dp, _, fs in os.walk(base):
            for f in fs:
                if f.endswith('.tscn'):
                    out.append(os.path.relpath(os.path.join(dp, f), ROOT).replace('\\', '/'))
    return sorted(set(out))

ALL_GD = walk_gd()

# ---------- 1) 全项目声明表（func/class/signal/成员/常量/局部/参数/for 变量） ----------
DECL = set()
FUNCS = set()
SIGNALS = set()
PARAM_NAMES = set()

DECL_RE = [
    (re.compile(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)'), 'func'),
    (re.compile(r'^\s*class_name\s+([A-Za-z_]\w*)'), 'class'),
    (re.compile(r'^\s*signal\s+([A-Za-z_]\w*)'), 'signal'),
    (re.compile(r'^\s*(?:@[A-Za-z_]+\s+)*var\s+([A-Za-z_]\w*)'), 'var'),
    (re.compile(r'^\s*const\s+([A-Za-z_]\w*)'), 'const'),
    (re.compile(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b'), 'for'),
]
PARAM_RE = re.compile(r'func\s+[A-Za-z_]\w*\s*\(([^)]*)\)', re.S)

def add_decls(p, s):
    for rx, kind in DECL_RE:
        for mm in rx.finditer(s):
            DECL.add(mm.group(1))
            if kind == 'func':
                FUNCS.add(mm.group(1))
            if kind == 'signal':
                SIGNALS.add(mm.group(1))
    for mm in PARAM_RE.finditer(s):
        for part in mm.group(1).split(','):
            nm = part.strip().split(':')[0].split('=')[0].strip()
            if re.fullmatch(r'[A-Za-z_]\w*', nm or ''):
                DECL.add(nm); PARAM_NAMES.add(nm)

for p in ALL_GD:
    try:
        add_decls(p, io.open(ROOT + p, encoding='utf-8').read())
    except OSError:
        pass

# ---------- 2) 数据契约白名单：项目 .json 键 + .gdshader uniform ----------
DATA_KEYS = set()
for dp, _, fs in os.walk(ROOT + 'Assets'):
    if dp.startswith(ROOT + 'Assets/PlateauLab'): pass
    for f in fs:
        if f.endswith('.json'):
            try:
                txt = io.open(os.path.join(dp, f), encoding='utf-8').read()
            except OSError:
                continue
            for k in re.findall(r'"([A-Za-z_]\w*)"\s*:', txt):
                DATA_KEYS.add(k)
SHADER_U = set()
for d in ['Assets/', 'tests/', 'Addons/', 'Temp/']:
    for dp, _, fs in os.walk(ROOT + d):
        for f in fs:
            if f.endswith('.gdshader'):
                try:
                    txt = io.open(os.path.join(dp, f), encoding='utf-8').read()
                except OSError:
                    continue
                for k in re.findall(r'\buniform\s+\w+\s+([A-Za-z_]\w*)', txt):
                    SHADER_U.add(k)

ENGINE_SIGNALS = set('''pressed toggled timeout text_changed text_submitted value_changed item_selected
item_activated gui_input mouse_entered mouse_exited focus_entered focus_exited body_entered body_exited
area_entered area_exited tree_entered tree_exiting tree_exited finished animation_finished
animation_changed animation_started screen_exited resized visibility_changed draw entered exited
file_selected dir_selected confirmed canceled close_requested sort_children child_entered_tree
child_exiting_tree child_order_changed renamed predelete move_started date_selected id_pressed
id_focused pressed_alt scroll_started scroll_ended button_down button_up drag_started drag_ended
drag_begin drag_end stage_changed view_changed changed editing_toggled main_loop_size_changed'''.split())

# ---------- 3) 逐文件扫描 ----------
def strip_code(line):
    return re.sub(r'"[^"]*"|\'[^\']*\'', '""', line.split('#')[0])

def snake_inside(n):
    return '_' in n.lstrip('_')

problems = []   # (kind, file, line, token, snippet)
file_bad = []
gate_unresolved = []
path_missing = []

CALLBACK_LOCALS = {'_i', '_j', '_k', '_x', '_y', '_z', '_n', '_s', '_c', '_e', '_f', '_t', '_v',
                   '_a', '_b', '_d', '_g', '_h', '_m', '_p', '_q', '_r', '_u', '_w', '_l', '_o'}
ALLOW_SNAKE_LOCAL_PREFIX = ('_',)

def is_allcaps(t):
    return bool(re.fullmatch(r'[A-Z][A-Z0-9_]*', t))

def allowed_token(t):
    if t in ENG or t in BUILTIN or t in SHADER_U or t in DATA_KEYS:
        return True
    if is_allcaps(t):
        return True
    if t.startswith('_') and not snake_inside(t):
        return True  # _local
    if t.startswith('grp_') or t.startswith('get__') or t.startswith('set__'):
        return True
    return False

STRING_EXEMPT_PREFIX = ('res://', 'user://', 'Assets/', 'art/', 'icons/', 'icons2/', 'Theme/',
                        'Addons/', 'tests/', 'Temp/', 'E:/', 'C:/', 'uid://')

def scan_tokens():
    for p in ALL_GD:
        try:
            raw = io.open(ROOT + p, encoding='utf-8').read()
        except OSError:
            continue
        lines = raw.split('\n')
        for ln, line in enumerate(lines, 1):
            code = line.split('#')[0]
            code_ns = re.sub(r'"[^"]*"|\'[^\']*\'', '""', code)
            # 声明层
            for mm in re.finditer(r'\b(?:func|var|const|signal|class_name)\s+([A-Za-z_]\w*)', code_ns):
                t = mm.group(1)
                if snake_inside(t) and not allowed_token(t) and t not in DECL:
                    problems.append(('decl', p, ln, t, line.strip()[:110]))
            # 参数层：用下划线开头且体内被使用（未使用参数才允许 _）
            fm = re.search(r'func\s+[A-Za-z_]\w*\s*\(([^)]*)\)', code_ns)
            if fm:
                body = '\n'.join(lines[ln-1:])
                for part in fm.group(1).split(','):
                    nm = part.strip().split(':')[0].split('=')[0].strip()
                    if nm.startswith('_') and not nm.startswith('__') and len(nm) > 1:
                        if re.search(r'\b' + re.escape(nm) + r'\b', body.split('(',1)[1] if '(' in body else ''):
                            problems.append(('param_used_uscore', p, ln, nm, line.strip()[:110]))
            # 点号层
            for mm in re.finditer(r'\.([A-Za-z_]\w*)', code_ns):
                t = mm.group(1)
                if not snake_inside(t) and not t.startswith('_'):
                    continue
                if t in ENG or t in BUILTIN:
                    continue
                if t in DECL and t not in FUNCS:
                    continue  # 现声明
                if t in SHADER_U:
                    continue
                problems.append(('dot', p, ln, t, line.strip()[:110]))
            # 门字符串
            for gm in re.finditer(r'(call_deferred|has_method|has_signal|emit_signal|call|connect)\(\s*"([^"]*)"', code):
                kind, name = gm.group(1), gm.group(2)
                if kind == 'emit_signal' and name in ENGINE_SIGNALS:
                    continue
                if kind == 'connect' and name in ENGINE_SIGNALS:
                    continue
                if kind in ('has_method', 'call', 'call_deferred') and name in ENG:
                    continue
                if kind in ('has_signal',) and name in ENGINE_SIGNALS:
                    continue
                target_ok = name in FUNCS or name in SIGNALS or name in ENG or name in ENGINE_SIGNALS
                if not target_ok:
                    gate_unresolved.append((p, ln, kind, name, line.strip()[:110]))
            # 预载路径
            for lm in re.finditer(r'(?:preload|load)\(\s*"(res://[^"]+)"', code):
                rel = lm.group(1)[len('res://'):]
                fp = ROOT + rel
                if not os.path.exists(fp):
                    path_missing.append((p, ln, lm.group(1), line.strip()[:110]))
            # 字符串层（蛇形键粗筛）
            for sm in re.finditer(r'"([^"]*)"', line):
                v = sm.group(1)
                if not v or v.startswith(STRING_EXEMPT_PREFIX):
                    continue
                if v.endswith(('.png', '.json', '.webp', '.tscn', '.gd', '.mp3', '.wav', '.tres', '.gdshader')):
                    continue
                for tm in re.finditer(r'[A-Za-z0-9][A-Za-z0-9_]*(?:_[A-Za-z0-9]+)+', v):
                    t = tm.group(0)
                    if allowed_token(t):
                        continue
                    problems.append(('string', p, ln, t, v[:110]))

scan_tokens()

# ---------- 4) 文件名 ----------
for p in ALL_GD:
    base = os.path.basename(p)[:-3]
    if snake_inside(base) or base[0].islower():
        if base in ('main',):
            continue
        file_bad.append(p)

# ---------- 5) tscn：ext_resource 路径 + connection method ----------
tscn_gate = []
tscn_missing = []
for p in walk_tscn():
    try:
        txt = io.open(ROOT + p, encoding='utf-8').read()
    except OSError:
        continue
    for lm in re.finditer(r'\[ext_resource[^\]]*path="([^"]+)"', txt):
        v = lm.group(1)
        if v.startswith('res://') and not os.path.exists(ROOT + v[len('res://'):]):
            tscn_missing.append((p, v))
    for cm in re.finditer(r'\[connection[^\]]*?signal="([^"]+)"[^\]]*?method="([^"]+)"', txt):
        sig, meth = cm.group(1), cm.group(2)
        if meth in FUNCS or meth in ENG:
            continue
        tscn_gate.append((p, sig, meth))

# ---------- 输出 ----------
def dump(kind, rows):
    print('\n### %s: %d' % (kind, len(rows)))
    for r in rows[:400]:
        print(' | '.join(str(x) for x in r))

print('files scanned: %d gd, %d tscn' % (len(ALL_GD), len(walk_tscn())))
from collections import Counter
cnt = Counter(x[0] for x in problems)
print('problem kinds:', dict(cnt))
for k in ['decl', 'param_used_uscore', 'dot', 'string']:
    dump(k, [x for x in problems if x[0] == k])
dump('gate_unresolved', gate_unresolved)
dump('preload_missing', path_missing)
dump('file_bad', file_bad)
dump('tscn_ext_missing', tscn_missing)
dump('tscn_conn_unresolved', tscn_gate)
