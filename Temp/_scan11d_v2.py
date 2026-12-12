import re, io

# 独立复核：用 token 流 + 行级状态机，避免与上一版扫描器共享逻辑
files = [
 "Assets/Scripts/Adventure/MonsterWorld.gd",
 "Assets/Scripts/Adventure/MonsterBrain.gd",
 "Assets/Scripts/Adventure/MonsterScheduler.gd",
 "Assets/Scripts/Adventure/WorldMonsterBridge.gd",
 "Assets/Scripts/Adventure/WorldMonsterLedger.gd",
 "Assets/Scripts/Adventure/WorldEnemyGrowth.gd",
 "Assets/Scripts/Adventure/WorldTeamLedger.gd",
 "Assets/Scripts/Adventure/WorldTeamView.gd",
 "Assets/Scripts/Adventure/WorldBattleBridge.gd",
]
ENGINE_CB = {"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
 "_get","_set","_get_property_list","_validate_property","_get_configuration_warnings",
 "_shortcut_input","_unhandled_key_input","_input_event","_property_get_revert","_property_can_revert"}

def strip_code(raw):
    """returns list of (lineno, code_only_line), removing comments and string contents"""
    out = []
    triple = None
    for ln, line in enumerate(raw, 1):
        buf = []
        i, n = 0, len(line)
        while i < n:
            if triple:
                if line.startswith(triple, i):
                    triple = None; i += 3
                else:
                    i += 1
                continue
            if line.startswith('"""', i):
                triple = '"""'; i += 3; continue
            c = line[i]
            if c == '#':
                break
            if c == '"' or c == "'":
                q = c; j = i+1
                while j < n:
                    if line[j] == '\\' and j+1 < n: j += 2; continue
                    if line[j] == q: break
                    j += 1
                buf.append(' _STR_ ')
                i = j+1
                continue
            buf.append(c); i += 1
        out.append((ln, ''.join(buf)))
    return out

def snake(n):
    return '_' in n.strip('_')

report = []
for f in files:
    base = f.split('/')[-1]
    raw = io.open(f, encoding='utf-8').read().split('\n')
    code = strip_code(raw)
    # collect func ranges by scanning indentation of 'func' lines
    funcs = []
    for idx, (ln, c) in enumerate(code):
        m = re.match(r'^([ \t]*)func\s+([A-Za-z_][A-Za-z0-9_]*)?\s*\(', c)
        if m:
            funcs.append((idx, ln, len(m.group(1).expandtabs(4)), m.group(2) or ''))
    for k, (idx, ln, ind, name) in enumerate(funcs):
        # find end: next line with indent <= ind that is not blank and not continuation
        end = len(code)
        for j in range(idx+1, len(code)):
            c2 = code[j][1]
            if not c2.strip():
                continue
            if len(c2) - len(c2.lstrip()) <= ind and not c2.lstrip().startswith(('.', ':', ')', ']', '}', 'and ', 'or ')):
                # heuristic: a statement at <= indent ends the function, but only if it's a declaration-ish
                if re.match(r'^[ \t]*(func|var|const|signal|enum|@|class|static|#)', c2) or re.match(r'^[ \t]*[A-Za-z_]+\s*\(', c2) is None:
                    end = j; break
        # name check
        if name and name not in ENGINE_CB and not re.match(r'^[A-Z][A-Za-z0-9]*$', name):
            report.append((base, ln, 'func', name))
        # params
        sig = ' '.join(code[t][1] for t in range(idx, min(idx+5, len(code))))
        mm = re.search(r'\(([^)]*)\)', sig)
        if mm:
            body = '\n'.join(code[t][1] for t in range(idx, end))
            for part in mm.group(1).split(','):
                part = part.strip()
                pm = re.match(r'([A-Za-z_][A-Za-z0-9_]*)', part)
                if not pm: continue
                p = pm.group(1)
                if p in ('void',): continue
                # skip types by checking if part looks like 'name: Type'
                used = len(re.findall(r'\b'+re.escape(p)+r'\b', body)) > 1
                if p.startswith('_') and p != '_' and used:
                    report.append((base, ln, 'param_used_with_underscore', p))
                if not p.startswith('_') and not used:
                    report.append((base, ln, 'param_unused_no_underscore', p))
                if not p.startswith('_') and snake(p):
                    report.append((base, ln, 'param_snake', p))
    # declarations line-wise
    for idx, (ln, c) in enumerate(code):
        ind = len(c) - len(c.lstrip())
        s = c.strip()
        m = re.match(r'(?:@[A-Za-z_]+(?:\([^)]*\))?\s*)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if m:
            nm = m.group(1)
            if ind == 0:
                if nm.startswith('_'): report.append((base, ln, 'member_underscore', nm))
                if snake(nm): report.append((base, ln, 'member_snake', nm))
            else:
                if not nm.startswith('_'): report.append((base, ln, 'local_noprefix', nm))
                elif snake(nm): report.append((base, ln, 'local_snake', nm))
        m2 = re.match(r'for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\b', s)
        if m2:
            nm = m2.group(1)
            if not nm.startswith('_'): report.append((base, ln, 'for_noprefix', nm))
            elif snake(nm): report.append((base, ln, 'for_snake', nm))
        m3 = re.match(r'const\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if m3 and not re.match(r'^[A-Z][A-Z0-9_]*$', m3.group(1)):
            report.append((base, ln, 'const_bad', m3.group(1)))
        m4 = re.match(r'signal\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if m4 and snake(m4.group(1)): report.append((base, ln, 'signal_snake', m4.group(1)))
        m5 = re.match(r'enum\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if m5 and snake(m5.group(1)): report.append((base, ln, 'enum_snake', m5.group(1)))
        # match bindings
        if not re.match(r'(var|const|func|for)\b', s):
            for bm in re.finditer(r'\bvar\s+([A-Za-z_][A-Za-z0-9_]*)', c):
                nm = bm.group(1)
                if nm.startswith('_'):
                    if snake(nm): report.append((base, ln, 'match_bind_snake', nm))
                elif snake(nm) or nm[0].isupper():
                    report.append((base, ln, 'match_bind_bad', nm))

print("TOTAL:", len(report))
for r in report:
    print(r)
