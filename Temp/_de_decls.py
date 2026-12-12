import re, glob, json, collections

FILES = sorted(glob.glob('Addons/data_editor/*.gd'))
ENGINE = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
          '_notification','_init','_enter_tree','_exit_tree','_draw','_to_string','_get','_set',
          '_get_property_list','_validate_property','_can_drop_data','_drop_data','_get_drag_data',
          '_make_custom_tooltip','_has_point','_structured_text_parser','_get_configuration_warnings'}

def camel(name):
    parts = [p for p in name.strip('_').split('_') if p]
    if not parts:
        return name
    out = parts[0][0].lower() + parts[0][1:]
    for p in parts[1:]:
        out += p[0].upper() + p[1:]
    return out

def pascal(name):
    c = camel(name)
    return c[0].upper() + c[1:]

report = {}
for p in FILES:
    decl = {'func': [], 'var': [], 'const': [], 'signal': [], 'enum': []}
    lines = open(p, encoding='utf-8').read().split('\n')
    for ln, raw in enumerate(lines, 1):
        code = raw.split('#', 1)[0]
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', code.strip())
        if m:
            decl['func'].append((ln, m.group(2))); continue
        m = re.match(r'^(static\s+)?var\s+([A-Za-z0-9_]+)\b', code.strip())
        if m:
            decl['var'].append((ln, m.group(2))); continue
        m = re.match(r'^const\s+([A-Za-z0-9_]+)\b', code.strip())
        if m:
            decl['const'].append((ln, m.group(1))); continue
        m = re.match(r'^signal\s+([A-Za-z0-9_]+)', code.strip())
        if m:
            decl['signal'].append((ln, m.group(1))); continue
        m = re.match(r'^enum\s+([A-Za-z0-9_]*)', code.strip())
        if m and m.group(1):
            decl['enum'].append((ln, m.group(1)))
    report[p] = decl

# print violating decls and detect collisions
for p, d in report.items():
    out = []
    targets = collections.Counter()
    def add(kind, ln, name, new):
        targets[(kind, new)] += 1
        out.append((ln, kind, name, new))
    for ln, n in d['func']:
        if n in ENGINE:
            continue
        if '_' in n or n[0].islower() or n.startswith('_'):
            add('func', ln, n, pascal(n))
    for ln, n in d['var']:
        if n.startswith('_'):
            add('var', ln, n, camel(n))
        elif '_' in n:
            add('var', ln, n, camel(n))
    for ln, n in d['const']:
        if not re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
            add('const', ln, n, n.upper())
    for ln, n in d['signal']:
        if '_' in n or n[0].islower() or n.startswith('_'):
            add('signal', ln, n, pascal(n))
    if out:
        print('##', p, len(out))
        coll = [k for k, v in targets.items() if v > 1]
        for o in out:
            print('   ', o)
        if coll:
            print('   !! COLLISIONS:', coll)
