"""Adventure 改名执行器: 读 adv_plan.json, 按文件应用。
- 成员: 全文裸词 + 点号后 替换 (global_member_map)
- 局部/参数/循环: 仅所属函数行区间, 跳过点号后
- 字符串/注释: 原样
干跑统计 + 抽样; 落盘时写回。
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
    'instantiate','load','preload','new','call','bind','connect','emit','is_queued_for_deletion',
    'set_meta','get_meta','has_meta','remove_meta','set_deferred','call_deferred',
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

def build_line_local(plan):
    line_local = {}
    for f in plan['funcs_by_file']:
        lsub = {}
        for p in f['params'] + f['locals'] + f['forvars']:
            if p in plan['_local_map']:
                lsub[p] = plan['_local_map'][p]
        for ln in range(f['start'], f['end'] + 1):
            line_local[ln] = lsub
    return line_local

def process(path, member_map, local_map, funcs, dry):
    with open(path, encoding='utf-8', errors='replace') as f:
        raw = f.read()
    masked = strip_comments_str_keep_pos(raw)
    lines_raw = raw.split('\n')
    lines_masked = masked.split('\n')
    line_local = {}
    for fdef in funcs:
        lsub = {}
        for p in fdef['params'] + fdef['locals'] + fdef['forvars']:
            if p in local_map:
                lsub[p] = local_map[p]
        for ln in range(fdef['start'], fdef['end'] + 1):
            line_local[ln] = lsub
    out_lines = []
    cnt_m = cnt_l = 0
    samples = []
    for idx, (rline, mline) in enumerate(zip(lines_raw, lines_masked), start=1):
        lsub = line_local.get(idx, {})
        n = len(mline)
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
                if (not after_dot) and word in lsub:
                    repl = lsub[word]
                    cnt_l += 1
                elif word in member_map and word not in ENGINE_KEEP:
                    repl = member_map[word]
                    cnt_m += 1
                if repl is not None:
                    out_line.append(rline[pos:i])
                    out_line.append(repl)
                    if len(samples) < 3 and word in member_map:
                        samples.append((idx, word, repl))
                    pos = j
                i = j
                continue
            i += 1
        out_line.append(rline[pos:])
        out_lines.append(''.join(out_line))
    new_text = '\n'.join(out_lines)
    if not dry and (cnt_m or cnt_l):
        with open(path, 'w', encoding='utf-8') as f:
            f.write(new_text)
    return cnt_m, cnt_l, samples

def main():
    dry = '--dry' in sys.argv
    d = json.load(open('Temp/adv_plan.json', encoding='utf-8'))
    gm = d['global_member_map']
    total_m = total_l = 0
    for p in sorted(d['member_by_file'].keys()):
        member_map = d['member_by_file'][p]
        local_map = d['local_by_file'][p]
        funcs = d['funcs_by_file'][p]
        m, l, smp = process(p, member_map, local_map, funcs, dry)
        if m or l:
            total_m += m; total_l += l
            print(f'{p}: member={m} local={l}')
    print(f'=== total member={total_m} local={total_l} dry={dry} ===')

if __name__ == '__main__':
    main()
