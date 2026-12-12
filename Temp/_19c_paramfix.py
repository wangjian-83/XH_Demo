# -*- coding: utf-8 -*-
# 已用参数 _X → X（含签名与函数体内的使用）
import io, os, re
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
os.chdir(ROOT)
files = [l.strip() for l in io.open('Temp/_19c_filelist.txt', encoding='utf-8') if l.strip()]

def indent(s):
    return len(s) - len(s.lstrip(' \t'))

changed = 0
for f in files:
    raw = io.open(f, encoding='utf-8').read()
    lines = raw.split('\n')
    out = list(lines)
    n = len(lines)
    i = 0
    dirty = False
    while i < n:
        m = re.match(r'^([ \t]*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(', out[i])
        if not m:
            i += 1
            continue
        d = len(m.group(1))
        sig = out[i]; k = i
        while sig.count('(') - sig.count(')') > 0 and k + 1 < n:
            k += 1; sig += out[k]
        ps, pe = sig.find('('), sig.rfind(')')
        if ps < 0 or pe < 0:
            i = k + 1; continue
        params = []
        for pp in sig[ps+1:pe].split(','):
            pm = re.match(r'\s*([A-Za-z_]\w*)', pp)
            if pm:
                params.append(pm.group(1))
        j = k + 1
        while j < n:
            if out[j].strip() == '' or indent(out[j]) > d:
                j += 1
            else:
                break
        body = '\n'.join(out[k+1:j])
        for pn in params:
            if pn.startswith('_') and re.search(r'(?<![\w.])' + re.escape(pn) + r'\b', body):
                nn = pn
                while nn.startswith('_'):
                    nn = nn[1:]
                # 签名与函数体内一起替换（字符串/注释不动：粗判跳过引号行段）
                def rep_line(line):
                    res = []
                    pos = 0
                    # 简易：只对 # 前的部分做词替换，引号内不处理
                    inq = None; segs = []
                    buf = ''
                    k2 = 0
                    L = len(line)
                    while k2 < L:
                        ch = line[k2]
                        if inq:
                            buf += ch
                            if ch == '\\' and k2 + 1 < L:
                                buf += line[k2+1]; k2 += 2; continue
                            if ch == inq:
                                buf += ''
                                inq = None
                            k2 += 1
                            continue
                        if ch == '#' or ch == '"' or ch == "'":
                            segs.append(('code', buf)); buf = ''
                            if ch == '#':
                                segs.append(('comment', line[k2:])); k2 = L; break
                            inq = ch; buf = ch; k2 += 1; continue
                        buf += ch; k2 += 1
                    if buf:
                        segs.append(('code' if inq is None else 'str', buf))
                    res = []
                    for kind, s2 in segs:
                        if kind == 'code':
                            res.append(re.sub(r'(?<![\w.])' + re.escape(pn) + r'\b', nn, s2))
                        else:
                            res.append(s2)
                    return ''.join(res)
                for off in range(i, j):
                    out[off] = rep_line(out[off])
                dirty = True
        i = j
    if dirty:
        io.open(f, 'w', encoding='utf-8', newline='').write('\n'.join(out))
        changed += 1
print('param-fixed files:', changed)
