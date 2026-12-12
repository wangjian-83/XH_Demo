import re, glob, os, sys, time

FILES = ['tools/Backup20261112NpcMarkers/InteractionService.gd', 'tools/Backup20261112NpcMarkers/NpcTalkProvider.gd', 'tools/Backup20261112NpcMarkers/NullQuestService.gd', 'tools/Backup20261112NpcMarkers/QuestMgr.gd', 'tools/Backup20261112NpcMarkers/QuestService.gd', 'tools/Backup20261112NpcMarkers/WorldView.gd']

def snake(name):
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', name).lower()

# 引擎 API/属性（保持原样）
ENGINE = set('''add_child add_theme_color_override add_theme_constant_override add_theme_font_size_override
affine_inverse append_hint begins_with button_index create_from_data create_from_image create_timer
create_tween distance_to emit_signal fill_from fill_to fit_texture flip_h frame_post_draw get_basename
get_children get_datetime_string_from_unix_time get_file get_global_transform_with_canvas get_height
get_image get_instance_id get_local_mouse_position get_meta get_modified_time get_node get_node_or_null
get_parent get_pixel get_process_delta_time get_shader_parameter get_texture get_ticks_msec get_ticks_usec
get_tree get_vector get_viewport get_width globalize_path gui_get_focus_owner gui_input has_meta
has_method has_point has_signal is_compressed is_connected is_debug_build is_empty is_equal_approx
is_instance_valid is_valid is_valid_int is_visible_in_tree mouse_filter pivot_offset process_frame
push_error push_warning queue_free randi_range remove_absolute remove_child render_target_update_mode
save_png set_anchors_and_offsets_preset set_color set_meta set_pixel set_point_weight_scale
set_shader_parameter sort_custom stretch_mode strip_edges to_byte_array to_lower tooltip_text
transparent_bg trim_prefix tween_callback tween_method tween_property z_index call_deferred
connect disconnect get_keycode_string has_action get_name get_extension get_open_error get_path get_class get_singleton get_version_info get_user_data_dir get_scene_file_path set_deferred get_owner get_child_count get_child get_index'''.split())

methods, signals, members = {}, {}, {}
for p in glob.glob('Assets/Scripts/**/*.gd', recursive=True) + glob.glob('Addons/**/*.gd', recursive=True):
    q = p.replace(os.sep, '/')
    if q.startswith('Addons/ttsdk/') or q.startswith('Addons/ttsdk.editor/'):
        continue
    try:
        txt = open(p, encoding='utf-8', errors='ignore').read()
    except Exception:
        continue
    for m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', txt, re.M):
        n = m.group(1)
        if n.startswith('_'):
            continue
        methods.setdefault(snake(n), n)
    for m in re.finditer(r'^\s*signal\s+([A-Za-z_]\w*)', txt, re.M):
        signals.setdefault(snake(m.group(1)), m.group(1))
    for m in re.finditer(r'^\s*(?:@onready\s+|@export\s+|@export_range\([^)]*\)\s+)?var\s+([A-Za-z_]\w*)', txt, re.M):
        n = m.group(1)
        if n.startswith('_'):
            continue
        members.setdefault(snake(n), n)

DOT = re.compile(r'\.([a-z][a-z0-9]*_[a-z0-9_]+)\b')

def repl_dot(text):
    def rep(m):
        n = m.group(1)
        if n in ENGINE:
            return m.group(0)
        tail = text[m.end():m.end()+1]
        if n in signals:
            return '.' + signals[n]
        if n in methods:
            return '.' + methods[n]
        if n in members:
            return '.' + members[n]
        # 未登记的旧接口：方法→Pascal，属性→camel
        parts = [p for p in n.split('_') if p]
        cam = parts[0] + ''.join((p[:1].upper() + p[1:]) for p in parts[1:])
        if tail == '(':
            return '.' + cam[:1].upper() + cam[1:]
        return '.' + cam
    return DOT.sub(rep, text)

for f in FILES:
    t = open(f, encoding='utf-8').read()
    new = repl_dot(t)
    if '--apply' in sys.argv:
        for _ in range(6):
            try:
                open(f, 'w', encoding='utf-8', newline='').write(new); break
            except OSError:
                time.sleep(0.4)
    print(f, 'changed' if new != t else 'unchanged')
