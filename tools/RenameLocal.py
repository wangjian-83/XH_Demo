import re
import sys
import json

BACKSLASH = chr(92)
QUOTES = ('"', "'")


def split_code_and_literal(line):
    """Yield (kind, text) where kind is 'code' or 'literal'."""
    i = 0
    n = len(line)
    start = 0
    while i < n:
        c = line[i]
        if c in QUOTES:
            if start < i:
                yield ('code', line[start:i])
            q = c
            j = i + 1
            while j < n:
                if line[j] == BACKSLASH:
                    j += 2
                    continue
                if line[j] == q:
                    j += 1
                    break
                j += 1
            yield ('literal', line[i:j])
            i = j
            start = j
            continue
        i += 1
    if start < n:
        yield ('code', line[start:n])


def apply_renames(path, mapping):
    keys = sorted(mapping, key=len, reverse=True)
    pat = re.compile(r'(?<![A-Za-z0-9_])(' + '|'.join(re.escape(k) for k in keys) + r')(?![A-Za-z0-9_])')

    def sub(text):
        return pat.sub(lambda m: mapping[m.group(1)], text)

    src = open(path, encoding='utf-8').read()
    lines = src.split('\n')
    out = []
    hits = 0
    for line in lines:
        pieces = []
        for kind, text in split_code_and_literal(line):
            if kind == 'literal':
                pieces.append(text)
            else:
                # 代码段里的注释也替换（注释中的变量名同样要对齐）
                if '#' in text:
                    code, comment = text.split('#', 1)
                    new_code = sub(code)
                    new_comment = sub(comment)
                    hits += (new_code != code) + (new_comment != comment)
                    pieces.append(new_code + '#' + new_comment)
                else:
                    new_text = sub(text)
                    if new_text != text:
                        hits += 1
                    pieces.append(new_text)
        out.append(''.join(pieces))
    new_src = '\n'.join(out)
    if new_src != src:
        open(path, 'w', encoding='utf-8', newline='').write(new_src)
    return hits


if __name__ == '__main__':
    cfg_path = sys.argv[1]
    cfg = json.load(open(cfg_path, encoding='utf-8'))
    path = cfg['path']
    mapping = cfg['map']
    hits = apply_renames(path, mapping)
    print('file=%s hits=%d' % (path, hits))
