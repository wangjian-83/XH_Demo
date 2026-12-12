import re, glob

FILES = sorted(glob.glob('Assets/Scripts/Craft/*.gd'))
STR = re.compile(r'"((?:[^"\\]|\\.)*)"')

for p in FILES:
    print('=' * 20, p)
    text = open(p, encoding='utf-8').read()
    # strip comments per line but keep strings
    for ln, raw in enumerate(text.split('\n'), 1):
        code = raw
        # naive comment removal respecting quotes
        out = []
        i = 0
        q = None
        while i < len(code):
            ch = code[i]
            if q:
                out.append(ch)
                if ch == chr(92) and i + 1 < len(code):
                    out.append(code[i + 1]); i += 2; continue
                if ch == q: q = None
                i += 1; continue
            if ch == '#':
                break
            if ch in '"\'': q = ch
            out.append(ch); i += 1
        line = ''.join(out)
        lits = [m.group(1) for m in STR.finditer(line)]
        if lits:
            print(f'  {ln:4d}: ' + ' | '.join(lits))
