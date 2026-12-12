import re, time

def edit(path, subs, word_subs=None):
    t = open(path, encoding='utf-8').read()
    for a, b in subs:
        if a not in t:
            print('MISS', path, repr(a))
            continue
        t = t.replace(a, b)
    if word_subs:
        for a, b in word_subs:
            t = re.sub(r'(?<![A-Za-z0-9_])' + re.escape(a) + r'(?![A-Za-z0-9_])', b, t)
    for _ in range(6):
        try:
            open(path, 'w', encoding='utf-8', newline='').write(t)
            return
        except OSError:
            time.sleep(0.4)

edit('Addons/AiGraph/Plugin.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
])

METHODS = {
    '_add_cond_child': 'AddCondChild', '_change_cond_leaf_check': 'ChangeCondLeafCheck',
    '_change_cond_mode': 'ChangeCondMode', '_collect_bb_keys': 'CollectBbKeys',
    '_fill_node_picker_list': 'FillNodePickerList', '_left_value_entries': 'LeftValueEntries',
    '_load_node_into_sidebar': 'LoadNodeIntoSidebar', '_node_summary': 'NodeSummary',
    '_on_bb_dialog_confirmed': 'OnBbDialogConfirmed', '_on_bt_action_changed': 'OnBtActionChanged',
    '_on_graph_begin_move': 'OnGraphBeginMove', '_on_graph_end_move': 'OnGraphEndMove',
    '_on_left_value_changed': 'OnLeftValueChanged', '_on_new_bt': 'OnNewBt',
    '_on_open_path_preset': 'OnOpenPathPreset', '_on_path_preset_applied': 'OnPathPresetApplied',
    '_on_tidy_layout': 'OnTidyLayout', '_on_toggle_card_collapse': 'OnToggleCardCollapse',
    '_on_toggle_collapse': 'OnToggleCollapse', '_on_when_changed': 'OnWhenChanged',
    '_open_bb_dialog': 'OpenBbDialog', '_open_node_picker': 'OpenNodePicker',
    '_open_path': 'OpenPath', '_parent_of': 'ParentOf', '_rebuild_graph': 'RebuildGraph',
    '_refresh_blackboard_page': 'RefreshBlackboardPage', '_refresh_tree_picker': 'RefreshTreePicker',
    '_set_node_note': 'SetNodeNote', '_tree_options': 'TreeOptions', '_type_label': 'TypeLabel',
    '_write_file': 'WriteFile', '_export_bt': 'ExportBt', '_is_path_action_node': 'IsPathActionNode',
    '_on_node_type_changed': 'OnNodeTypeChanged',
    'debug_state': 'DebugState', 'debug_node_ids': 'DebugNodeIds', 'debug_edges': 'DebugEdges',
    'debug_issues': 'DebugIssues', 'debug_validate': 'DebugValidate', 'debug_export': 'DebugExport',
    'debug_add_node': 'DebugAddNode', 'debug_connect': 'DebugConnect', 'debug_checks': 'DebugChecks',
    'debug_all_checks': 'DebugAllChecks', 'debug_actions': 'DebugActions',
    'debug_all_actions': 'DebugAllActions', 'debug_all_state_actions': 'DebugAllStateActions',
    'debug_set_unit': 'DebugSetUnit', 'debug_types': 'DebugTypes',
    'debug_kind_label': 'DebugKindLabel', 'debug_check_label': 'DebugCheckLabel',
    'debug_blackboard': 'DebugBlackboard', 'debug_blackboard_vars': 'DebugBlackboardVars',
    'debug_blackboard_set': 'DebugBlackboardSet', 'debug_blackboard_add': 'DebugBlackboardAdd',
    'debug_field': 'DebugField', 'debug_write_field': 'DebugWriteField',
}

MEMBER_KEYS = {
    '_add_type_picker': 'addTypePicker', '_add_type_values': 'addTypeValues',
    '_bb_key_edit': 'bbKeyEdit', '_bb_list': 'bbList', '_bb_name_edit': 'bbNameEdit',
    '_bt_action_picker': 'btActionPicker', '_bt_card_sizes': 'btCardSizes',
    '_bt_manual_layout': 'btManualLayout', '_display_name_edit': 'displayNameEdit',
    '_edges': 'edges', '_graph': 'graph', '_graph_picker': 'graphPicker',
    '_id_to_name': 'idToName', '_node_filter': 'nodeFilter', '_node_list': 'nodeList',
    '_node_panel': 'nodePanel', '_nodes': 'nodes', '_path_button': 'pathButton',
    '_path_window': 'pathWindow', '_split': 'split', '_tree_picker': 'treePicker',
    '_type_desc_label': 'typeDescLabel', '_type_labels': 'typeLabels',
    '_type_values': 'typeValues', '_usage_label': 'usageLabel', '_when_picker': 'whenPicker',
    '_selected_id': 'selectedId', '_kind': 'kind', '_node_type_picker': 'nodeTypePicker',
}

def panel_probe_edits(path, extra_methods=None, extra_keys=None):
    subs = []
    methods = dict(METHODS)
    if extra_methods:
        methods.update(extra_methods)
    keys = dict(MEMBER_KEYS)
    if extra_keys:
        keys.update(extra_keys)
    # call("_x") 形式与 get/set("_x") 形式
    for old in sorted(methods, key=len, reverse=True):
        subs.append(('call("%s")' % old, 'call("%s")' % methods[old]))
        subs.append(('call("%s",' % old, 'call("%s",' % methods[old]))
    for old in sorted(keys, key=len, reverse=True):
        for fn in ('get', 'set'):
            subs.append(('%s("%s")' % (fn, old), '%s("%s")' % (fn, keys[old])))
    word = [(o, n) for o, n in methods.items()]
    edit(path, subs, word)

edit('tests/test_ai_editor.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
])
panel_probe_edits('tests/test_ai_editor.gd')

edit('tests/_path_editor_probe.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
])
panel_probe_edits('tests/_path_editor_probe.gd')

edit('tests/_bt_layout_probe.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
])
panel_probe_edits('tests/_bt_layout_probe.gd')

edit('tests/_bt_wiring_probe.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
])
panel_probe_edits('tests/_bt_wiring_probe.gd')

edit('tests/_ai_vocab_probe.gd', [
    ('res://Addons/AiGraph/ai_graph_panel.gd', 'res://Addons/AiGraph/AiGraphPanel.gd'),
    ('面板脚本可读（ai_graph_panel.gd）', '面板脚本可读（AiGraphPanel.gd）'),
])

print('sync done')
