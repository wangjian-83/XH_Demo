import re, os, sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _scan_full import strip_strings

ENGINE = {
    '_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
    '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree', '_draw',
    '_to_string', '_get', '_set', '_get_property_list', '_shortcut_input', '_unhandled_key_input',
}

files = [os.path.join(dp, f) for dp, _, fs in os.walk('Assets/Scripts') for f in fs if f.endswith('.gd')]
texts = {p: open(p, encoding='utf-8', errors='replace').read() for p in files}

cnt = Counter()
ext_fields = []
for p, t in texts.items():
    for i, line in enumerate(t.split('\n'), 1):
        s = strip_strings(line).strip()
        if not s or s.startswith('#'):
            continue
        ind = len(line) - len(line.lstrip(' \t'))
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\(', s)
        if m:
            fn = m.group(2)
            if fn not in ENGINE and (fn.startswith('_') or '_' in fn.strip('_') or fn[0].islower()):
                cnt['方法名'] += 1
            continue
        mv = re.match(r'^(@export[^\s]*\s+)?(@onready\s+)?(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if mv:
            v = mv.group(4)
            if ind == 0:
                if v.startswith('_'):
                    cnt['成员_下划线'] += 1
                elif '_' in v:
                    cnt['成员_蛇形'] += 1
                elif v[0].islower():
                    pat = re.compile(r'\.' + re.escape(v) + r'\b')
                    hit = any(pat.search(x) for q, x in texts.items() if q != p)
                    cnt['成员_小写被外部访问'] += 1 if hit else 0
                    cnt['成员_小写私有(合规)'] += 0 if hit else 1
                    if hit:
                        ext_fields.append((p, i, v))
            else:
                if v.startswith('_') and '_' in v[1:]:
                    cnt['局部_下划线蛇形'] += 1
                elif '_' in v:
                    cnt['局部_蛇形无前缀'] += 1
            continue
        mf = re.match(r'^for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\s', s)
        if mf:
            v = mf.group(1)
            if v.startswith('_') and '_' in v[1:]:
                cnt['循环_下划线蛇形'] += 1
            elif '_' in v:
                cnt['循环_蛇形无前缀'] += 1
            continue
        mc = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', s)
        if mc and not re.match(r'^[A-Z][A-Z0-9_]*$', mc.group(1)):
            cnt['常量'] += 1

bad = sum(v for k, v in cnt.items() if '合规' not in k)
for k, v in cnt.most_common():
    print(f"{k:22s} {v:6d}")
print(f"{'合计违规':22s} {bad:6d}   (文件 {len(files)})")
print('外部访问的小写成员:', ext_fields[:8])
