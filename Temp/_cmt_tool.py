import glob
import os
import re

ALLOWED = set(' ,.!\"<>/;*()[]{}')

def check_comment(text):
    t = text.lstrip('#').strip().replace('--', '').replace('==', '')
    bad = []
    for ch in t:
        if ch.isspace():
            continue
        if ch.isalnum() or ch in ALLOWED:
            continue
        bad.append(ch)
    if bad:
        raise ValueError(f"disallowed punctuation {bad} in: {text!r}")

def expand_paths(paths):
    out = []
    for p in paths:
        if os.path.isdir(p):
            out.extend(sorted(glob.glob(os.path.join(p, '**', '*.gd'), recursive=True)))
        else:
            out.append(p)
    return out

def missing_decls(path):
    lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()
    res = []
    for i, l in enumerate(lines):
        if l.strip().startswith('#'):
            continue
        s = l.strip()
        if not re.match(r'^(?:(@\w+)\s+)?(static\s+)?(var|const|signal|func|for)\s+[A-Za-z_]\w*', s):
            continue
        j = i - 1
        while j >= 0 and lines[j].strip() == '':
            j -= 1
        if j >= 0 and lines[j].strip().startswith('#'):
            continue
        res.append((i + 1, s))
    return res

def long_runs(path, threshold=10):
    lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()
    res = []
    start = None
    for i, l in enumerate(lines):
        s = l.strip()
        if s.startswith('#') or s == '':
            if start is not None:
                if i - start >= threshold:
                    res.append((start + 1, i - start))
                start = None
        else:
            if start is None:
                start = i
    if start is not None and len(lines) - start >= threshold:
        res.append((start + 1, len(lines) - start))
    return res

def audit(paths, show_lines=False):
    total_miss = 0
    total_runs = 0
    for f in expand_paths(paths):
        miss = missing_decls(f)
        runs = long_runs(f)
        total_miss += len(miss)
        total_runs += len(runs)
        if miss or runs:
            print(f"=== {f} miss={len(miss)} runs>=10={runs}")
            if show_lines:
                for ln, s in miss:
                    print(f"  M{ln}: {s}")
    print(f"TOTAL miss={total_miss} runs>=10={total_runs}")
    return total_miss, total_runs

def apply(path, mapping):
    raw = open(path, 'rb').read()
    lines = raw.decode('utf-8').splitlines(keepends=True)
    for ln, comment in sorted(mapping.items(), key=lambda x: x[0], reverse=True):
        check_comment(comment)
        i = ln - 1
        if i < 0 or i >= len(lines):
            raise ValueError(f"bad line {ln} in {path}")
        target = lines[i]
        s = target.strip()
        if s == '' or s.startswith('#'):
            raise ValueError(f"target is blank or comment at {path}:{ln}: {s!r}")
        j = i - 1
        while j >= 0 and lines[j].strip() == '':
            j -= 1
        if j >= 0 and lines[j].strip().startswith('#'):
            raise ValueError(f"already has comment above at {path}:{ln}: {s!r}")
        indent = target[:len(target) - len(target.lstrip('\t '))]
        end = '\r\n' if target.endswith('\r\n') else '\n'
        lines.insert(i, indent + comment + end)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(f"{path}: inserted {len(mapping)} comments")

def verify(paths):
    total_miss, total_runs = audit(paths, show_lines=True)
    return total_miss, total_runs
