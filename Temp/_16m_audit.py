import re, glob

ENGINE_CB = {'ready', 'process', 'physics_process', 'input', 'unhandled_input', 'gui_input',
             'shortcut_input', 'notification', 'init', 'static_init', 'enter_tree', 'exit_tree',
             'draw', 'to_string'}
PLATFORM_VIRTUALS = {'_get_name', '_get_logo', '_get_binary_extensions',
                     '_has_valid_export_configuration', '_has_valid_project_configuration',
                     '_get_export_option_visibility', '_get_platform_features',
                     '_get_preset_features', '_get_debug_protocol', '_get_export_options',
                     '_export_pack_patch', '_export_zip_patch', '_export_zip', '_export_pack',
                     '_export_project'}
ENGINE_OK = set('''as base pascal to_lower to_upper strip_edges begins_with ends_with trim_prefix
trim_suffix substr get_file get_basename get_extension get_base_dir get_unix_time_from_system
is_valid_int is_valid_float is_empty has erase append append_array push_front pop_back push_back
remove_at sort sort_custom duplicate slice has_method call_deferred get_children remove_child
queue_free add_child get_node_or_null find_child get_index move_child set_meta get_meta has_meta
get_or_env get_or_add get_setting set_setting are_advanced_options_enabled
get_version_info get_error_message get_error_line parse get_as_text store_string store_buffer
open file_exists get_file_as_bytes get_file_as_string get_file_as_bytes read_file close clear
split find get_string_from_utf8 get_open_error connect_to_host get_status poll has_response
read_response_body_chunk request query_string_from_dict delay_msec get_ticks_msec
globalize_path simplify_path dir_exists make_dir_absolute make_dir_recursive_absolute
file_exists dir_exists_absolute path_join get_base_dir remove_absolute rename absolute
rename_absolute get_md5 to_lower is_empty length max min'''.split())

def states_of(lines):
    st, inq = [], None
    for line in lines:
        st.append(inq)
        i = 0
        while i < len(line):
            if inq and i + 2 < len(line) and line[i] == line[i+1] == line[i+2] == inq:
                i += 3; inq = None; continue
            ch = line[i]
            if inq:
                if ch == chr(92):
                    i += 2; continue
                if ch == inq:
                    inq = None
            else:
                if ch == '#':
                    break
                if i + 2 < len(line) and line[i] == line[i+1] == line[i+2] and ch in '"\'':
                    inq = ch; i += 3; continue
                if ch in '"\'':
                    inq = ch
            i += 1
    return st

files = sorted(glob.glob('Addons/ttsdk.editor/*.gd'))
IDENT = re.compile(r'(?<![A-Za-z0-9_.])[A-Za-z_][A-Za-z0-9_]*')
bad = []
for f in files:
    lines = open(f, encoding='utf-8').read().split('\n')
    st = states_of(lines)
    for ln, line in enumerate(lines, 1):
        if st[ln-1] is not None:
            continue
        code = line.split('#')[0]
        for m in IDENT.finditer(code):
            name = m.group(0)
            if '_' not in name:
                continue
            if name in ENGINE_OK or name in ENGINE_CB or name in PLATFORM_VIRTUALS:
                continue
            if re.fullmatch(r'[A-Z][A-Z0-9_]*', name):
                continue
            if re.fullmatch(r'_[a-z][A-Za-z0-9]*', name):
                continue
            if re.fullmatch(r'_[A-Z][A-Za-z0-9]*', name):
                continue
            bad.append((f, ln, name))
for b in bad:
    print(b)
print('decl/ident violations:', len(bad))

STR = re.compile(r'"(?:[^"\\]|\\.)*"')
hits = {}
for f in files:
    text = open(f, encoding='utf-8').read()
    for m in STR.finditer(text):
        s = m.group(0)
        if '_' in s:
            hits.setdefault(s, []).append(f.split('/')[-1])
for s, v in sorted(hits.items()):
    print('STR', sorted(set(v)), s[:90])
print('string literals with underscore:', len(hits))
