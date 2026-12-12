# -*- coding: utf-8 -*-
# C 组静态对账：裸标识符 X 未声明但 _X 已声明 → 补下划线；并修 npcSpeech/ lambda 参数
import io, os, re
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
os.chdir(ROOT)
files = [l.strip() for l in io.open('Temp/_19c_filelist.txt', encoding='utf-8') if l.strip()]

ID = re.compile(r'[A-Za-z_]\w*')

def mask_code(raw):
    """逐行给出 code 文本：字符串(含裸跨行)与注释替换为空格，保持长度。"""
    out = []
    state = None  # '"' / "'" / '"""' / "'''"
    for line in raw.split('\n'):
        chars = list(line)
        i, n = 0, len(line)
        while i < n:
            c = line[i]
            if state is None:
                if c == '#':
                    for k in range(i, n):
                        chars[k] = ' '
                    break
                if line.startswith('"""', i):
                    state = '"""'
                    chars[i:i+3] = ' ' * 3; i += 3; continue
                if line.startswith("'''", i):
                    state = "'''"
                    chars[i:i+3] = ' ' * 3; i += 3; continue
                if c == '"':
                    state = '"'; chars[i] = ' '; i += 1; continue
                if c == "'":
                    state = "'"; chars[i] = ' '; i += 1; continue
                i += 1
            else:
                if state in ('"', "'"):
                    if c == '\\' and i + 1 < n:
                        chars[i] = ' '; chars[i+1] = ' '; i += 2; continue
                    if c == state:
                        chars[i] = ' '; state = None; i += 1; continue
                    chars[i] = ' '; i += 1
                else:
                    if line.startswith(state, i):
                        chars[i:i+3] = ' ' * 3; state = None; i += 3; continue
                    chars[i] = ' '; i += 1
        out.append(''.join(chars))
    return out

def declared_names(code_lines):
    names = set()
    for line in code_lines:
        for m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(([^)]*)\)', line):
            names.add(m.group(1))
            for pp in m.group(2).split(','):
                pm = re.match(r'\s*([A-Za-z_]\w*)', pp)
                if pm:
                    names.add(pm.group(1))
        for m in re.finditer(r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)', line):
            names.add(m.group(1))
        for m in re.finditer(r'^\s*const\s+([A-Za-z_]\w*)', line):
            names.add(m.group(1))
        for m in re.finditer(r'\bsignal\s+([A-Za-z_]\w*)', line):
            names.add(m.group(1))
        for m in re.finditer(r'\benum\s+([A-Za-z_]\w*)', line):
            names.add(m.group(1))
        for m in re.finditer(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', line):
            names.add(m.group(1))
        for m in re.finditer(r'func\s*\(([^)]*)\)', line):
            for pp in m.group(1).split(','):
                pm = re.match(r'\s*([A-Za-z_]\w*)', pp)
                if pm:
                    names.add(pm.group(1))
        for m in re.finditer(r'add_user_signal\("([A-Za-z_]\w*)"', line):
            names.add(m.group(1))
    return names

changed_files = 0
for f in files:
    raw = io.open(f, encoding='utf-8').read()
    code = mask_code(raw)
    decl = declared_names(code)
    # 修复：裸 X（非 .X）未声明，但 _X 已声明
    fix = {}
    for line in code:
        for m in re.finditer(r'(?<![\w.])[A-Za-z]\w*', line):
            x = m.group(0)
            if x.startswith('_') or x in decl or x in ('null','true','false','self','super'):
                continue
            if ('_' + x) in decl:
                fix[x] = '_' + x
    if fix:
        # 只在 code 区替换
        new_lines = []
        lines = raw.split('\n')
        for idx, line in enumerate(lines):
            codeline = code[idx]
            out = []
            pos = 0
            for m in re.finditer(r'[A-Za-z_]\w*', codeline):
                out.append(line[pos:m.start()])
                tok = m.group(0)
                # 查前一个非空格字符是否 '.'
                pre = codeline[:m.start()].rstrip()
                if pre and pre[-1] == '.':
                    out.append(tok)
                else:
                    out.append(fix.get(tok, tok))
                pos = m.end()
            out.append(line[pos:])
            new_lines.append(''.join(out))
        t2 = '\n'.join(new_lines)
    else:
        t2 = raw
    # 附加修复
    t2b = t2.replace('"npc_speech.json"', '"npcSpeech.json"')
    t2b = re.sub(r'\bnew_cond\b', 'newCond', t2b)
    if t2b != raw:
        for _ in range(6):
            try:
                io.open(f, 'w', encoding='utf-8', newline='').write(t2b); break
            except OSError:
                pass
        changed_files += 1
print('reconciled files:', changed_files)
