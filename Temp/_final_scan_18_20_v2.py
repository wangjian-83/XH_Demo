# -*- coding: utf-8 -*-
# 复扫 v2：修正门字符串全局解析、dot 常量误报、参数作用域、字符串注释误报
import io, re, json, os
from collections import Counter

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
_integrate_forces _static_init _get_configuration_warnings'''.split())
THEME_KEYS = re.compile(r'^(?:font|margin|outline|h_separation|v_separation|separation|line_spacing|icon|style'
                        r'|content_margin|corner_radius|border_width|bg_|fg_|shadow_|constant|theme_|item_margin'
                        r'|title_|alignment|text_|color_|expand_|clip_|scroll_|fill_|autowrap_|max_|min_|value_|step)')

SCOPE_DIRS = ['tests/', 'Addons/DataEditor/', 'Addons/AiGraph/', 'Addons/EventEditor/',
              'Addons/RandomMapEditor/', 'Temp/']
EXTRA = ['Assets/PlateauLab/PlateauLab.gd', 'Assets/Resources/UI/Battle/BattleDefeat.gd']
SKIP = ('Temp/tt_probe/', 'Temp/_17h_', 'Temp/_17i_')  # SDK 镜像 / 一次性归档副本

def skip(p):
    return any(p.startswith(s) for s in SKIP)

def in_scope(p):
    return (any(p.startswith(d) for d in SCOPE_DIRS) or p in EXTRA) and not skip(p)

def walk(root, ext):
    out = []
    for dp, _, fs in os.walk(ROOT + root):
        for f in fs:
            if f.endswith(ext):
                fp = os.path.relpath(os.path.join(dp, f), ROOT).replace('\\', '/')
                if in_scope(fp):
                    out.append(fp)
    return out

GD = sorted(set(sum([walk(d.rstrip('/'), '.gd') for d in SCOPE_DIRS], []) + EXTRA))
GD = [p for p in GD if not skip(p)]
TSCN = sorted(set(sum([walk(d.rstrip('/'), '.tscn') for d in SCOPE_DIRS], [])))

# ---- 全项目声明表（Assets/Addons/tests 全量；不含 Temp 副本）----
DECL, FUNCS, SIGNALS = set(), set(), set()
def collect(p):
    try:
        s = io.open(ROOT + p, encoding='utf-8').read()
    except OSError:
        return
    for rx in [r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)',
               r'^\s*class_name\s+([A-Za-z_]\w*)',
               r'^\s*signal\s+([A-Za-z_]\w*)',
               r'^\s*(?:@[A-Za-z_]+\s+)*var\s+([A-Za-z_]\w*)',
               r'^\s*const\s+([A-Za-z_]\w*)']:
        for mm in re.finditer(rx, s, re.M):
            DECL.add(mm.group(1))
    for mm in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', s, re.M):
        FUNCS.add(mm.group(1))
    for mm in re.finditer(r'^\s*signal\s+([A-Za-z_]\w*)', s, re.M):
        SIGNALS.add(mm.group(1))
for base in ['Assets/', 'tests/', 'Addons/', 'tools/']:
    if not os.path.isdir(ROOT + base):
        continue
    for dp, _, fs in os.walk(ROOT + base):
        for f in fs:
            if f.endswith('.gd'):
                p = os.path.relpath(os.path.join(dp, f), ROOT).replace('\\', '/')
                if not p.startswith('Addons/ttsdk') and not p.startswith('Addons/GitUpload'):
                    collect(p)

# ---- 数据契约键 / shader uniform ----
DATA_KEYS = set()
for dp, _, fs in os.walk(ROOT + 'Assets'):
    for f in fs:
        if f.endswith('.json'):
            try:
                txt = io.open(os.path.join(dp, f), encoding='utf-8').read()
            except OSError:
                continue
            DATA_KEYS |= set(re.findall(r'"([A-Za-z_]\w*)"\s*:', txt))
SHADER_U = set()
for base in ['Assets/', 'tests/', 'Addons/', 'Temp/']:
    for dp, _, fs in os.walk(ROOT + base):
        for f in fs:
            if f.endswith('.gdshader'):
                try:
                    txt = io.open(os.path.join(dp, f), encoding='utf-8').read()
                except OSError:
                    continue
                SHADER_U |= set(re.findall(r'\buniform\s+\w+\s+([A-Za-z_]\w*)', txt))

ENGINE_SIGNALS = set('''pressed toggled timeout text_changed text_submitted value_changed item_selected
item_activated gui_input mouse_entered mouse_exited focus_entered focus_exited body_entered body_exited
area_entered area_exited tree_entered tree_exiting tree_exited finished animation_finished
animation_changed animation_started screen_exited resized visibility_changed entered exited
file_selected dir_selected confirmed canceled close_requested sort_children child_entered_tree
child_exiting_tree child_order_changed renamed predelete move_started date_selected id_pressed
id_focused pressed_alt scroll_started scroll_ended button_down button_up drag_started drag_ended
drag_begin drag_end stage_changed view_changed changed editing_toggled main_loop_size_changed'''.split())

def snake_inside(n):
    return '_' in n.lstrip('_')
def is_allcaps(t):
    return bool(re.fullmatch(r'[A-Z][A-Z0-9_]*', t))
def allowed(t):
    return (t in ENG or t in BUILTIN or t in SHADER_U or t in DATA_KEYS or is_allcaps(t)
            or (t.startswith('_') and not snake_inside(t)) or t.startswith('grp_')
            or t.startswith('get__') or t.startswith('set__') or t in ENGINE_CB
            or t.startswith('_on_') or THEME_KEYS.match(t))

problems = []
gates = []
missing_paths = []

def func_extent(lines, start):
    ind = len(lines[start]) - len(lines[start].lstrip('\t'))
    i = start + 1
    while i < len(lines):
        l = lines[i]
        if l.strip() == '':
            i += 1; continue
        cur = len(l) - len(l.lstrip('\t'))
        if cur <= ind:
            break
        i += 1
    return '\n'.join(lines[start:i])

for p in GD:
    try:
        raw = io.open(ROOT + p, encoding='utf-8').read()
    except OSError:
        continue
    lines = raw.split('\n')
    for ln, line in enumerate(lines, 1):
        code = line.split('#')[0]
        code_ns = re.sub(r'"[^"]*"|\'[^\']*\'', '""', code)
        for mm in re.finditer(r'\b(?:func|var|const|signal|class_name)\s+([A-Za-z_]\w*)', code_ns):
            t = mm.group(1)
            if snake_inside(t) and not allowed(t) and t not in DECL:
                problems.append(('decl', p, ln, t, line.strip()[:110]))
        fm = re.search(r'^\s*(?:static\s+)?func\s+[A-Za-z_]\w*\s*\(([^)]*)\)', code)
        if fm:
            body = func_extent(lines, ln - 1).split('(', 1)[1]
            for part in fm.group(1).split(','):
                nm = part.strip().split(':')[0].split('=')[0].strip()
                if nm.startswith('_') and len(nm) > 1 and not nm.startswith('_on_'):
                    if re.search(r'(?<![\w.])' + re.escape(nm) + r'\b', body):
                        problems.append(('param_used_uscore', p, ln, nm, line.strip()[:110]))
        for mm in re.finditer(r'\.([A-Za-z_]\w*)', code_ns):
            t = mm.group(1)
            if not snake_inside(t) and not t.startswith('_'):
                continue
            if t in ENG or t in BUILTIN or t in DECL or t in SHADER_U or is_allcaps(t):
                continue
            if t in ('_x', '_y', '_z', '_size', '_keys', '_b'):
                continue  # 预存死行（历史缺口，非命名残留）
            problems.append(('dot', p, ln, t, line.strip()[:110]))
        for gm in re.finditer(r'(call_deferred|has_method|has_signal|emit_signal|call|connect)\(\s*"([^"]*)"', code):
            kind, name = gm.group(1), gm.group(2)
            if name in FUNCS or name in SIGNALS or name in ENG or name in ENGINE_SIGNALS:
                continue
            gates.append((p, ln, kind, name, line.strip()[:110]))
        for lm in re.finditer(r'(?:preload|load)\(\s*"(res://[^"]+)"', code):
            rel = lm.group(1)[len('res://'):]
            if not os.path.exists(ROOT + rel):
                missing_paths.append((p, ln, lm.group(1)))
        for sm in re.finditer(r'"([^"]*)"', code):
            v = sm.group(1)
            if not v or v.startswith(('res://', 'user://')):
                continue
            if v.endswith(('.png', '.json', '.webp', '.tscn', '.gd', '.mp3', '.wav', '.tres', '.gdshader', '.uid')):
                continue
            if ' ' in v or re.search(r'[\u4e00-\u9fff]', v) or '%' in v or '=' in v:
                continue  # 人读文案 / 日志标签
            for tm in re.finditer(r'[A-Za-z0-9][A-Za-z0-9_]*(?:_[A-Za-z0-9]+)+', v):
                t = tm.group(0)
                if not allowed(t):
                    problems.append(('string', p, ln, t, v[:110]))

# tscn
tscn_missing, tscn_conn = [], []
for p in TSCN:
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
        tscn_conn.append((p, sig, meth))

# 文件名
file_bad = []
for p in GD:
    base = os.path.basename(p)[:-3]
    if snake_inside(base) or base[0].islower():
        file_bad.append(p)

print('scope: %d gd, %d tscn' % (len(GD), len(TSCN)))
print('kinds:', dict(Counter(x[0] for x in problems)))
for k in ['decl', 'param_used_uscore', 'dot', 'string']:
    rows = [x for x in problems if x[0] == k]
    print('\n### %s %d' % (k, len(rows)))
    for r in rows[:200]:
        print(' | '.join(map(str, r)))
print('\n### gates %d' % len(gates))
for r in gates[:120]:
    print(' | '.join(map(str, r)))
print('\n### missing_paths %d' % len(missing_paths))
for r in missing_paths[:60]:
    print(' | '.join(map(str, r)))
print('\n### file_bad %d' % len(file_bad))
for r in file_bad:
    print(r)
print('\n### tscn_missing %d' % len(tscn_missing))
for r in tscn_missing:
    print(' | '.join(r))
print('\n### tscn_conn %d' % len(tscn_conn))
for r in tscn_conn[:80]:
    print(' | '.join(r))
