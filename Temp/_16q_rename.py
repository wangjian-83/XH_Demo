import re, os, sys, time, difflib

F = 'Assets/PlateauLab/PlateauLab.gd'
ENGINE = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
          '_shortcut_input', '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree',
          '_draw', '_to_string'}

def camel(name):
    parts = [p for p in name.split('_') if p]
    if not parts:
        return name
    out = parts[0]
    for p in parts[1:]:
        out += p[:1].upper() + p[1:]
    return out

def pascal(name):
    parts = [p for p in name.split('_') if p]
    return ''.join(p[:1].upper() + p[1:] for p in parts if p)

def localName(name):
    c = camel(name)
    return c if c.startswith('_') else '_' + c

def paramName(name):
    if name.startswith('_'):
        return '_' + camel(name.lstrip('_'))
    return camel(name)

IDENT = re.compile(r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*(?![A-Za-z0-9_])')

def splitSegs(line):
    segs, i, n, buf, inq = [], 0, len(line), '', None
    while i < n:
        ch = line[i]
        if inq:
            s = ''; j = i
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        if ch == '#':
            if buf:
                segs.append(('code', buf)); buf = ''
            segs.append(('comment', line[i:]))
            return segs
        if ch in '"\'':
            if buf:
                segs.append(('code', buf)); buf = ''
            inq = ch; s = ch; j = i + 1
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        buf += ch; i += 1
    if buf:
        segs.append(('code', buf))
    return segs

def splitParams(s):
    parts, depth, cur = [], 0, ''
    for ch in s:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return [p.strip() for p in parts if p.strip()]

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(')

def indentLen(line):
    return len(line) - len(line.lstrip('\t '))

MEMBERS = {'_tiles': 'tiles', '_elev': 'elev', '_stair': 'stair', '_blocked': 'blocked',
           '_token': 'token', '_token_cell': 'tokenCell', '_move_path': 'movePath',
           '_moving': 'moving', '_shot_mode': 'shotMode', '_zoom': 'zoom', '_dragging': 'dragging'}
METHODS = {'_walk_test': 'WalkTest', '_build_map': 'BuildMap', '_stair_exposed': 'StairExposed',
           '_blob': 'Blob', '_build_scene': 'BuildScene', '_rgba_word': 'RgbaWord',
           '_cell_ground_pos': 'CellGroundPos', '_cell_lift': 'CellLift',
           '_add_tree_marker': 'AddTreeMarker', '_add_token': 'AddToken', '_add_hint': 'AddHint',
           '_zoom_at': 'ZoomAt', '_pick_cell': 'PickCell', '_cell_at_local': 'CellAtLocal',
           '_walkable': 'Walkable', '_walk_to': 'WalkTo', '_advance': 'Advance', '_bfs': 'Bfs'}
PRE = [
    ('plateau_ground.gdshader', 'PlateauGround.gdshader'),
    ('wall_strip.png', 'wallStrip.png'),
    ('stair_strip.png', 'stairStrip.png'),
    ('plateau_lab.tscn', 'PlateauLab.tscn'),
]

def process(text):
    for a, b in PRE:
        if a not in text:
            raise SystemExit('PRE missing: %r' % a)
        text = text.replace(a, b)
    lines = text.split('\n')
    globalMap = {}
    globalMap.update(MEMBERS); globalMap.update(METHODS)

    def applyLookup(seg, lookup):
        def rep(m):
            name = m.group(0)
            pre = seg[:m.start()].rstrip()
            if pre.endswith('.'):
                return globalMap.get(name, name)
            return lookup(name)
        return IDENT.sub(rep, seg)

    def renderLine(line, lookup):
        out = []
        for kind, seg in splitSegs(line):
            out.append(seg if kind == 'string' else applyLookup(seg, lookup))
        return ''.join(out)

    result = []
    i, n = 0, len(lines)
    while i < n:
        m = FUNC_RE.match(lines[i])
        if not m:
            result.append(renderLine(lines[i], lambda x: globalMap.get(x, x)))
            i += 1
            continue
        fIndent = indentLen(lines[i])
        sig = lines[i]; k = i
        while sig.count('(') - sig.count(')') > 0 and k + 1 < n:
            k += 1; sig += lines[k]
        ps, pe = sig.find('('), sig.rfind(')')
        params = []
        if ps >= 0 and pe > ps:
            for p in splitParams(sig[ps+1:pe]):
                pm = re.match(r'([A-Za-z_]\w*)', p)
                if pm:
                    params.append(pm.group(1))
        j = k + 1
        while j < n:
            if lines[j].strip() == '':
                j += 1; continue
            if indentLen(lines[j]) <= fIndent:
                break
            j += 1
        localsMap = {p: paramName(p) for p in params}
        for off in range(k - i + 1, j - i):
            bl = lines[i + off]
            mm = re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', bl)
            if mm:
                nm = mm.group(1)
                if nm not in localsMap:
                    localsMap.setdefault(nm, localName(nm))
        def lookup(x, lm=localsMap):
            if x in lm:
                return lm[x]
            return globalMap.get(x, x)
        for off in range(j - i):
            result.append(renderLine(lines[i + off], lookup))
        i = j
    return '\n'.join(result)

def writeRetry(path, content):
    for _ in range(6):
        try:
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(content)
            return
        except OSError:
            time.sleep(0.4)
    raise OSError(path)

def main():
    apply = '--apply' in sys.argv
    orig = open(F, encoding='utf-8').read()
    new = process(orig)
    diff = list(difflib.unified_diff(orig.split('\n'), new.split('\n'), 'orig', 'new', lineterm='', n=1))
    open('Temp/_16q_diff.txt', 'w', encoding='utf-8').write('\n'.join(diff))
    print('diff lines:', len(diff))
    if apply:
        writeRetry(F, new)
        print('written')

main()
