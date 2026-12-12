"""检测: 成员名(小驼峰, 未改名) 在函数体内被 _前缀 同名局部变量遮蔽后,
body 里本意是成员的引用是否被误改成 _local.
方法: 对比备份与当前, 在备份里找 'var X' (X为成员名) 且 body 有 X.call()/X.xxx 成员用法;
当前文件里这些位置是否变成 _X.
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

def main():
    pre_root = 'Temp/adv_pre_camel'
    cur_root = 'Assets/Scripts/Adventure'
    for dp, dirs, fns in os.walk(cur_root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            cur = os.path.join(dp, fn)
            rel = os.path.relpath(cur, cur_root)
            pre = os.path.join(pre_root, rel)
            if not os.path.exists(pre):
                continue
            pre_raw = open(pre, encoding='utf-8', errors='replace').read()
            cur_raw = open(cur, encoding='utf-8', errors='replace').read()
            pre_mask = strip_comments_str_keep_pos(pre_raw).split('\n')
            cur_mask = strip_comments_str_keep_pos(cur_raw).split('\n')
            # 找备份中的局部 var X, X 是成员名(小写开头无下划线)
            for idx, line in enumerate(pre_mask):
                m = re.match(r'^(\s+)var\s+([a-z][A-Za-z0-9_]*)\s*[:=]', line)
                if not m:
                    continue
                name = m.group(2)
                if '_' in name:
                    continue
                # 检查该函数后续行是否有 name.call() 或 name.xxx 成员访问
                # 简化: 检查后续 30 行内 name.call(
                window = '\n'.join(pre_mask[idx+1:idx+31])
                if re.search(r'\b' + re.escape(name) + r'\.(call|is_valid|has)\b', window):
                    # 当前文件对应行是否变成 _name
                    if idx < len(cur_mask) and re.search(r'\b_' + re.escape(name) + r'\.(call|is_valid|has)\b', cur_mask[idx]):
                        print(f'{cur}:{idx+1}  original `var {name}` shadows member; now uses _{name}.call -> check')
                        print(f'   pre: {pre_mask[idx].strip()}')
                        print(f'   cur: {cur_mask[idx].strip()}')

main()
