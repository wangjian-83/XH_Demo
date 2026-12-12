"""为块16小批生成命名重置计划：成员->小驼峰，方法/常量->Pascal/全大写，参数->小驼峰，局部/for->_小驼峰。"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, 'Temp')
from _scan_v3 import strip_strings, split_params, strip_annotations, ENGINE_CALLBACKS, is_snake


def camel(name, local=False):
    body = name[1:] if name.startswith('_') else name
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    first = parts[0]
    first = first.lower() if first.isupper() else first[0].lower() + first[1:]
    out = first + ''.join(p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:] for p in parts[1:])
    return '_' + out if local else out


def pascal(name):
    body = name[1:] if name.startswith('_') else name
    parts = [p for p in body.split('_') if p]
    return ''.join(p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:] for p in parts)


def build(path):
    lines = Path(path).read_text(encoding='utf-8').splitlines()
    entry = {'path': path, 'scene': {}, 'member': {}, 'scopes': []}
    funcs = []
    func_start = None
    func_indent = None
    for idx, raw in enumerate(lines, 1):
        code = strip_strings(raw)
        stripped = code.strip()
        if not stripped or stripped.startswith('#'):
            continue
        indent = len(code) - len(code.lstrip(' \t'))
        if func_indent is not None and indent <= func_indent:
            funcs[-1]['end'] = idx - 1
            func_indent = None
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)$', stripped)
        if m:
            fname = m.group(2)
            if fname not in ENGINE_CALLBACKS and (fname.startswith('_') or is_snake(fname) or fname[0].islower()):
                entry['scene'][fname] = pascal(fname) if fname.startswith('_') or is_snake(fname) else fname[0].upper() + fname[1:]
            params = m.group(3)
            names = {}
            scan = params
            while scan.count('(') + 1 > scan.count(')'):
                nxt = lines[idx].strip()
                scan += ' ' + strip_strings(nxt)
            scan = scan.split('->')[0].split(')')[0]
            for p in split_params(scan):
                p = p.strip()
                pname = p.split(':')[0].split('=')[0].strip()
                if pname.startswith('_') or not pname or pname in ('self', 'super'):
                    continue
                if is_snake(pname):
                    names[pname] = camel(pname)
            funcs.append({'start': idx, 'end': len(lines), 'names': names})
            func_indent = indent
            continue
        stripped_no_ann = strip_annotations(stripped)
        mv = re.match(r'^(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', stripped_no_ann)
        if mv:
            vname = mv.group(2)
            is_member = func_indent is None
            if is_member:
                if vname.startswith('_'):
                    entry['member'][vname] = camel(vname)
                elif is_snake(vname):
                    entry['member'][vname] = camel(vname)
            elif not vname.startswith('_'):
                funcs[-1]['names'][vname] = camel(vname, True)
            continue
        mf = re.match(r'^for\s+(.+?)\s+in\s', stripped)
        if mf:
            for vname in split_params(mf.group(1)):
                vname = vname.strip().split(':')[0].strip()
                if vname and not vname.startswith('_'):
                    funcs[-1]['names'][vname] = camel(vname, True)
            continue
        mcx = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
        if mcx:
            cname = mcx.group(1)
            if not re.match(r'^[A-Z][A-Z0-9_]*$', cname):
                entry['scene'][cname] = cname.upper()
    if funcs:
        funcs[-1]['end'] = len(lines)
    entry['scopes'] = [f for f in funcs if f['names']]
    return entry


def main():
    paths = [a for a in sys.argv[1:] if not a.startswith('--')]
    out = {'files': [build(p) for p in paths]}
    target = next((a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--out=')), 'Temp/_16_plan.json')
    Path(target).write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding='utf-8')
    print(target)


if __name__ == '__main__':
    main()
