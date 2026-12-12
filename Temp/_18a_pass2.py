# -*- coding: utf-8 -*-
# 18A 第二遍：修正点号映射优先级（ENGINE_DOT > LIVE > ENGINE > fallback）与字符串键 camel/has_signal/has_method 上下文
import io, re, json

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
DIR = ROOT + 'tests/sim/'
FILES = ['NetEWalkDeterminismProbe.gd','NetEWorldAiProbe.gd','NetEWorldCodecProbe.gd',
         'NetEWorldFogclockProbe.gd','NetEWorldHeroProbe.gd','NetEWorldOwnershipProbe.gd',
         'NetEWorldSimProbe.gd']

MAPS = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = MAPS['live']
ENGINE_DOT = set(MAPS['engineDot'])
ENGINE_NAMES = set(x.strip() for x in io.open(ROOT+'Temp/EngineNames.txt',encoding='utf-8') if x.strip())

# 现声明表按种类重建
import glob
def snake_of(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).lower()
live_func=set(); live_sig=set(); live_var=set()
for root in ('Assets','Addons'):
    for p in glob.glob(ROOT+root+'/**/*.gd', recursive=True):
        if '.bak' in p: continue
        try: t=io.open(p,encoding='utf-8',errors='ignore').read()
        except OSError: continue
        for m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)',t,re.M): live_func.add(m.group(1))
        for m in re.finditer(r'\bsignal\s+([A-Za-z_]\w*)',t,re.M): live_sig.add(m.group(1))
        for m in re.finditer(r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)',t,re.M): live_var.add(m.group(1))
func_by_snake={snake_of(n):n for n in live_func}
sig_by_snake={snake_of(n):n for n in live_sig}

def camel(n):
    p=[s for s in n.split('_') if s]
    if not p: return n
    out=p[0]
    for s in p[1:]:
        out += (s[:1].upper()+s[1:]) if s[:1].isalpha() else s
    return out

def dot_map(name, nxt):
    if name in ENGINE_DOT:
        return name
    if name in LIVE:
        return LIVE[name]
    if name in ENGINE_NAMES:
        return name
    return ('%s%s' % (name[:1].upper(), name[1:])) if nxt == '(' else camel(name)

def split_line(line):
    segs=[]; i=0; n=len(line); cur=''
    while i < n:
        c=line[i]
        if c=='#':
            if cur: segs.append(('code',cur)); cur=''
            segs.append(('comment', line[i:])); return segs
        if c=='"' or c=="'":
            if cur: segs.append(('code',cur)); cur=''
            j=i+1; s=c
            while j < n:
                if line[j]=='\\' and j+1<n:
                    s+=line[j:j+2]; j+=2; continue
                s+=line[j]
                if line[j]==c:
                    j+=1; break
                j+=1
            segs.append(('string', s)); i=j; continue
        cur+=c; i+=1
    if cur: segs.append(('code',cur))
    return segs

def render(line):
    res=[]
    for kind, seg in split_line(line):
        if kind=='code':
            def _dot(m, _s=seg):
                return dot_map(m.group(1), _s[m.end():m.end()+1])
            res.append(re.sub(r'(?<=\.)([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\b', _dot, seg))
        else:
            res.append(seg)
    out=''.join(res)
    # 字符串上下文：has_signal/has_method 走现声明表
    out = re.sub(r'has_signal\("([^"]*)"\)',
        lambda m: 'has_signal("%s")' % sig_by_snake.get(snake_of(m.group(1)), m.group(1)), out)
    out = re.sub(r'has_method\("([^"]*)"\)',
        lambda m: 'has_method("%s")' % func_by_snake.get(snake_of(m.group(1)), m.group(1)), out)
    return out

for fname in FILES:
    p = DIR+fname
    t = io.open(p, encoding='utf-8').read()
    t2 = '\n'.join(render(l) for l in t.split('\n'))
    print(fname, 'changed' if t2!=t else 'unchanged')
    if t2 != t:
        io.open(p,'w',encoding='utf-8',newline='').write(t2)
