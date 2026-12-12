"""声明级改名执行器：跳过字符串/注释，按 scene/member/scope 三类规则替换。
plan.json = {"files":[{"path":..., "scene":{old:new}, "member":{old:new},
  "scopes":[{"start":1,"end":10,"names":{old:new}}]}]}
scene: 全文件裸词；member: 全文件非点号裸词；scope: 仅行区间内的非点号裸词。
"""
import json
import re
import sys


def mask(text):
    out = list(text)
    i = 0
    n = len(text)
    quote = None
    while i < n:
        ch = text[i]
        if quote:
            if ch == '\\' and i + 1 < n:
                out[i] = out[i + 1] = ' '
                i += 2
                continue
            if ch == quote:
                quote = None
            elif ch != '\n':
                out[i] = ' '
            i += 1
            continue
        if ch in '"\'':
            quote = ch
            i += 1
            continue
        if ch == '#':
            while i < n and text[i] != '\n':
                out[i] = ' '
                i += 1
            continue
        i += 1
    return ''.join(out)


def replace_one(entry, dry):
    path = entry['path']
    with open(path, encoding='utf-8') as handle:
        raw = handle.read()
    masked_lines = mask(raw).split('\n')
    raw_lines = raw.split('\n')
    scene = entry.get('scene', {})
    member = entry.get('member', {})
    scopes = entry.get('scopes', [])
    counts = {'scene': 0, 'member': 0, 'scope': 0}
    out_lines = []
    for line_no, (masked, raw_line) in enumerate(zip(masked_lines, raw_lines), 1):
        rules = []
        for scope in scopes:
            if int(scope.get('start', 0)) <= line_no <= int(scope.get('end', 0)):
                rules.append(scope.get('names', {}))
        parts = []
        pos = 0
        for match in re.finditer(r'[A-Za-z_][A-Za-z0-9_]*', masked):
            word = match.group(0)
            left = match.start()
            right = match.end()
            k = left - 1
            while k >= 0 and masked[k] in ' \t':
                k -= 1
            after_dot = k >= 0 and masked[k] == '.'
            repl = None
            kind = None
            if word in scene:
                repl = scene[word]
                kind = 'scene'
            else:
                for table in rules:
                    if word in table and not after_dot:
                        repl = table[word]
                        kind = 'scope'
                        break
                if repl is None and word in member and not after_dot:
                    repl = member[word]
                    kind = 'member'
            if repl is None:
                continue
            parts.append(raw_line[pos:left])
            parts.append(repl)
            counts[kind] += 1
            pos = right
        parts.append(raw_line[pos:])
        out_lines.append(''.join(parts))
    new = '\n'.join(out_lines)
    if new != raw and not dry:
        with open(path, 'w', encoding='utf-8') as handle:
            handle.write(new)
    return counts


def main():
    dry = '--dry' in sys.argv
    plan_path = next(a for a in sys.argv[1:] if not a.startswith('--'))
    with open(plan_path, encoding='utf-8') as handle:
        plan = json.load(handle)
    total = {'scene': 0, 'member': 0, 'scope': 0}
    for entry in plan['files']:
        counts = replace_one(entry, dry)
        print(entry['path'], counts)
        for key in total:
            total[key] += counts[key]
    print('TOTAL', total, 'dry=' + str(dry))


if __name__ == '__main__':
    main()
