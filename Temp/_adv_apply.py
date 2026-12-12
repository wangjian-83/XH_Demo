"""Adventure 块命名重置执行器。
读 _adv_analyze 的分析结果, 对每个文件:
 - 成员映射: 裸词 + 点号后(仅当该名在本块成员集合内, 且不是 ENGINE_KEEP/引擎内建) 全部替换
 - 局部/参数映射: 仅在对应函数体范围内替换(按行区间), 跳过点号后
 - 字符串/注释不动
干跑模式先输出统计与样例。
"""
import re, sys, os, json

ENGINE_KEEP = {
    'is_empty','is_valid','strip_edges','set_shader_parameter','randi_range','add_child',
    'has_method','get_ticks_usec','randf_range','distance_to','mouse_filter','begins_with',
    'get_height','set_point_solid','z_index','pivot_offset','is_connected',
    'set_instance_shader_parameter','has_point','flip_h','get_width','file_exists',
    'queue_free','is_point_solid','get_node','get_node_or_null','find_child',
    'duplicate','keys','values','has','get','set','erase','append','push_back',
    'size','sort','clear','merge','is_inside_tree','get_parent','add_theme_font_override',
}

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

def replace_in_code(code, mapping, ranges=None, skip_after_dot_for=None):
    """在掩码后的代码文本上做整词替换, 返回 (新文本, 次数).
    ranges: 允许替换的行区间列表 [(start,end)] 1-based; None 表示全文.
    skip_after_dot_for: 该集合里的名字, 若前面是点号则跳过(局部变量用).
    """
    lines = code.split('\n')
    total = 0
    allowed = None
    if ranges is not None:
        allowed = set()
        for (s, e) in ranges:
            for ln in range(s, e + 1):
                allowed.add(ln)
    out_lines = []
    for idx, line in enumerate(lines, start=1):
        if allowed is not None and idx not in allowed:
            out_lines.append(line)
            continue
        # 逐 token 替换
        new_line = []
        i, n = 0, len(line)
        while i < n:
            ch = line[i]
            if ch.isalpha() or ch == '_':
                j = i
                while j < n and (line[j].isalnum() or line[j] == '_'):
                    j += 1
                word = line[i:j]
                if word in mapping and word not in ENGINE_KEEP:
                    # 检查前面是否点号
                    k = i - 1
                    while k >= 0 and line[k] in ' \t':
                        k -= 1
                    after_dot = k >= 0 and line[k] == '.'
                    if after_dot and skip_after_dot_for and word in skip_after_dot_for:
                        new_line.append(word)
                    else:
                        new_line.append(mapping[word])
                        total += 1
                else:
                    new_line.append(word)
                i = j
                continue
            new_line.append(ch)
            i += 1
        out_lines.append(''.join(new_line))
    return '\n'.join(out_lines), total

def process_file(path, info, dry=True):
    with open(path, encoding='utf-8', errors='replace') as f:
        raw = f.read()
    masked = strip_comments_str_keep_pos(raw)
    # 恢复字符串/注释原文用于输出: 我们直接在 raw 上按 masked 的 token 位置替换
    # 更简单: 用 masked 定位, 把替换结果映射回 raw
    mmap = info['mapping_member']
    lmap = info['mapping_local']
    # 1) 成员替换: 全文, 点号后也替换(成员名在整个块内是全局的)
    #    但需要避免把局部同名变量误换成成员新名. 局部优先策略: 先做局部(按范围), 再做成员(剩余裸词).
    #    先做局部替换
    func_ranges = []
    for fdef in info['funcs']:
        func_ranges.append((fdef['start'], fdef['end']))
    # 局部映射中, 点号后的名字(如 self.x 不算, 但 obj.x 若 x 是局部名则不太可能) 跳过
    new_raw = raw
    total_local = 0
    total_member = 0
    # 逐函数局部替换
    # 为避免行号偏移(替换不改变行数), 按行处理安全
    # 用 masked 版本做替换, 同时构造 raw 的相同替换
    # 策略: 对每一行, 若该行在某个函数范围内, 则该行使用 局部映射(裸词, 点号后跳过) 再叠加成员映射(点号后允许)
    # 但局部与成员同名遮蔽 -> 该行裸词优先局部(已在 shadow 报告), 这里局部优先.
    lines_raw = raw.split('\n')
    lines_masked = masked.split('\n')
    # 建立 行号->函数局部映射 与 是否函数内
    line_local = {}
    line_in_func = set()
    for fdef in info['funcs']:
        lsub = {}
        for p in fdef['params'] + fdef['locals'] + fdef['forvars']:
            if p in lmap:
                lsub[p] = lmap[p]
        for ln in range(fdef['start'], fdef['end'] + 1):
            line_in_func.add(ln)
            line_local[ln] = lsub
    out_lines = []
    for idx, (rline, mline) in enumerate(zip(lines_raw, lines_masked), start=1):
        lsub = line_local.get(idx, {})
        new_tokens = []
        i, n = 0, len(mline)
        while i < n:
            ch = mline[i]
            if ch.isalpha() or ch == '_':
                j = i
                while j < n and (mline[j].isalnum() or mline[j] == '_'):
                    j += 1
                word = mline[i:j]
                # 判断前面是否点号
                k = i - 1
                while k >= 0 and mline[k] in ' \t':
                    k -= 1
                after_dot = k >= 0 and mline[k] == '.'
                repl = None
                if word in lsub and not after_dot:
                    repl = lsub[word]
                    total_local += 1
                elif word in mmap and word not in ENGINE_KEEP:
                    # 成员: 点号后也替换
                    repl = mmap[word]
                    total_member += 1
                if repl is not None:
                    new_tokens.append(repl)
                else:
                    new_tokens.append(word)
                i = j
                continue
            new_tokens.append(ch)
            i += 1
        # 用 masked 的 token 位置把替换写回 raw(保持字符串/注释原文)
        # 由于长度变化, 需要逐字符重建: 遍历 masked, 记录 token 替换, 原样拼接 raw 的非 token 段
        out_line = []
        pos = 0
        i = 0
        while i < n:
            ch = mline[i]
            if ch.isalpha() or ch == '_':
                j = i
                while j < n and (mline[j].isalnum() or mline[j] == '_'):
                    j += 1
                word = mline[i:j]
                k = i - 1
                while k >= 0 and mline[k] in ' \t':
                    k -= 1
                after_dot = k >= 0 and mline[k] == '.'
                repl = None
                if word in lsub and not after_dot:
                    repl = lsub[word]
                elif word in mmap and word not in ENGINE_KEEP:
                    repl = mmap[word]
                if repl is not None:
                    out_line.append(rline[pos:i])
                    out_line.append(repl)
                    pos = j
                i = j
                continue
            i += 1
        out_line.append(rline[pos:])
        out_lines.append(''.join(out_line))
    new_text = '\n'.join(out_lines)
    if not dry and (total_local or total_member):
        with open(path, 'w', encoding='utf-8') as f:
            f.write(new_text)
    return total_member, total_local, new_text

def main():
    dry = '--dry' in sys.argv
    root = 'Assets/Scripts/Adventure'
    info_path = 'Temp/adv_analysis.json'
    info_all = json.load(open(info_path, encoding='utf-8'))
    total_m = total_l = 0
    changed = []
    for p, info in sorted(info_all.items()):
        m, l, _ = process_file(p, info, dry=dry)
        if m or l:
            total_m += m; total_l += l
            changed.append((p, m, l))
    for p, m, l in changed:
        print(f'{p}: member={m} local={l}')
    print(f'=== total member={total_m} local={total_l} files={len(changed)} ===')

if __name__ == '__main__':
    main()
