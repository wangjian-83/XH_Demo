# data_editor 改名后，tests 被迫同步：dotted 方法/成员、字符串 call/set/get。
import re, glob, sys, subprocess

APPLY = '--apply' in sys.argv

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

methods = {}
members = {}
for p in glob.glob('Temp/_de_orig/*.gd'):
    for line in open(p, encoding='utf-8').read().split('\n'):
        if not line:
            continue
        if line[0] in ' \t':
            continue
        code = line.split('#', 1)[0].strip()
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', code)
        if m:
            n = m.group(2)
            if '_' in n or n[0].islower():
                methods[n] = pascal(n)
            continue
        m = re.match(r'^(static\s+)?var\s+([A-Za-z0-9_]+)\b', code)
        if m:
            n = m.group(2)
            if n.startswith('_') or '_' in n:
                members[n] = camel(n)

files = subprocess.run(['grep', '-rl', 'Addons/data_editor', 'tests/'],
                       capture_output=True, text=True).stdout.split()
files = [f for f in files if f.endswith('.gd')]

total = 0
for f in files:
    text = open(f, encoding='utf-8').read()
    orig = text
    for old, new in methods.items():
        pat = re.compile(r'\.%s\b' % re.escape(old))
        text, c1 = pat.subn('.' + new, text)
        text, c2 = re.subn(r'call\("%s"\)' % re.escape(old), 'call("%s")' % new, text)
        text, c3 = re.subn(r'call\("%s",' % re.escape(old), 'call("%s",' % new, text)
        n = c1 + c2 + c3
        if n:
            total += n
            print(f'{f}: .{old} -> .{new} x{n}')
    for old, new in members.items():
        pat = re.compile(r'\.%s\b' % re.escape(old))
        text, c1 = pat.subn('.' + new, text)
        text, c2 = re.subn(r'set\("%s"' % re.escape(old), 'set("%s"' % new, text)
        text, c3 = re.subn(r'get\("%s"' % re.escape(old), 'get("%s"' % new, text)
        n = c1 + c2 + c3
        if n:
            total += n
            print(f'{f}: .{old} -> .{new} x{n}')
    if APPLY and text != orig:
        open(f, 'w', encoding='utf-8', newline='').write(text)
print('TOTAL', total, 'APPLY' if APPLY else 'DRY', 'files', len(files))
