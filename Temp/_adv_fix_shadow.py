"""批量修复: 局部 `_X` 遮蔽成员 `X` 时, 本意访问成员的 `_X.` 引用恢复为 `X.`。
判定: 文件内存在成员 X(小驼峰, 无下划线), 且同一函数内声明了 `var _X`, 则
  1) 声明行之后、函数结束前, 出现 `_X.` 且该处语义是成员访问(无法静态判定, 按启发式:
     若 `_X` 在声明行之前就被使用 -> 那是成员, 恢复; 若声明行之后才用 -> 是局部, 保留)
更精确的做法: 只在"声明行之前"出现 `_X.` 的位置恢复为 `X.`(因为声明前 _X 未定义, 必是成员引用被误改).
再加一类: 声明行同一行右侧 `var _X := f(_X...)` 的右侧 _X 也是成员(自引用声明) -> 恢复.
"""
import re, os, sys

def strip_comments_str_keep_pos(text):
    out = list(text)
    i, n = 0, len(text)
    in_str = None
    while i < n:
        ch = text[i]
        if in_str:
            if ch == '\\' and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == in_str:
                in_str = None
                i += 1; continue
            if ch != '\n':
                out[i] = ' '
            i += 1
            continue
        if ch in '"\'':
            in_str = ch
            i += 1; continue
        if ch == '#':
            while i < n and text[i] != '\n':
                out[i] = ' '
                i += 1
            continue
        i += 1
    return ''.join(out)

def find_func_ranges(mask_lines):
    """返回 [(start,end,indent)] 0-based 行区间."""
    ranges = []
    cur = None
    for idx, line in enumerate(mask_lines):
        s = line.strip()
        if not s:
            continue
        indent = len(line) - len(line.lstrip(' \t'))
        if cur is not None and indent <= cur[2]:
            cur[1] = idx - 1
            ranges.append(tuple(cur))
            cur = None
        if re.match(r'^(static\s+)?func\s+\w+', s):
            cur = [idx, len(mask_lines) - 1, indent]
    if cur is not None:
        ranges.append(tuple(cur))
    return ranges

def main(dry=False):
    total = 0
    for dp, dirs, fns in os.walk('Assets/Scripts/Adventure'):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn)
            raw = open(p, encoding='utf-8', errors='replace').read()
            mask = strip_comments_str_keep_pos(raw)
            mask_lines = mask.split('\n')
            raw_lines = raw.split('\n')
            # 成员集: 顶层 var, 小驼峰(无下划线) 或 Pascal(都可能是被遮蔽的成员)
            members = set()
            for line in mask_lines:
                m = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z][A-Za-z0-9_]*)\s*[:=]', line)
                if m and '_' not in m.group(1):
                    members.add(m.group(1))
            funcs = find_func_ranges(mask_lines)
            changed = False
            new_raw_lines = list(raw_lines)
            for (fs, fe, findent) in funcs:
                body_mask = mask_lines[fs:fe+1]
                # 找该函数内的局部声明 var _X
                decls = {}
                for li, line in enumerate(body_mask):
                    m = re.match(r'^\s+(?:static\s+)?var\s+_([A-Za-z][A-Za-z0-9_]*)\b(.*)$', line)
                    if m:
                        base = m.group(1)
                        if base in members:
                            decls.setdefault(base, []).append((li, m.group(2)))
                for base, dlist in decls.items():
                    for (dli, rest) in dlist:
                        abs_decl = fs + dli
                        # 1) 声明行右侧的自引用: var _X := f(_X...) -> 右侧 _X 恢复为 X
                        rhs = rest
                        if re.search(r'\b_' + re.escape(base) + r'\b', rhs):
                            # 只改右侧(去掉 := 前的部分不涉及)
                            new_rest = re.sub(r'\b_' + re.escape(base) + r'\b', base, rhs)
                            old_line = new_raw_lines[abs_decl]
                            # 用 masked 行替换回 raw: 找到 'var _X' 之后的部分
                            mm = re.match(r'^(\s+(?:static\s+)?var\s+_' + re.escape(base) + r'\b)(.*)$', old_line)
                            if mm:
                                new_raw_lines[abs_decl] = mm.group(1) + re.sub(r'\b_' + re.escape(base) + r'\b', base, mm.group(2))
                                changed = True
                        # 2) 声明行之前(本函数内)出现 _X. -> 必是成员引用
                        for li in range(0, dli):
                            line_mask = body_mask[li]
                            if re.search(r'\b_' + re.escape(base) + r'\.', line_mask):
                                abs_li = fs + li
                                old_line = new_raw_lines[abs_li]
                                mm = re.match(r'^(.*)$', old_line)
                                # 用 mask 定位替换(避开字符串): 简化-按 token 替换
                                new_line = replace_token(old_line, '_' + base, base)
                                if new_line != old_line:
                                    new_raw_lines[abs_li] = new_line
                                    changed = True
            if changed:
                if not dry:
                    with open(p, 'w', encoding='utf-8') as f:
                        f.write('\n'.join(new_raw_lines))
                total += 1
                print(('DRY ' if dry else 'FIX ') + p)
    print(f'=== files changed: {total} dry={dry} ===')

def replace_token(line, old, new):
    """替换裸 token(前后非标识符字符)."""
    return re.sub(r'(?<![A-Za-z0-9_])' + re.escape(old) + r'(?![A-Za-z0-9_])', new, line)

if __name__ == '__main__':
    main(dry=('--dry' in sys.argv))
