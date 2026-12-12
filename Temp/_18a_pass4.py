# -*- coding: utf-8 -*-
# 18A 第四遍：点号优先级 SKIP > SPECIAL > LIVE > ENGINE > engineDot > fallback
import io, re, glob, json

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
BS = chr(92)
SPECIAL = set('''remove_at to_int to_float get_slice strip_edges begins_with ends_with is_valid_int is_valid_float
is_valid_hex_number is_valid_ip_address is_valid_html_color is_valid_filename is_valid_identifier
distance_to distance_squared_to direction_to angle_to angle_to_point to_byte_array to_ascii_buffer
to_utf8_buffer to_utf16_buffer to_utf32_buffer get_basename get_extension get_file trim_prefix trim_suffix
trim_left trim_right uri_decode uri_encode xml_escape xml_unescape c_escape c_unescape json_escape
json_unescape to_camel_case to_pascal_case to_snake_case pad_zeros pad_decimals sort_custom is_absolute_path
simplify_path is_instance_valid is_instance_of get_node get_tree get_parent get_children add_child
remove_child queue_free set_deferred call_deferred get_meta set_meta has_meta has_method has_signal
is_connected push_error push_warning get_viewport get_node_or_null create_tween create_timer
get_ticks_msec get_ticks_usec array_from_js dictionary_from_js create_fake_javascript_object
emit_signal_from_js_callback get_video_size godot2js_args invoke_js invoke_js_argv is_run_in_tt on_hide
on_close on_error on_load is_ended err_code err_msg login_async anonymous_code create_rewarded_ad
create_banner_ad'''.split())
SKIP = {'world_cache'}

m = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = m['live']
EDOT = set(m['engineDot'])
ENG = set(x.strip() for x in io.open(ROOT + 'Temp/EngineNames.txt', encoding='utf-8') if x.strip())

def camel(name):
    parts = name.split('_')
    out = parts[0]
    for p in parts[1:]:
        if p:
            out += p[:1].upper() + p[1:]
    return out

def dot_map(name, nxt):
    if name in SKIP:
        return name
    if name in SPECIAL:
        return name
    if name in LIVE:
        return LIVE[name]
    if name in ENG:
        return name
    if name in EDOT:
        return name
    return (name[:1].upper() + name[1:]) if nxt == '(' else camel(name)

def split_line(line):
    segs = []; i = 0; n = len(line); cur = ''
    while i < n:
        c = line[i]
        if c == '#':
            if cur: segs.append(('code', cur)); cur = ''
            segs.append(('comment', line[i:])); return segs
        if c == '"' or c == "'":
            if cur: segs.append(('code', cur)); cur = ''
            j = i + 1; s = c
            while j < n:
                if line[j] == BS and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == c:
                    j += 1; break
                j += 1
            segs.append(('string', s)); i = j; continue
        cur += c; i += 1
    if cur: segs.append(('code', cur))
    return segs

DOT_RE = re.compile(r'(?<=\.)([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\b')

tot = 0
for p in glob.glob(ROOT + 'tests/sim/*.gd'):
    t = io.open(p, encoding='utf-8').read()
    ch = 0; out = []
    for line in t.split('\n'):
        segs = []
        for kind, seg in split_line(line):
            if kind == 'code':
                def _d(mm, _s=seg):
                    return dot_map(mm.group(1), _s[mm.end():mm.end()+1])
                seg2 = DOT_RE.sub(_d, seg)
                if seg2 != seg: ch += 1
                segs.append(seg2)
            else:
                segs.append(seg)
        out.append(''.join(segs))
    if ch:
        io.open(p, 'w', encoding='utf-8', newline='').write('\n'.join(out))
        print(p.split('sim' + BS)[-1], 'lines changed', ch)
        tot += ch
print('total', tot)
