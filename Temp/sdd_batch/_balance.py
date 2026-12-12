import io

FILES = [
    'Assets/Scripts/Adventure/world_view.gd',
    'Assets/Scripts/Adventure/sim/world_sim.gd',
    'Assets/Scripts/Adventure/npc_brain.gd',
    'Assets/Scripts/Adventure/monster_brain.gd',
    'Assets/Scripts/Adventure/npc_world.gd',
    'Assets/Scripts/Adventure/monster_world.gd',
]

BAL = {'(': 0, '[': 0, '{': 0}
PAIRS = {')': '(', ']': '[', '}': '{'}
BACKSLASH = chr(92)

for p in FILES:
    s = io.open(p, encoding='utf-8').read()
    bal = dict(BAL)
    err = None
    for ln, line in enumerate(s.split('\n'), 1):
        code = ''
        j = 0
        q = None
        while j < len(line):
            c = line[j]
            if q:
                if c == BACKSLASH:
                    j += 2
                    continue
                if c == q:
                    q = None
                j += 1
                continue
            if c == '#':
                break
            if c == '"' or c == "'":
                q = c
                j += 1
                continue
            code += c
            j += 1
        for c in code:
            if c in bal:
                bal[c] += 1
            elif c in PAIRS:
                bal[PAIRS[c]] -= 1
                if bal[PAIRS[c]] < 0 and err is None:
                    err = (ln, c)
    if any(v != 0 for v in bal.values()) or err:
        print(p, bal, err)
    else:
        print(p, 'balanced')
