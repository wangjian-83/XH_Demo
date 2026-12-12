import re, io
from collections import defaultdict

files = [
 "Assets/Scripts/Locomotion/ClickControl.gd",
 "Assets/Scripts/Locomotion/HeroController.gd",
 "Assets/Scripts/Locomotion/JoystickControl.gd",
 "Assets/Scripts/Locomotion/LocomotionMedium.gd",
 "Assets/Scripts/Locomotion/LocomotionModel.gd",
 "Assets/Scripts/Locomotion/LocomotionModelDefine.gd",
 "Assets/Scripts/Locomotion/LocomotionMover.gd",
 "Assets/Scripts/Locomotion/MediumAir.gd",
 "Assets/Scripts/Locomotion/MediumGround.gd",
 "Assets/Scripts/Locomotion/MediumUnderground.gd",
 "Assets/Scripts/Locomotion/MediumWater.gd",
 "Assets/Scripts/Locomotion/RoleControlBase.gd",
]
ENGINE_CB = {"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
 "_get","_set","_get_property_list","_validate_property","_get_configuration_warnings",
 "_shortcut_input","_unhandled_key_input","_input_event","_property_get_revert","_property_can_revert"}

def strip_line(line, state):
    buf = []
    i, n = 0, len(line)
    while i < n:
        if state['triple']:
            if line.startswith(state['triple'], i):
                state['triple'] = None; i += 3
            else:
                i += 1
            continue
        if line.startswith('"""', i):
            state['triple'] = '"""'; i += 3; continue
        c = line[i]
        if c == '#':
            break
        if c == '"' or c == "'":
            q = c; j = i + 1
            while j < n:
                if line[j] == chr(92) and j + 1 < n: j += 2; continue
                if line[j] == q: break
                j += 1
            buf.append(' ')
            i = j + 1
            continue
        buf.append(c); i += 1
    return ''.join(buf)

# 1) token 级：遮蔽字符串/注释后所有含下划线的标识符
tokens = defaultdict(list)
for f in files:
    raw = io.open(f, encoding="utf-8").read().split("\n")
    state = {'triple': None}
    for ln, line in enumerate(raw, 1):
        code = strip_line(line, state)
        for m in re.finditer(r'\b[A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+\b', code):
            name = m.group()
            if name in ENGINE_CB: continue
            tokens[name].append((f.split('/')[-1], ln, line.strip()[:110]))

print("=== TOKEN SNAKE (non-uppercase; engine API listed for eyeball) ===")
lower_tokens = {n: o for n, o in tokens.items() if not re.fullmatch(r'[A-Z][A-Z0-9_]*', n)}
print("count:", len(lower_tokens))
for name, occ in sorted(lower_tokens.items()):
    print(f"### {name} ({len(occ)})")
    for b, l, s in occ[:2]:
        print(f"    {b}:{l} {s}")

upper = [n for n in tokens if re.fullmatch(r'[A-Z][A-Z0-9_]*', n)]
print("\n=== UPPER CONSTS:", len(upper), "===")
print(" ".join(sorted(upper)))

# 2) 函数签名参数（含多行）+ 方法名
TYPE_WORDS = {"Vector2","Vector2i","Vector3","Dictionary","Array","String","int","float","bool",
 "Callable","Variant","Node","Node2D","Control","ColorRect","Rect2","Rect2i","PackedByteArray",
 "PackedInt32Array","PackedVector2Array","AStarGrid2D","RandomNumberGenerator","Object","Texture2D",
 "Image","ImageTexture","StringName","SceneTree","Resource","RefCounted","TextureRect","Label","Button"}
issues = []
for f in files:
    lines = io.open(f, encoding="utf-8").read().split("\n")
    state = {'triple': None}
    code_lines = [strip_line(l, state) for l in lines]
    starts = []
    for i, c in enumerate(code_lines):
        m = re.match(r'^([ \t]*)(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', c)
        if m:
            starts.append((i, len(m.group(1).expandtabs(4)), m.group(2)))
    for idx, ind, name in starts:
        if name not in ENGINE_CB and not re.fullmatch(r'[A-Z][A-Za-z0-9]*', name):
            issues.append((f.split('/')[-1], idx+1, 'func_name_snake', name))
        sig = ''
        depth = 0; started = False; end_idx = idx
        for j in range(idx, min(idx + 12, len(code_lines))):
            c = code_lines[j]
            pos = c.find('(') if j == idx else 0
            if j == idx and pos < 0: break
            for ch in c[pos:]:
                if ch == '(': depth += 1; started = True
                elif ch == ')': depth -= 1
                sig += ch
                if started and depth == 0: break
            if started and depth == 0:
                end_idx = j; break
            sig += '\n'
        mm = re.search(r'\(([^)]*)\)', sig, re.S)
        if not mm: continue
        body_end = len(code_lines)
        for j in range(idx + 1, len(code_lines)):
            c2 = code_lines[j]
            if not c2.strip(): continue
            ind2 = len(c2) - len(c2.lstrip())
            if ind2 <= ind and re.match(r'^(static\s+)?func\s|^(static\s+)?var\s|^const\s|^signal\s|^enum\s|^class\s|^@', c2.strip()):
                body_end = j; break
        body = '\n'.join(code_lines[end_idx:body_end])
        for part in mm.group(1).split(','):
            part = part.strip()
            if not part: continue
            pm = re.match(r'([A-Za-z_][A-Za-z0-9_]*)', part)
            if not pm: continue
            p = pm.group(1)
            if p in TYPE_WORDS: continue
            used = len(re.findall(r'\b' + re.escape(p) + r'\b', body)) > 0
            if p.startswith('_') and p != '_' and used:
                issues.append((f.split('/')[-1], idx+1, 'param_used_with__', p))
            if not p.startswith('_') and not used:
                issues.append((f.split('/')[-1], idx+1, 'param_unused_no__', p))
            if not p.startswith('_') and '_' in p.strip('_'):
                issues.append((f.split('/')[-1], idx+1, 'param_snake', p))
            if p.startswith('_') and '_' in p.strip('_'):
                issues.append((f.split('/')[-1], idx+1, 'unused_param_inner_snake', p))
        # lambda 参数
        for lm in re.finditer(r'\bfunc\s*\(([^)]*)\)', sig):
            for part in lm.group(1).split(','):
                p = part.strip().split(':')[0].strip()
                if re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', p) and '_' in p.strip('_'):
                    issues.append((f.split('/')[-1], idx+1, 'lambda_param_snake', p))

print("\n=== FUNC/PARAM ISSUES:", len(issues), "===")
for x in issues: print("   ", x)

# 3) 声明级：var / for / const / signal / enum / match 绑定 / 真·单行多变量
decl = []
for f in files:
    lines = io.open(f, encoding="utf-8").read().split("\n")
    state = {'triple': None}
    code_lines = [strip_line(l, state) for l in lines]
    for ln, c in enumerate(code_lines, 1):
        ind = len(c) - len(c.lstrip())
        s = c.strip()
        m = re.match(r'(?:@[A-Za-z_]+(?:\([^)]*\))?\s*)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)(.*)', s)
        if m:
            nm = m.group(1); rest = m.group(2)
            if ind == 0:
                if nm.startswith('_'): decl.append((f.split('/')[-1], ln, 'member_underscore', nm))
                elif '_' in nm.strip('_'): decl.append((f.split('/')[-1], ln, 'member_snake', nm))
            else:
                if not nm.startswith('_'): decl.append((f.split('/')[-1], ln, 'local_noprefix', nm))
                elif '_' in nm.strip('_'): decl.append((f.split('/')[-1], ln, 'local_snake', nm))
            # 真·单行多变量：逗号后紧跟裸标识符 + = 或 :=（排除函数调用参数/字典/数组）
            if re.search(r',\s*[A-Za-z_][A-Za-z0-9_]*\s*(:=|=)', rest):
                decl.append((f.split('/')[-1], ln, 'multi_var_real', s[:110]))
        fm = re.search(r'\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\b', c)
        if fm:
            nm = fm.group(1)
            if not nm.startswith('_'): decl.append((f.split('/')[-1], ln, 'for_noprefix', nm))
            elif '_' in nm.strip('_'): decl.append((f.split('/')[-1], ln, 'for_snake', nm))
        cm = re.match(r'const\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if cm and not re.fullmatch(r'[A-Z][A-Z0-9_]*', cm.group(1)):
            decl.append((f.split('/')[-1], ln, 'const_bad', cm.group(1)))
        sm = re.match(r'signal\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)', s)
        if sm:
            if '_' in sm.group(1).strip('_'): decl.append((f.split('/')[-1], ln, 'signal_name_snake', sm.group(1)))
            for p in sm.group(2).split(','):
                p = p.strip().split(':')[0].strip()
                if re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', p) and '_' in p.strip('_'):
                    decl.append((f.split('/')[-1], ln, 'signal_param_snake', p))
        em = re.match(r'enum\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if em and '_' in em.group(1).strip('_'):
            decl.append((f.split('/')[-1], ln, 'enum_snake', em.group(1)))
        if not re.match(r'(static\s+)?var\s', s):
            for bm in re.finditer(r'\bvar\s+([A-Za-z_][A-Za-z0-9_]*)', c):
                nm = bm.group(1)
                if '_' in nm.strip('_'):
                    decl.append((f.split('/')[-1], ln, 'match_bind_snake', nm))

print("\n=== DECL ISSUES:", len(decl), "===")
for x in decl: print("   ", x)
