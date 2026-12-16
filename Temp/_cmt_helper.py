import sys
from pathlib import Path
sys.path.insert(0, 'Temp')
import _cmt_tool as t


def _split_eol(raw_line):
    if raw_line.endswith('\r\n'):
        return raw_line[:-2], '\r\n'
    if raw_line.endswith('\n'):
        return raw_line[:-1], '\n'
    return raw_line, ''


def apply_file(path, rewrites=None, inserts=None):
    rewrites = rewrites or {}
    inserts = inserts or {}
    raw = open(path, 'rb').read().decode('utf-8')
    lines = raw.splitlines(keepends=True)
    for ln, comment in rewrites.items():
        core, eol = _split_eol(lines[ln - 1])
        s = core.strip()
        if not s.startswith('#'):
            raise ValueError(f'rewrite target not comment {path}:{ln}: {s!r}')
        t.check_comment(comment)
        indent = core[:len(core) - len(core.lstrip('\t '))]
        lines[ln - 1] = indent + comment + eol
    for ln, comment in sorted(inserts.items(), key=lambda x: x[0], reverse=True):
        i = ln - 1
        if i < 0 or i >= len(lines):
            raise ValueError(f'bad line {ln} in {path}')
        target = lines[i]
        core, eol = _split_eol(target)
        s = core.strip()
        if s == '' or s.startswith('#'):
            raise ValueError(f'target blank/comment at {path}:{ln}: {s!r}')
        j = i - 1
        while j >= 0 and _split_eol(lines[j])[0].strip() == '':
            j -= 1
        if j >= 0 and _split_eol(lines[j])[0].strip().startswith('#'):
            raise ValueError(f'already has comment above at {path}:{ln}: {s!r}')
        t.check_comment(comment)
        indent = core[:len(core) - len(core.lstrip('\t '))]
        if eol == '':
            eol = '\n'
        lines.insert(i, indent + comment + eol)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(f'{path}: rewrote {len(rewrites)}, inserted {len(inserts)}')
