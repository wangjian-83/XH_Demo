import re, glob, collections

FILES = sorted(glob.glob('Addons/data_editor/*.gd'))
ENGINE = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
          '_notification','_init','_enter_tree','_exit_tree','_draw','_to_string','_get','_set',
          '_get_property_list','_validate_property','_can_drop_data','_drop_data','_get_drag_data',
          '_make_custom_tooltip','_has_point','_get_configuration_warnings'}

def parts(name):
    return [p for p in name.strip('_').split('_') if p]

def camel(name):
    ps = parts(name)
    if not ps: return name
    out = ps[0][0].lower() + ps[0][1:]
    for p in ps[1:]:
        out += p[0].upper() + p[1:]
    return out

def pascal(name):
    c = camel(name)
    return c[0].upper() + c[1:]

funcs = {}   # old -> set(files)
existing_funcs = collections.defaultdict(set)
members = collections.defaultdict(dict)  # file -> old -> new
signals = collections.defaultdict(dict)
consts = collections.defaultdict(dict)
inner_vars = collections.defaultdict(list)

for p in FILES:
    lines = open(p, encoding='utf-8').read().split('\n')
    depth_func = None
    for ln, raw in enumerate(lines, 1):
        code = raw.split('#', 1)[0]
        stripped = code.strip()
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', stripped)
        if m:
            n = m.group(2)
            if n in ENGINE:
                continue
            existing_funcs[p].add(n)
            if '_' in n or n[0].islower() or n.startswith('_'):
                funcs.setdefault(n, set()).add(p)
            continue
        m = re.match(r'^(static\s+)?var\s+([A-Za-z0-9_]+)\b', stripped)
        if m and not raw.startswith((' ', '\t')) or (m and raw[:1] in (' ', '\t') and False):
            pass
    # simple member detection: top-level var (no leading whitespace)
    for ln, raw in enumerate(lines, 1):
        if not raw or raw[0] in ' \t':
            continue
        code = raw.split('#', 1)[0].strip()
        m = re.match(r'^(static\s+)?var\s+([A-Za-z0-9_]+)\b', code)
        if m:
            n = m.group(2)
            new = camel(n) if (n.startswith('_') or '_' in n) else None
            if new and new != n:
                members[p][n] = new
        m = re.match(r'^signal\s+([A-Za-z0-9_]+)', code)
        if m:
            n = m.group(1)
            if '_' in n or n[0].islower() or n.startswith('_'):
                signals[p][n] = pascal(n)
        m = re.match(r'^const\s+([A-Za-z0-9_]+)\b', code)
        if m:
            n = m.group(1)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
                consts[p][n] = n.upper()

# method target collisions across all files
target = collections.defaultdict(set)
for old, fs in funcs.items():
    target[pascal(old)].add(old)
print('== method target collisions:')
for t, olds in sorted(target.items()):
    if len(olds) > 1:
        print('  ', t, '<-', sorted(olds))
# collisions with existing compliant names in same file
print('== method target vs existing name in same file:')
for old, fs in sorted(funcs.items()):
    t = pascal(old)
    for f in fs:
        if t in existing_funcs[f] and t != old:
            print('  ', f, ':', old, '->', t, '(clash with existing', t, ')')
print('== member renames:')
for f, mp in members.items():
    for o, n in mp.items():
        print('  ', f, o, '->', n)
print('== signals:')
for f, mp in signals.items():
    for o, n in mp.items():
        print('  ', f, o, '->', n)
print('== consts:')
for f, mp in consts.items():
    for o, n in mp.items():
        print('  ', f, o, '->', n)
