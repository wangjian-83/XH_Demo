# data_editor 命名重置引擎 v2：类级 + 函数级全覆盖。
import re, glob, sys, collections

APPLY = '--apply' in sys.argv
FILES = sorted(glob.glob('Addons/data_editor/*.gd'))
ENGINE = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
          '_notification','_init','_enter_tree','_exit_tree','_draw','_to_string','_get','_set',
          '_get_property_list','_validate_property','_can_drop_data','_drop_data','_get_drag_data',
          '_make_custom_tooltip','_has_point','_get_configuration_warnings'}

def is_snake(n):
    return '_' in n.strip('_')

def camel(n):
    ps = [p for p in n.strip('_').split('_') if p]
    if not ps:
        return n
    out = ps[0][0].lower() + ps[0][1:]
    for p in ps[1:]:
        out += p[0].upper() + p[1:]
    return out

def pascal(n):
    c = camel(n)
    return c[0].upper() + c[1:]

def strip_strings_keep_len(line):
    out = list(line)
    i, n, q = 0, len(line), None
    while i < n:
        ch = line[i]
        if q:
            if ch == chr(92) and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '; i += 2; continue
            if ch == q:
                q = None
            else:
                out[i] = ' '
            i += 1
            continue
        if ch in '"\'':
            q = ch
            i += 1
            continue
        if ch == '#':
            for k in range(i, n):
                out[k] = ' '
            break
        i += 1
    return ''.join(out)

TOKEN = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')

method_map, const_map, signal_map = {}, {}, {}
member_maps = {}
GLOBAL_MEMBERS = {}

for p in FILES:
    for line in open(p, encoding='utf-8').read().split('\n'):
        if not line or line[0] in ' \t':
            continue
        c = strip_strings_keep_len(line).strip()
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', c)
        if m:
            n = m.group(2)
            if n not in ENGINE and ('_' in n or n[0].islower()):
                method_map[n] = pascal(n)
            continue
        m = re.match(r'^const\s+([A-Za-z0-9_]+)\b', c)
        if m:
            n = m.group(1)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
                const_map[n] = n.upper()
            continue
        m = re.match(r'^signal\s+([A-Za-z0-9_]+)', c)
        if m:
            n = m.group(1)
            if '_' in n or n[0].islower():
                signal_map[n] = pascal(n)
            continue
        m = re.match(r'^(static\s+)?var\s+([A-Za-z0-9_]+)\b', c)
        if m:
            n = m.group(2)
            if n.startswith('_') or '_' in n:
                newn = camel(n)
                if p.endswith('interact_shape_canvas.gd') and n == '_scale':
                    newn = 'canvasScale'
                member_maps.setdefault(p, {})[n] = newn
                GLOBAL_MEMBERS[n] = newn

def find_functions(lines):
    funcs = []
    i, n = 0, len(lines)
    while i < n:
        if lines[i][:1] in (' ', '\t'):
            i += 1
            continue
        code = strip_strings_keep_len(lines[i]).strip()
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', code)
        if not m:
            i += 1
            continue
        j = i
        depth = 0
        started = False
        while j < n:
            cc = strip_strings_keep_len(lines[j])
            for ch in cc:
                if ch == '(':
                    depth += 1; started = True
                elif ch == ')':
                    depth -= 1
            if started and depth == 0 and ':' in cc:
                break
            j += 1
        sig = ''
        for k in range(i, j + 1):
            sig += strip_strings_keep_len(lines[k]) + ' '
        open_i = sig.find('(')
        d, params = 0, ''
        for idx, ch in enumerate(sig[open_i+1:]):
            if ch == '(': d += 1
            elif ch == ')':
                if d == 0:
                    params = sig[open_i+1:open_i+1+idx]; break
                d -= 1
        end = max(j + 1, i + 1)
        while end < n:
            ln = lines[end]
            if ln.strip() == '':
                end += 1
                continue
            if ln[:1] not in (' ', '\t') and re.match(
                    r'^(func|static\s+func|static\s+var|var|const|signal|enum|class|class_name|extends|@)', ln.strip()):
                break
            end += 1
        funcs.append((i, end, params, j))
        i = end
    return funcs

def split_params(params):
    parts, depth, cur = [], 0, ''
    for ch in params:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return parts

def build_scope(lines, start, end, sig_end, params):
    body_code = '\n'.join(strip_strings_keep_len(x) for x in lines[sig_end+1:end])
    pmap, lmap = {}, {}
    raw_names = set()
    for part in split_params(params):
        part = part.strip()
        if not part or part.startswith('...'):
            continue
        pname = part.split(':')[0].split('=')[0].strip()
        if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', pname):
            continue
        raw_names.add(pname)
        used = len(re.findall(r'\b%s\b' % re.escape(pname), body_code)) > 0
        if pname.startswith('_'):
            base = pname[1:]
            if not used:
                pmap[pname] = '_' + camel(base)
            else:
                pmap[pname] = camel(base)
            continue
        if '_' in pname:
            pmap[pname] = camel(pname)
    for ln in lines[sig_end+1:end]:
        code = strip_strings_keep_len(ln)
        m = re.match(r'^\s*var\s+([A-Za-z_][A-Za-z0-9_]*)', code)
        if not m:
            m = re.match(r'^\s*for\s+([A-Za-z_][A-Za-z0-9_]*)', code)
        if m:
            vn = m.group(1)
            raw_names.add(vn)
            if vn.startswith('_'):
                if is_snake(vn):
                    lmap[vn] = '_' + camel(vn)
            elif '_' in vn:
                lmap[vn] = '_' + camel(vn)
            else:
                lmap[vn] = '_' + vn
    for ln in lines[sig_end+1:end]:
        code = strip_strings_keep_len(ln)
        for lm in re.finditer(r'func\s*\(([^)]*)\)', code):
            for part in split_params(lm.group(1)):
                pn = part.strip().split(':')[0].split('=')[0].strip()
                if re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', pn) and '_' in pn:
                    pmap.setdefault(pn, camel(pn))
    return pmap, lmap, set(pmap.values()) | set(lmap.values()) | raw_names

def rewrite(text, pmap, lmap, shadow, members):
    masked = strip_strings_keep_len(text)
    out, last = [], 0
    for m in TOKEN.finditer(masked):
        tok = m.group(0)
        prev = m.start() - 1
        while prev >= 0 and masked[prev] in ' \t':
            prev -= 1
        dotted = prev >= 0 and masked[prev] == '.'
        newtok = None
        if not dotted and tok in lmap:
            newtok = lmap[tok]
        elif not dotted and tok in pmap:
            newtok = pmap[tok]
        elif dotted and tok in GLOBAL_MEMBERS:
            newtok = GLOBAL_MEMBERS[tok]
        elif tok in members:
            cand = members[tok]
            prefix = ''.join(out)
            if prefix.endswith('self.'):
                newtok = cand
            elif cand in shadow:
                newtok = 'self.' + cand
            else:
                newtok = cand
        elif tok in const_map:
            newtok = const_map[tok]
        elif tok in method_map:
            newtok = method_map[tok]
        if newtok is not None and newtok != tok:
            out.append(text[last:m.start()])
            out.append(newtok)
            last = m.end()
    out.append(text[last:])
    return ''.join(out)

warnings = []
written = 0
for p in FILES:
    lines = open(p, encoding='utf-8').read().split('\n')
    members = member_maps.get(p, {})
    funcs = find_functions(lines)
    scope_by_line = {}
    for (start, end, params, sig_end) in funcs:
        pmap, lmap, shadow = build_scope(lines, start, end, sig_end, params)
        news = collections.Counter(list(pmap.values()) + list(lmap.values()))
        for nn, cnt in news.items():
            if cnt > 1:
                warnings.append(f'{p}:{start+1} 作用域新名冲突 {nn}')
        for idx in range(start, end):
            scope_by_line[idx] = (pmap, lmap, shadow)
    for idx, line in enumerate(lines):
        pmap, lmap, shadow = scope_by_line.get(idx, ({}, {}, set()))
        lines[idx] = rewrite(line, pmap, lmap, shadow, members)
    for old, new in signal_map.items():
        pats = [
            (r'\.%s\b' % re.escape(old), '.%s' % new),
            (r'\b%s\.emit\b' % re.escape(old), '%s.emit' % new),
            (r'\b%s\.connect\b' % re.escape(old), '%s.connect' % new),
            (r'^(\s*)signal\s+%s\b' % re.escape(old), r'\1signal %s' % new),
        ]
        for ln, line in enumerate(lines):
            for pat, rep in pats:
                if re.search(pat, line):
                    line = re.sub(pat, rep, line)
            lines[ln] = line
    text = '\n'.join(lines)
    text = text.replace('"set_art_offset"', '"SetArtOffset"')
    text = text.replace('"auto_art_size"', '"AutoArtSize"')
    text = text.replace('"entry_count"', '"EntryCount"')
    text = text.replace('"has_unsaved_changes"', '"HasUnsavedChanges"')
    if APPLY:
        open(p, 'w', encoding='utf-8', newline='').write(text)
        written += 1

print('warnings:', warnings[:20], 'count=', len(warnings))
print('written', written if APPLY else 'DRY')
