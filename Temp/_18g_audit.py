# -*- coding: utf-8 -*-
# 17H 独立复查（只读）：声明级 + token 级 + 点号层 + 字符串层 + tscn
import re, io, sys, os

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD'
D = 'tests/'
FILES = ['BattleCenterProbe.gd', 'BattleCtxProbe.gd', 'BattleDefenderRewardProbe.gd', 'BattleItemAoeProbe.gd', 'BattleItemDataProbe.gd', 'BattleItemEditorProbe.gd', 'BattleItemPanelIntegrationProbe.gd', 'BattleItemPanelProbe.gd', 'BattleItemProbe.gd', 'BattleItemRulesProbe.gd', 'BattleItemSchemaProbe.gd', 'BattleItemUiProbe.gd', 'BattleItemsRealSaveProbe.gd', 'BattlePartyRosterProbe.gd', 'BattleRequestProbe.gd', 'BattleRoundsProbe.gd', 'BattleRuneProbe.gd', 'BattleSettlementProbe.gd', 'BattleThrowRuneProbe.gd', 'BattleUseSchemaProbe.gd', 'BattleWeaponThrowProbe.gd', 'BuildingGridProbe.gd', 'DefeatUiLockProbe.gd', 'EliteDropProbe.gd', 'EnemyEquipProbe.gd', 'EnemyLootProbe.gd', 'HeadlessBattleProbe.gd', 'HeadlessRewardsProbe.gd', 'HeadlessSettlementProbe.gd', 'MineGridProbe.gd', 'PendingDefeatReloadProbe.gd', 'WorldBattleAudioProbe.gd', 'WorldBattleGuardProbe.gd', 'WorldBattleModuleProbe.gd', 'BattleLocomotionUnit.gd', 'Grid.gd']
TSCN = ''

ENGINE_CB = {
    '_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_shortcut_input','_unhandled_key_input','_input_event','_notification','_init',
    '_static_init','_enter_tree','_exit_tree','_draw','_to_string','_get','_set',
    '_get_property_list','_validate_property','_get_configuration_warnings',
}
# 引擎全局函数/内建（snake 含下划线）白名单（token 层）
ENGINE_GLOBAL = {
    'is_instance_valid','is_instance_id_valid','instance_from_id','is_same','str_to_var',
    'var_to_str','var_to_bytes','bytes_to_var','char','push_error','push_warning','print_rich',
    'printraw','type_convert','type_string','weakref','nearest_po2','max','min','clamp',
    'lerp','sign','wrap','snapped','deg_to_rad','rad_to_deg','linear_to_db','db_to_linear',
    'floori','ceili','roundi','absi','signi','snappedf','floorf','ceilf','roundf','lerpf',
    'clampf','clampi','posmod','fposmod','move_toward','rotate_toward','angle_difference',
    'bezier_interpolate','remap','smoothstep','is_equal_approx','is_zero_approx','is_finite',
    'is_inf','is_nan','hash','hash_fnv1a','randomize','seed','get_stack','print_stack',
    'instance_from_id','ObjectDB','load','preload',
}
# 字符串层：引擎/主题属性键白名单（按前缀/全名）
ENGINE_KEYS = {
    'font_color','font_size','font_outline_color','outline_size','line_spacing',
    'h_separation','v_separation','clip_text','clip_contents','text_overrun_behavior',
    'autowrap_mode','layout_mode','size_flags_horizontal','size_flags_vertical',
    'position','size','custom_minimum_size','alignment','expand_icon','expand_margin',
    'mouse_filter','tooltip_text','text_direction','language','theme_type_variation',
    'unique_name_in_owner','process_mode','visible','modulate','self_modulate',
    'anchors_preset','grow_horizontal','grow_vertical','focus_mode','tab_focus',
}
def key_exempt(k):
    if k in ENGINE_KEYS: return True
    for pre in ('font_','margin_','offset_','anchor_','custom_minimum','size_flags_',
                'theme_override_','physics_','input_','display_','rendering_','window_',
                'gui_','application_','debug_','editor_','layer_','texture_','style_',
                'hint_','metadata/','nodes/','_'):
        if k.startswith(pre): return True
    return False

ID_SNAKE = re.compile(r'^.*[A-Za-z0-9]_.*')  # 内部含下划线

def snake_inside(n):
    t = n.lstrip('_')
    return '_' in t

ENGINE_API = set(x.strip() for x in io.open(ROOT+'/Temp/EngineNames.txt',encoding='utf-8') if x.strip())
ENGINE_API |= ENGINE_GLOBAL

problems = []   # (file, line, kind, ident, text)

def add(f, ln, kind, ident, text):
    problems.append((f, ln, kind, ident, text.rstrip()))

def split_code(raw):
    """逐行返回 (code_seg, strings[(line,col,text)]), 处理 # 注释与多行字符串"""
    out_code = []   # list of code text per line (strings replaced by spaces)
    out_str = []
    state = None    # None / '"' / "'" / '"""' / "'''"
    for ln, line in enumerate(raw.split('\n'), 1):
        i, n = 0, len(line)
        code = []
        buf = []
        while i < n:
            c = line[i]
            if state is None:
                if c == '#':
                    # rest is comment
                    code.append(' ' * (n - i))
                    break
                if line.startswith('"""', i):
                    state = '"""'; buf = []; i += 3; continue
                if line.startswith("'''", i):
                    state = "'''"; buf = []; i += 3; continue
                if c == '"':
                    state = '"'; buf = []; code.append(' '); i += 1; continue
                if c == "'":
                    state = "'"; buf = []; code.append(' '); i += 1; continue
                code.append(c); i += 1; continue
            else:
                if state in ('"', "'"):
                    if c == '\\' and i + 1 < n:
                        buf.append(line[i:i+2]); i += 2; continue
                    if (state == '"' and c == '"') or (state == "'" and c == "'"):
                        out_str.append((ln, ''.join(buf)))
                        state = None; i += 1; continue
                    buf.append(c); i += 1; continue
                else:  # triple
                    if line.startswith(state, i):
                        out_str.append((ln, ''.join(buf)))
                        state = None; i += 3; continue
                    buf.append(c); i += 1
        out_code.append(''.join(code))
    return out_code, out_str

def line_indent(s):
    return len(s) - len(s.lstrip(' \t'))

for fname in FILES:
    path = ROOT + '/' + D + fname
    raw = io.open(path, encoding='utf-8').read()
    lines = raw.split('\n')
    code, strs = split_code(raw)
    n = len(lines)

    # ---- 声明级 ----
    func_spans = []  # (indent, start, end)
    for i, cl in enumerate(code):
        m = re.match(r'^(\s*)func\s+([A-Za-z_]\w*)', cl)
        if m:
            find = line_indent(cl)
            j = i + 1
            while j < n:
                if lines[j].strip() == '':
                    j += 1; continue
                if line_indent(lines[j]) <= find:
                    break
                j += 1
            func_spans.append((find, i, j, m.group(2)))

    def in_func(idx):
        for find, s, e, nm in func_spans:
            if s < idx < e:
                return (find, s, e, nm)
        return None

    for i, cl in enumerate(code):
        ln = i + 1
        fs = in_func(i)
        # class_name
        m = re.match(r'^\s*class_name\s+([A-Za-z_]\w*)', cl)
        if m and snake_inside(m.group(1)):
            add(fname, ln, 'class_name', m.group(1), lines[i])
        # func
        m = re.match(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', cl)
        if m:
            nm = m.group(1)
            if nm in ENGINE_CB: pass
            elif snake_inside(nm) or nm.startswith('_'):
                add(fname, ln, 'func', nm, lines[i])
        # signal
        m = re.match(r'^\s*signal\s+([A-Za-z_]\w*)', cl)
        if m and snake_inside(m.group(1)):
            add(fname, ln, 'signal', m.group(1), lines[i])
        # enum
        m = re.match(r'^\s*enum\s+([A-Za-z_]\w*)', cl)
        if m and snake_inside(m.group(1)):
            add(fname, ln, 'enum', m.group(1), lines[i])
        # const
        m = re.match(r'^\s*const\s+([A-Za-z_]\w*)', cl)
        if m:
            nm = m.group(1)
            if not re.match(r'^[A-Z][A-Z0-9_]*$', nm):
                add(fname, ln, 'const', nm, lines[i])
        # var (member vs local)
        m = re.match(r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)', cl)
        if m:
            nm = m.group(1)
            if fs is None:
                # 成员：Pascal 或 camel，无下划线
                if '_' in nm:
                    add(fname, ln, 'member', nm, lines[i])
            else:
                # 局部：_camel
                if not re.match(r'^_[a-z0-9]', nm) and not re.match(r'^_[A-Z]', nm):
                    add(fname, ln, 'local-prefix', nm, lines[i])
                elif '_' in nm.lstrip('_'):
                    add(fname, ln, 'local', nm, lines[i])
        # for 循环变量
        m = re.match(r'^\s*for\s+([A-Za-z_]\w*)', cl)
        if m:
            nm = m.group(1)
            if not re.match(r'^_[a-z]', nm):
                add(fname, ln, 'forvar', nm, lines[i])
            elif '_' in nm.lstrip('_'):
                add(fname, ln, 'forvar', nm, lines[i])
        # enum 成员（同一行或下一行块内）
    # enum 成员扫描
    m = re.search(r'enum\s+[A-Za-z_]\w*\s*\{([^}]*)\}', raw)
    for em in re.finditer(r'enum\s+[A-Za-z_]\w*\s*\{', raw):
        st = em.end()
        depth = 1; j = st
        while j < len(raw) and depth:
            if raw[j] == '{': depth += 1
            elif raw[j] == '}': depth -= 1
            j += 1
        body = raw[st:j-1]
        for mm in re.finditer(r'([A-Za-z_]\w*)\s*(?:=[^,}]*)?(?:,|$)', body, re.M):
            nm = mm.group(1)
            if not re.match(r'^[A-Z][A-Z0-9_]*$', nm):
                add(fname, raw[:st+mm.start()].count('\n')+1, 'enum-member', nm, 'enum member ' + nm)

    # ---- 参数（按函数签名 + 使用判定）----
    for find, s, e, fnm in func_spans:
        sig = code[s]
        k = s
        while sig.count('(') - sig.count(')') > 0 and k + 1 < e:
            k += 1; sig += ' ' + code[k]
        ps, pe = sig.find('('), sig.rfind(')')
        body = '\n'.join(code[k+1:e])
        if ps >= 0 and pe > ps:
            for p in sig[ps+1:pe].split(','):
                p = p.strip()
                if not p: continue
                pm = re.match(r'([A-Za-z_]\w*)', p)
                if not pm: continue
                pn = pm.group(1)
                used = re.search(r'\b' + re.escape(pn) + r'\b', body) is not None
                if used:
                    if snake_inside(pn) or pn.startswith('_'):
                        add(fname, s + 1, 'param-used', pn, 'func ' + fnm)
                else:
                    if not pn.startswith('_') and '_' in pn:
                        add(fname, s + 1, 'param-unused', pn, 'func ' + fnm)

    # ---- token 级：代码段内所有含内下划线的标识符 ----
    for i, cl in enumerate(code):
        for m in re.finditer(r'\b[A-Za-z_]\w*\b', cl):
            tok = m.group(0)
            if not snake_inside(tok):
                continue
            if tok.startswith('_') and '_' not in tok[1:]:
                continue
            if re.match(r'^[A-Z][A-Z0-9_]*$', tok):
                continue
            if tok in ENGINE_CB or tok in ENGINE_API:
                continue
            add(fname, i + 1, 'token', tok, lines[i])
    # ---- 点号层 ----
    for i, cl in enumerate(code):
        for m in re.finditer(r'\.([A-Za-z_]\w*)', cl):
            tok = m.group(1)
            if not snake_inside(tok):
                continue
            if tok in ENGINE_API or tok in ENGINE_CB:
                continue
            add(fname, i + 1, 'dot', tok, lines[i])
    # ---- 字符串层 ----
    for ln, sv in strs:
        for m in re.finditer(r'[A-Za-z0-9][A-Za-z0-9_]*(?:_[A-Za-z0-9]+)+', sv):
            tok = m.group(0)
            if key_exempt(tok) or tok in ENGINE_API:
                continue
            add(fname, ln, 'string', tok, sv)

# ---- tscn ----
tscn_path = ''
traw = ''
traw = ''
for i, line in enumerate(traw.split('\n'), 1):
    m = re.search(r'path="([^"]+)"', line)
    if m:
        p = m.group(1)
        if p.startswith('res://'):
            fs = ROOT + '/' + p[len('res://'):]
            if not os.path.exists(fs):
                add(TSCN, i, 'tscn-missing', p, line)
        if re.search(r'[a-z0-9]_[a-z]', p.split('/')[-1]):
            add(TSCN, i, 'tscn-path-snake', p, line)
    # 其余引号值中的蛇形（排除属性键左侧）
    vm = re.match(r'^\s*([A-Za-z_][\w/:]*)\s*=\s*(.*)$', line)
    if vm:
        key, val = vm.group(1), vm.group(2)
        if '.' in key or '/' in key or key in ENGINE_KEYS or key_exempt(key):
            continue
        for mm in re.finditer(r'"([^"]*)"', val):
            v = mm.group(1)
            for sm in re.finditer(r'[A-Za-z0-9][A-Za-z0-9_]*(?:_[A-Za-z0-9]+)+', v):
                tok = sm.group(0)
                if key_exempt(tok): continue
                if v.startswith('res://') or v.startswith('user://'): continue
                add(TSCN, i, 'tscn-value', tok, line)
    # node name
    nm = re.match(r'^\[node\s+name="([^"]+)"', line)
    if nm and re.search(r'[a-z0-9]_[a-z]', nm.group(1)):
        add(TSCN, i, 'tscn-node', nm.group(1), line)

# ---- 自赋值/自比较 ----
for fname in FILES:
    raw = io.open(ROOT + '/' + D + fname, encoding='utf-8').read()
    for i, line in enumerate(raw.split('\n'), 1):
        if re.match(r'^\s*([\w.]+) = \1$', line.strip()):
            add(fname, i, 'self-assign', '', line)
        if re.search(r'^self\.(\w+)\s*=\s*self\.\1$', line.strip()):
            add(fname, i, 'self-assign', '', line)

# ---- 重复 func ----
for fname in FILES:
    raw = io.open(ROOT + '/' + D + fname, encoding='utf-8').read()
    code, _ = split_code(raw)
    names = {}
    for i, cl in enumerate(code):
        m = re.match(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', cl)
        if m:
            names.setdefault(m.group(1), []).append(i + 1)
    for nm, lns in names.items():
        if len(lns) > 1:
            add(fname, lns[0], 'dup-func', nm, str(lns))

from collections import Counter
c = Counter(p[2] for p in problems)
print('TOTAL', len(problems))
for k, v in sorted(c.items()):
    print('  %-14s %d' % (k, v))
for p in problems:
    print('%s:%d [%s] %s | %s' % (p[0], p[1], p[2], p[3], p[4][:160]))
