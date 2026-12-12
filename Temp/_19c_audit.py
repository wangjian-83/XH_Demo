# -*- coding: utf-8 -*-
import io, re, json

BS = chr(92)
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
files = [l.strip() for l in io.open(ROOT + 'Temp/_19c_filelist.txt', encoding='utf-8') if l.strip()]
m = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = m['live']
ENG = set(x.strip() for x in io.open(ROOT + 'Temp/EngineNames.txt', encoding='utf-8') if x.strip())
edot_file = ROOT + 'Temp/_engine_dot_19.txt'
try:
    EDOT = set(x.strip() for x in io.open(edot_file, encoding='utf-8') if x.strip())
except OSError:
    EDOT = set(m['engineDot'])
builtin = set(m['engineDot']) | set('''is_instance_of is_instance_valid absf maxi mini clampi clampf roundi floori
ceili maxf minf signf lerpf strip_edges is_valid_int is_valid_float distance_to to_byte_array trim_prefix
trim_suffix get_basename sort_custom begins_with ends_with affine_inverse to_lower to_upper remove_at is_empty
is_equal_approx encode_s16 from_angle basis_xform get_connections set_anchors_and_offsets_preset'''.split())

def snake_inside(n):
    t = n.lstrip('_')
    return '_' in t

probs = []
for p in files:
    try:
        raw = io.open(ROOT + p, encoding='utf-8').read()
    except OSError:
        continue
    for ln, line in enumerate(raw.split('\n'), 1):
        code = line.split('#')[0]
        # 去掉字符串粗判
        code_ns = re.sub(r'"[^"]*"|\'[^\']*\'', '""', code)
        for mm in re.finditer(r'\.([A-Za-z_]\w*)', code_ns):
            tok = mm.group(1)
            if not snake_inside(tok) and not tok.startswith('_'):
                continue
            if tok in ENG or tok in EDOT or tok in builtin:
                continue
            probs.append((p, ln, 'dot', tok, line.strip()[:120]))
        for mm in re.finditer(r'\b([A-Za-z_]\w*)\b', code_ns):
            tok = mm.group(1)
            if not snake_inside(tok):
                continue
            if re.fullmatch(r'[A-Z][A-Z0-9_]*', tok):
                continue
            if tok in ENG or tok in builtin:
                continue
            probs.append((p, ln, 'token', tok, line.strip()[:120]))
        for sm in re.finditer(r'"([^"]*)"', line):
            v = sm.group(1)
            for tm in re.finditer(r'[A-Za-z0-9][A-Za-z0-9_]*(?:_[A-Za-z0-9]+)+', v):
                tok = tm.group(0)
                if tok in ENG or tok in builtin:
                    continue
                if v.startswith('res://') or v.startswith('user://'):
                    continue
                probs.append((p, ln, 'string', tok, v[:110]))

seen = set()
out = []
for x in probs:
    k = (x[0], x[1], x[2], x[3])
    if k in seen:
        continue
    seen.add(k)
    out.append(x)
print('leftovers:', len(out))
for x in out[:40]:
    print('%s:%d [%s] %s | %s' % x)
