# -*- coding: utf-8 -*-
# 18A 命名重置：tests/sim 七个 netE 探针
import io, re, os, sys, time, json

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
DIR = ROOT + 'tests/sim/'
FILES = ['_netE_walk_determinism_probe.gd','_netE_world_ai_probe.gd','_netE_world_codec_probe.gd',
         '_netE_world_fogclock_probe.gd','_netE_world_hero_probe.gd','_netE_world_ownership_probe.gd',
         '_netE_world_sim_probe.gd']

MAPS = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = MAPS['live']                 # snake -> live name
ENGINE_DOT = set(MAPS['engineDot'])
ENGINE_NAMES = set(x.strip() for x in io.open(ROOT+'Temp/EngineNames.txt',encoding='utf-8') if x.strip())

ENGINE_CB = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_shortcut_input','_unhandled_key_input','_input_event','_notification','_init','_static_init',
    '_enter_tree','_exit_tree','_draw','_to_string','_get','_set','_get_property_list',
    '_validate_property','_get_configuration_warnings'}

def camel(n):
    p=[s for s in n.split('_') if s]
    if not p: return n
    out=p[0]
    for s in p[1:]:
        out += (s[:1].upper()+s[1:]) if s[:1].isalpha() else s
    return out

def pascal(n):
    return ''.join(s[:1].upper()+s[1:] for s in n.split('_') if s)

def upper(n):
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).upper()

def local_name(n):
    c = camel(n)
    return c if c.startswith('_') else '_'+c

def pascal_name(n):
    return pascal(n) if not re.fullmatch(r'[A-Z][A-Za-z0-9]*', n) else n

def camel_name(n):
    return camel(n) if not re.fullmatch(r'[a-z][A-Za-z0-9]*', n) else n

def split_line(line):
    segs=[]; i=0; n=len(line); cur=''
    while i < n:
        c = line[i]
        if c == '#':
            if cur: segs.append(('code', cur)); cur=''
            segs.append(('comment', line[i:])); return segs
        if c == '"' or c == "'":
            if cur: segs.append(('code', cur)); cur=''
            j = i+1; s = c
            while j < n:
                if line[j] == '\\' and j+1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == c:
                    j += 1; break
                j += 1
            segs.append(('string', s)); i = j; continue
        cur += c; i += 1
    if cur: segs.append(('code', cur))
    return segs

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)')
VAR_RE  = re.compile(r'^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)')
CONST_RE= re.compile(r'^(\s*)const\s+([A-Za-z_]\w*)')
SIG_RE  = re.compile(r'^(\s*)signal\s+([A-Za-z_]\w*)')
ENUM_RE = re.compile(r'^(\s*)enum\s+([A-Za-z_]\w*)')

def indent_len(s): return len(s)-len(s.lstrip(' \t'))

def build_maps(text):
    funcs={}; members={}; consts={}; signals={}; enums={}
    for line in text.split('\n'):
        m = FUNC_RE.match(line)
        if m:
            n = m.group(2)
            if n in ENGINE_CB:
                continue
            if '_' in n or not re.fullmatch(r'[A-Z][A-Za-z0-9]*', n):
                funcs[n] = pascal_name(n)
            continue
        m = CONST_RE.match(line)
        if m and indent_len(line)==0:
            n = m.group(2)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*$', n):
                consts[n] = upper(n)
            continue
        m = VAR_RE.match(line)
        if m and indent_len(line)==0:
            n = m.group(2)
            if n == '_pass': members[n]='passCount'
            elif n == '_fail': members[n]='fail'
            elif '_' in n or not re.fullmatch(r'[a-z][A-Za-z0-9]*', n):
                members[n] = camel_name(n)
            continue
        m = SIG_RE.match(line)
        if m:
            n = m.group(2)
            if not re.fullmatch(r'[a-z][A-Za-z0-9]*', n):
                signals[n] = camel_name(n)
            continue
        m = ENUM_RE.match(line)
        if m:
            n = m.group(2)
            if not re.fullmatch(r'[a-z][A-Za-z0-9]*', n):
                enums[n] = camel_name(n)
    return funcs, members, consts, signals, enums

def dot_map(name, next_char):
    if name in ENGINE_DOT or name in ENGINE_NAMES:
        return name
    if name in LIVE:
        return LIVE[name]
    return pascal_name(name) if next_char == '(' else camel_name(name)

def transform_string(content, funcs, members, consts):
    if not re.fullmatch(r'_?[a-z][a-z0-9]*(?:_[a-z0-9]+)+', content):
        return content
    if content in ENGINE_NAMES or content in ENGINE_DOT:
        return content
    if content in funcs: return funcs[content]
    if content in members: return members[content]
    if content in consts: return consts[content]
    if content in LIVE: return LIVE[content]
    return camel(content)

def process(fname, text):
    funcs, members, consts, signals, enums = build_maps(text)
    global_map = {}
    global_map.update(funcs); global_map.update(members); global_map.update(consts)
    global_map.update(signals); global_map.update(enums)
    lines = text.split('\n')
    n = len(lines)
    out = []
    i = 0
    while i < n:
        m = FUNC_RE.match(lines[i])
        if not m:
            out.append(render(lines[i], lambda x: global_map.get(x, x), funcs, members, consts))
            i += 1
            continue
        f_indent = indent_len(lines[i])
        sig = lines[i]; k = i
        while sig.count('(') - sig.count(')') > 0 and k+1 < n:
            k += 1; sig += lines[k]
        ps, pe = sig.find('('), sig.rfind(')')
        params = []
        if ps >= 0 and pe > ps:
            for p in sig[ps+1:pe].split(','):
                pm = re.match(r'\s*([A-Za-z_]\w*)', p)
                if pm: params.append(pm.group(1))
        j = k+1
        while j < n:
            if lines[j].strip() == '': j += 1; continue
            if indent_len(lines[j]) <= f_indent: break
            j += 1
        body = '\n'.join(lines[k+1:j])
        local_map = {}
        for p in params:
            used = re.search(r'\b'+re.escape(p)+r'\b', body) is not None
            if p in ENGINE_CB: continue
            if '_' in p:
                local_map[p] = camel(p) if used else ('_'+camel(p.lstrip('_')) if not camel(p).startswith('_') else camel(p))
        for off in range(k-i+1, j-i):
            mm = re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', lines[i+off])
            if mm:
                nm = mm.group(1)
                if nm not in local_map:
                    local_map[nm] = local_name(nm)
        def lookup(x, lm=local_map):
            if x in lm: return lm[x]
            return global_map.get(x, x)
        for off in range(j-i):
            out.append(render(lines[i+off], lookup, funcs, members, consts))
        i = j
    return '\n'.join(out)

def render(line, lookup, funcs, members, consts):
    res = []
    for kind, seg in split_line(line):
        if kind == 'code':
            def _dot_repl(m, _seg=seg):
                nxt = _seg[m.end():m.end()+1]
                return dot_map(m.group(1), nxt)
            seg = re.sub(r'(?<=\.)([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\b', _dot_repl, seg)
            res.append(re.sub(r'[A-Za-z_]\w*', lambda m: lookup(m.group(0)), seg))
        elif kind == 'string':
            q = seg[0]
            inner = seg[1:-1] if len(seg) >= 2 and seg[-1] == q else seg[1:]
            res.append(q + transform_string(inner, funcs, members, consts) + (q if len(seg) >= 2 and seg[-1] == q else ''))
        else:
            res.append(seg)
    return ''.join(res)

def new_name(f):
    stem = f[:-3]
    parts = [p for p in stem.split('_') if p]
    return ''.join(p[:1].upper()+p[1:] for p in parts) + '.gd'

apply = '--apply' in sys.argv
for fname in FILES:
    p = DIR + fname
    t = io.open(p, encoding='utf-8').read()
    t2 = process(fname, t)
    t2 = t2.replace('tests/sim/'+fname[:-3]+'.tscn', 'tests/sim/'+new_name(fname)[:-3]+'.tscn')
    print(fname, '->', new_name(fname), '| changed' if t2 != t else '| UNCHANGED')
    if apply:
        nm = new_name(fname)
        # 先写新内容再改名
        for _ in range(6):
            try:
                io.open(DIR+fname,'w',encoding='utf-8',newline='').write(t2); break
            except OSError: time.sleep(0.4)
        os.replace(DIR+fname, DIR+nm)
        if os.path.exists(DIR+fname+'.uid'):
            os.replace(DIR+fname+'.uid', DIR+nm+'.uid')
        scen = fname[:-3]+'.tscn'
        if os.path.exists(DIR+scen):
            io.open(DIR+scen,'w',encoding='utf-8',newline='').write(
                io.open(DIR+scen,encoding='utf-8').read().replace(
                    'res://tests/sim/'+fname, 'res://tests/sim/'+nm))
            os.replace(DIR+scen, DIR+nm[:-3]+'.tscn')
print('applied' if apply else 'dry-run')
