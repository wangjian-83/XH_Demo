import re, os, sys, time, difflib

F = 'Addons/AiGraph/ai_graph_panel.gd'

ENGINE = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
          '_shortcut_input', '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree',
          '_draw', '_to_string'}

def camel(name):
    parts = [p for p in name.split('_') if p]
    if not parts:
        return name
    out = parts[0]
    for p in parts[1:]:
        out += p[:1].upper() + p[1:]
    return out

def pascal(name):
    parts = [p for p in name.split('_') if p]
    return ''.join(p[:1].upper() + p[1:] for p in parts if p)

def localName(name):
    c = camel(name)
    return c if c.startswith('_') else '_' + c

def paramName(name):
    if name.startswith('_'):
        return '_' + camel(name.lstrip('_'))
    return camel(name)

IDENT = re.compile(r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*(?![A-Za-z0-9_])')

def computeStates(lines):
    states = []
    inq = None
    for line in lines:
        states.append(inq)
        i = 0
        while i < len(line):
            ch = line[i]
            if inq:
                if ch == '\\':
                    i += 2; continue
                if ch == inq:
                    inq = None
            else:
                if ch == '#':
                    break
                if ch in '"\'':
                    inq = ch
            i += 1
    return states

def splitSegs(line, start_state=None):
    segs, i, n, buf = [], 0, len(line), ''
    inq = start_state
    while i < n:
        ch = line[i]
        if inq:
            s = ''; j = i
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        if ch == '#':
            if buf:
                segs.append(('code', buf)); buf = ''
            segs.append(('comment', line[i:]))
            return segs
        if ch in '"\'':
            if buf:
                segs.append(('code', buf)); buf = ''
            inq = ch; s = ch; j = i + 1
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        buf += ch; i += 1
    if buf:
        segs.append(('code', buf))
    return segs

def splitParams(s):
    parts, depth, cur = [], 0, ''
    for ch in s:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return [p.strip() for p in parts if p.strip()]

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(')

def indentLen(line):
    return len(line) - len(line.lstrip('\t '))

def parenBalance(s):
    depth = 0
    inq = None
    i = 0
    while i < len(s):
        ch = s[i]
        if inq:
            if ch == '\\':
                i += 2; continue
            if ch == inq:
                inq = None
        elif ch in '"\'':
            inq = ch
        elif ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
        i += 1
    return depth

# ---------------------------------------------------------------- 预置：字符串与结构
PRE = [
    # 控件名方案：field + 键名首字母大写（探针按这个名字找控件）
    ('"field_" + key + "_min"', '_field_control_name(key) + "Min"'),
    ('"field_" + key + "_max"', '_field_control_name(key) + "Max"'),
    ('"field_" + key + "_on"', '_field_control_name(key) + "On"'),
    ('"field_" + key + "_add"', '_field_control_name(key) + "Add"'),
    ('"field_" + key + "_x"', '_field_control_name(key) + "X"'),
    ('"field_" + key + "_y"', '_field_control_name(key) + "Y"'),
    ('"field_%s_%d_x" % [key, index]', '_field_control_name(key) + str(index) + "X"'),
    ('"field_%s_%d_y" % [key, index]', '_field_control_name(key) + str(index) + "Y"'),
    ('"field_%s_%s" % [key, kind]', '_field_control_name(key) + str(kind)'),
    ('trim_prefix("field_%s_" % field_key)', 'trim_prefix(_field_control_name(field_key))'),
    ('"field_" + key', '_field_control_name(key)'),
    ('edit.name = "field_note"', 'edit.name = "fieldNote"'),
    ('## 找当前参数区里的控件（按 field_<key> 命名）。', '## 找当前参数区里的控件（按 field + 键名首字母大写命名）。'),
    # 编辑器视图状态 / meta 键
    ('"collapsed_notes"', '"collapsedNotes"'),
    ('"card_collapsed"', '"cardCollapsed"'),
    ('"note_folded"', '"noteFolded"'),
    ('"ai_id"', '"aiId"'),
    ('"tree_id"', '"treeId"'),
    ('"display_name"', '"displayName"'),
    ('"file_path"', '"filePath"'),
    # 动态节点 / 按钮名
    ('"ai_node_%d" % index', '"aiNode%d" % index'),
    ('"fold_button"', '"foldButton"'),
    ('"card_fold_button"', '"cardFoldButton"'),
    ('"note_toggle"', '"noteToggle"'),
    ('"ai_note"', '"aiNote"'),
    # 自动生成 id
    ('"new_behavior_tree"', '"newBehaviorTree"'),
    ('.begins_with("new_")', '.begins_with("new")'),
    ('"ai_tree_%d" % int(Time.get_unix_time_from_system())', '"aiTree%d" % int(Time.get_unix_time_from_system())'),
    ('"ai_tree"', '"aiTree"'),
    ('node_type + "_1"', 'node_type + "1"'),
    ('"%s_%d" % [base, counter]', '"%s%d" % [base, counter]'),
    ('node_id = node_id + "_dup"', 'node_id = node_id + "Dup"'),
    ('"var_%d" % counter', '"var%d" % counter'),
    ('return "var_1"', 'return "var1"'),
    # 棋战英雄图 id：roleWarrior / roleTank / roleHealer
    ('"role_" + role', '"role" + str(role).to_pascal_case()'),
]

DEAD = '''	for check in ["hp_below", "hp_above", "ally_hp_below", "enemy_count_gt", "round_gt", "enemy_count_lt",
			"mp_below", "status_count_gt", "enemyTypeBoss", "has_status", "target_has_status",
			"skill_ready", "enemyTypeRanged", "enemyTypeHealer"]:
		if checks.has(check):
			return "battle"
'''

HELPER_ANCHOR = '''func _as_array(value: Variant) -> Array:
	return value if value is Array else []
'''

HELPER_ADD = HELPER_ANCHOR + '''

## 参数控件名：field + 键名首字母大写（探针按这个名字找控件）。
func _field_control_name(key: String) -> String:
	return "field" + key.substr(0, 1).to_upper() + key.substr(1)
'''

PARAM_OVERRIDE = {
    '_load_from_data': {'file_path': 'sourcePath'},
    '_write_file': {'file_path': 'targetPath'},
    '_on_delete_nodes_request': {'nodes': 'nodeNames'},
    '_fill_graph_picker': {'selected_id': 'selectedTreeId'},
}

def process(text):
    for a, b in PRE:
        if a not in text:
            raise SystemExit('PRE missing: %r' % a)
        text = text.replace(a, b)
    if DEAD not in text:
        raise SystemExit('DEAD block missing')
    text = text.replace(DEAD, '')
    if HELPER_ANCHOR not in text:
        raise SystemExit('HELPER anchor missing')
    text = text.replace(HELPER_ANCHOR, HELPER_ADD)

    lines = text.split('\n')

    # 方法表：命名函数声明（不含引擎回调）
    methods = {}
    for line in lines:
        m = FUNC_RE.match(line)
        if not m:
            continue
        name = m.group(2)
        if name in ENGINE:
            continue
        methods[name] = pascal(name)

    # 成员表：类级 var（缩进 0/1 且不在函数体内由扫描阶段判定；这里显式列）
    MEMBERS = {
        '_graph': 'graph', '_tree_picker': 'treePicker', '_tree_label': 'treeLabel',
        '_picker_kind': 'pickerKind', '_add_type_picker': 'addTypePicker',
        '_node_type_picker': 'nodeTypePicker', '_type_desc_label': 'typeDescLabel',
        '_node_picker': 'nodePicker', '_node_panel': 'nodePanel', '_node_filter': 'nodeFilter',
        '_node_list': 'nodeList', '_structure_box': 'structureBox',
        '_display_name_edit': 'displayNameEdit', '_status': 'status', '_message': 'message',
        '_kind': 'kind', '_unit': 'unit', '_dirty': 'dirty', '_tree_id': 'treeId',
        '_tree_id_auto': 'treeIdAuto', '_display_name': 'displayName', '_file_path': 'filePath',
        '_nodes': 'nodes', '_edges': 'edges', '_selected_id': 'selectedId',
        '_selected_ref': 'selectedRef', '_path_window': 'pathWindow',
        '_path_window_node_id': 'pathWindowNodeId', '_path_button': 'pathButton',
        '_tidy_button': 'tidyButton', '_bt_manual_layout': 'btManualLayout',
        '_applying_bt_layout': 'applyingBtLayout', '_bt_card_sizes': 'btCardSizes',
        '_measure_seq': 'measureSeq', '_drag_active': 'dragActive', '_drag_syncing': 'dragSyncing',
        '_last_offsets': 'lastOffsets', '_drag_multi': 'dragMulti', '_schema': 'schema',
        '_check_entries': 'checkEntries', '_business_entries': 'businessEntries',
        '_business_ids': 'businessIds', '_check_ids': 'checkIds', '_check_labels': 'checkLabels',
        '_action_entries': 'actionEntries', '_action_ids': 'actionIds', '_kind_labels': 'kindLabels',
        '_node_type_entries': 'nodeTypeEntries', '_type_labels': 'typeLabels',
        '_node_fields': 'nodeFields', '_emotion_events': 'emotionEvents',
        '_emotion_names': 'emotionNames', '_skill_tag_labels': 'skillTagLabels',
        '_bb_value_sources': 'bbValueSources', '_bb_types': 'bbTypes',
        '_system_keys': 'systemKeys', '_known_key_names': 'knownKeyNames',
        '_data_cache': 'dataCache', '_tree_meta': 'treeMeta', '_tree_meta_dir': 'treeMetaDir',
        '_blackboard': 'blackboard', '_params_box': 'paramsBox',
        '_bt_action_picker': 'btActionPicker', '_when_picker': 'whenPicker',
        '_graph_picker': 'graphPicker', '_structured_syncing': 'structuredSyncing',
        '_new_button': 'newButton', '_confirm_open_graph': 'confirmOpenGraph',
        '_name_to_id': 'nameToId', '_id_to_name': 'idToName', '_type_values': 'typeValues',
        '_add_type_values': 'addTypeValues', '_import_issues': 'importIssues',
        '_layout_row': 'layoutRow', '_suppress_picker': 'suppressPicker', 'ai_dir': 'aiDir',
        '_split': 'split', '_split_ratio': 'splitRatio', '_unit_picker': 'unitPicker',
        '_usage_label': 'usageLabel', '_unit_types': 'unitTypes', '_unit_labels': 'unitLabels',
        '_common_action_fields': 'commonActionFields', '_form_action_ids': 'formActionIds',
        '_form_check_ids': 'formCheckIds', '_cond_active': 'condActive',
        '_cond_owner': 'condOwner', '_cond_node_type': 'condNodeType',
        '_cond_root': 'condRoot', '_cond_path': 'condPath', '_cond_writer': 'condWriter',
        '_cond_entry_index': 'condEntryIndex', '_tabs': 'tabs', '_graph_page': 'graphPage',
        '_bb_page': 'bbPage', '_bb_list': 'bbList', '_bb_dialog': 'bbDialog',
        '_bb_pending_key': 'bbPendingKey', '_bb_name_edit': 'bbNameEdit',
        '_bb_type_picker': 'bbTypePicker', '_bb_default_box': 'bbDefaultBox',
        '_bb_edit_index': 'bbEditIndex', '_emotion_panel': 'emotionPanel',
        '_settings_panel': 'settingsPanel',
    }
    globalMap = {}
    globalMap.update(MEMBERS)
    globalMap.update(methods)

    def applyLookup(segText, lookup):
        def rep(m):
            name = m.group(0)
            pre = segText[:m.start()].rstrip()
            if pre.endswith('.'):
                return globalMap.get(name, name)
            return lookup(name)
        return IDENT.sub(rep, segText)

    def renderLine(line, lookup, start_state=None):
        out = []
        for kind, seg in splitSegs(line, start_state):
            out.append(seg if kind == 'string' else applyLookup(seg, lookup))
        return ''.join(out)

    states = computeStates(lines)
    result = []
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        if states[i] is not None:
            result.append(renderLine(line, lambda x: globalMap.get(x, x), states[i]))
            i += 1
            continue
        m = FUNC_RE.match(line)
        if not m:
            result.append(renderLine(line, lambda x: globalMap.get(x, x), states[i]))
            i += 1
            continue
        fIndent = indentLen(line)
        fname = m.group(2)
        # 多行签名：累加直到括号配平
        sig_lines = [line]
        k = i
        while parenBalance('\n'.join(sig_lines)) > 0 and k + 1 < n:
            k += 1
            sig_lines.append(lines[k])
        sig_text = '\n'.join(sig_lines)
        # 取参数括号内文本
        pstart = sig_text.find('(')
        depth = 0
        pend = -1
        for idx in range(pstart, len(sig_text)):
            ch = sig_text[idx]
            if ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
                if depth == 0:
                    pend = idx
                    break
        params = []
        if pstart >= 0 and pend > pstart:
            for p in splitParams(sig_text[pstart+1:pend]):
                pm = re.match(r'([A-Za-z_]\w*)', p)
                if pm:
                    params.append(pm.group(1))
        j = k + 1
        while j < n:
            if lines[j].strip() == '':
                j += 1; continue
            if states[j] is None and indentLen(lines[j]) <= fIndent:
                break
            j += 1
        body = lines[i:j]
        over = PARAM_OVERRIDE.get(fname, {})
        localsMap = {}
        paramsMap = {}
        for p in params:
            paramsMap[p] = over.get(p, paramName(p))
        for off in range(len(sig_lines), len(body)):
            bl = body[off]
            if states[i + off] is not None:
                continue
            ml = re.match(r'^\s*var\s+([A-Za-z_]\w*)', bl)
            if ml:
                nm = ml.group(1)
                if nm not in params and nm not in localsMap:
                    localsMap[nm] = localName(nm)
            mf = re.match(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b', bl)
            if mf:
                nm = mf.group(1)
                if nm not in params and nm not in localsMap:
                    localsMap[nm] = localName(nm)
        def lookup(x, lm=localsMap, pm=paramsMap):
            if x in lm:
                return lm[x]
            if x in pm:
                return pm[x]
            return globalMap.get(x, x)
        for off in range(len(body)):
            result.append(renderLine(body[off], lookup, states[i + off]))
        i = j

    out = '\n'.join(result)
    # 行内 lambda 参数（闭包签名里的蛇形参数）
    out = out.replace('value_now', 'valueNow').replace('text_now', 'textNow').replace('new_cond', 'newCond')
    return out

def writeRetry(path, content):
    for _ in range(6):
        try:
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(content)
            return
        except OSError:
            time.sleep(0.4)
    raise OSError(path)

def main():
    apply = '--apply' in sys.argv
    orig = open(F, encoding='utf-8').read()
    os.makedirs('Temp/_16l_orig', exist_ok=True)
    open('Temp/_16l_orig/ai_graph_panel.gd', 'w', encoding='utf-8', newline='').write(orig)
    new = process(orig)
    diff = list(difflib.unified_diff(orig.split('\n'), new.split('\n'), 'orig', 'new', lineterm='', n=1))
    open('Temp/_16l_diff.txt', 'w', encoding='utf-8').write('\n'.join(diff))
    print('diff lines:', len(diff))
    if apply:
        writeRetry(F, new)
        print('written')

main()
