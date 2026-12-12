import re, io

files = [
 "Assets/Scripts/Adventure/InteractionService.gd",
 "Assets/Scripts/Adventure/interactions/CallableProvider.gd",
 "Assets/Scripts/Adventure/interactions/ChestProvider.gd",
 "Assets/Scripts/Adventure/interactions/DigProvider.gd",
 "Assets/Scripts/Adventure/interactions/EnterProvider.gd",
 "Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd",
 "Assets/Scripts/Adventure/interactions/GatherProvider.gd",
 "Assets/Scripts/Adventure/interactions/InteractionGateway.gd",
 "Assets/Scripts/Adventure/interactions/InteractionProvider.gd",
 "Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd",
 "Assets/Scripts/Adventure/WorldDigView.gd",
 "Assets/Scripts/Adventure/WorldDigLedger.gd",
 "Assets/Scripts/Adventure/GatherNodeStore.gd",
 "Assets/Scripts/Adventure/WalkLogic.gd",
 "Assets/Scripts/Adventure/PathTask.gd",
]
ENGINE_CB = {"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
 "_get","_set","_get_property_list","_validate_property","_get_configuration_warnings",
 "_shortcut_input","_unhandled_key_input","_input_event","_property_get_revert","_property_can_revert"}
TYPE_WORDS = {"Vector2","Vector2i","Vector3","Dictionary","Array","String","int","float","bool",
 "Callable","Variant","Node","Node2D","Control","ColorRect","Rect2","Rect2i","PackedByteArray",
 "PackedInt32Array","PackedVector2Array","AStarGrid2D","RandomNumberGenerator","Object","Texture2D",
 "Image","ImageTexture","StringName","SceneTree","Resource","RefCounted","TextureRect","Label","Button"}

def strip_code(raw):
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

def parse_params(sig_text, body_text, base, ln, report):
    depth = 0
    parts = []
    cur = ''
    for ch in sig_text:
        if ch in '([{': depth += 1
        if ch in ')]}': depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    parts.append(cur)
    for part in parts:
        part = part.strip()
        if not part: continue
        pm = re.match(r'([A-Za-z_][A-Za-z0-9_]*)', part)
        if not pm: continue
        p = pm.group(1)
        if p in TYPE_WORDS: continue
        used = len(re.findall(r'\b'+re.escape(p)+r'\b', body_text)) > 1
        if p.startswith('_') and p != '_' and used:
            report.append((base, ln, 'param_used_with_underscore', p))
        if not p.startswith('_') and not used:
            report.append((base, ln, 'param_unused_no_underscore', p))
        if not p.startswith('_') and snake(p):
            report.append((base, ln, 'param_snake', p))

report = []
for f in files:
    base = f.split('/')[-1]
    raw = io.open(f, encoding='utf-8').read().split('\n')
    code = strip_code(raw)
    funcs = []
    for idx, (ln, c) in enumerate(code):
        m = re.match(r'^([ \t]*)(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', c)
        if m:
            funcs.append((idx, ln, len(m.group(1).expandtabs(4)), m.group(2)))
    for k, (idx, ln, ind, name) in enumerate(funcs):
        end = len(code)
        for j in range(idx+1, len(code)):
            c2 = code[j][1]
            if not c2.strip(): continue
            if len(c2) - len(c2.lstrip()) <= ind:
                st = c2.strip()
                if st.startswith(('func ','var ','const ','signal ','enum ','@','class ','static ')) or \
                   re.match(r'^[A-Za-z_][A-Za-z0-9_]*\s*\(', st) and not st.startswith(('if ','for ','while ','return ')):
                    end = j; break
        if name not in ENGINE_CB and not re.match(r'^[A-Z][A-Za-z0-9]*$', name):
            report.append((base, ln, 'func', name))
        # signature may span lines; collect until balanced parens
        sig = ''
        depth = 0
        started = False
        for j in range(idx, min(idx+12, len(code))):
            c2 = code[j][1]
            for ch in c2:
                if ch == '(': depth += 1; started = True
                elif ch == ')': depth -= 1
                if started and depth == 0: break
            sig += c2 + '\n'
            if started and depth == 0: break
        mm = re.search(r'\(([^)]*)\)', sig, re.S)
        if mm:
            body = '\n'.join(code[t][1] for t in range(idx, end))
            parse_params(mm.group(1), body, base, ln, report)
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
