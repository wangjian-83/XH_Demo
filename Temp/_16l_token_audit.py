import re

f = 'Addons/AiGraph/AiGraphPanel.gd'
lines = open(f, encoding='utf-8').read().split('\n')
inq = None
st = []
for line in lines:
    st.append(inq)
    i = 0
    while i < len(line):
        ch = line[i]
        if inq:
            if ch == chr(92):
                i += 2
                continue
            if ch == inq:
                inq = None
        else:
            if ch == '#':
                break
            if ch in '"\'':
                inq = ch
        i += 1

IDENT = re.compile(r'(?<![A-Za-z0-9_.])[A-Za-z_][A-Za-z0-9_]*')
ENGINE_CB = {'ready', 'process', 'physics_process', 'input', 'unhandled_input', 'gui_input',
             'shortcut_input', 'notification', 'init', 'static_init', 'enter_tree', 'exit_tree',
             'draw', 'to_string'}
ENGINE_OK = set('''as base pascal to_lower to_upper strip_edges begins_with ends_with trim_prefix
trim_suffix substr get_file get_basename get_extension get_base_dir get_unix_time_from_system
is_valid_int is_valid_float is_empty has erase append append_array push_front pop_back remove_at sort
sort_custom duplicate slice has_method call_deferred get_children remove_child queue_free add_child
get_node_or_null find_child get_index move_child set_meta get_meta has_meta get_titlebar_hbox
get_combined_minimum_size position_offset_changed item_selected item_activated text_changed
value_changed toggled pressed confirmed canceled close_requested tab_changed dragged resized
begin_node_move end_node_move connection_request disconnection_request delete_nodes_request
node_selected node_deselected clear_connections connect_node disconnect_node
add_valid_connection_type show_grid snapping_enabled snapping_distance
connection_lines_curvature connection_lines_thickness minimap_enabled minimap_size minimap_opacity
zoom_min zoom_max scroll_offset set_slot is_instance_valid'''.split())

found = {}
for ln, line in enumerate(lines, 1):
    if st[ln-1] is not None:
        continue
    code = line.split('#')[0]
    for m in IDENT.finditer(code):
        name = m.group(0)
        if '_' not in name:
            continue
        if name in ENGINE_OK or name in ENGINE_CB:
            continue
        if re.fullmatch(r'[A-Z][A-Z0-9_]*', name):
            continue
        if re.fullmatch(r'_[a-z][A-Za-z0-9]*', name):
            continue
        if re.fullmatch(r'_[A-Z][A-Za-z0-9]*', name):
            continue
        found.setdefault(name, []).append(ln)
for k, v in sorted(found.items()):
    print(k, v[:8], 'total', len(v))
print('remaining snake-ish identifiers:', len(found))
