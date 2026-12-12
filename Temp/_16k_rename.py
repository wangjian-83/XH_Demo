import re, os, sys, time, difflib

F1 = 'Addons/AiGraph/path_preset_window.gd'
F2 = 'Addons/AiGraph/emotion_tuning_panel.gd'

def camel(name):
    parts = [p for p in name.split('_') if p]
    if not parts:
        return name
    out = parts[0]
    for p in parts[1:]:
        out += p[:1].upper() + p[1:]
    return out

def localName(name):
    c = camel(name)
    return c if c.startswith('_') else '_' + c

def paramName(name):
    if name.startswith('_'):
        return '_' + camel(name.lstrip('_'))
    return camel(name)

IDENT = re.compile(r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*(?![A-Za-z0-9_])')

def splitSegs(line):
    segs = []
    i, n, buf = 0, len(line), ''
    while i < n:
        ch = line[i]
        if ch == '#':
            if buf:
                segs.append(('code', buf)); buf = ''
            segs.append(('comment', line[i:]))
            return segs
        if ch in '"\'':
            if buf:
                segs.append(('code', buf)); buf = ''
            q = ch; j = i + 1; s = ch
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == q:
                    j += 1; break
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

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\((.*)\)')

def indentLen(line):
    return len(line) - len(line.lstrip('\t '))

def processFile(path, members, methods, signals, consts, funcParamOverride=None, preStrings=None):
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()
    if preStrings:
        for a, b in preStrings:
            assert a in text, (path, a)
            text = text.replace(a, b)
    lines = text.split('\n')
    globalMap = {}
    globalMap.update(members)
    globalMap.update(methods)
    globalMap.update(signals)
    globalMap.update(consts)
    funcParamOverride = funcParamOverride or {}

    def applyLookup(segText, lookup):
        def rep(m):
            name = m.group(0)
            pre = segText[:m.start()].rstrip()
            dotted = pre.endswith('.')
            if dotted:
                return globalMap.get(name, name)
            return lookup(name)
        return IDENT.sub(rep, segText)

    def renderLine(line, lookup):
        out = []
        for kind, seg in splitSegs(line):
            if kind == 'string':
                out.append(seg)
            else:
                out.append(applyLookup(seg, lookup))
        return ''.join(out)

    result = []
    i = 0
    n = len(lines)
    while i < n:
        line = lines[i]
        m = FUNC_RE.match(line)
        if not m:
            result.append(renderLine(line, lambda x: globalMap.get(x, x)))
            i += 1
            continue
        fIndent = indentLen(line)
        fname = m.group(2)
        params = []
        for p in splitParams(m.group(3)):
            pm = re.match(r'([A-Za-z_]\w*)', p)
            if pm:
                params.append(pm.group(1))
        j = i + 1
        while j < n:
            l2 = lines[j]
            if l2.strip() == '':
                j += 1; continue
            if indentLen(l2) <= fIndent:
                break
            j += 1
        body = lines[i:j]
        over = funcParamOverride.get(fname, {})
        localsMap = {}
        paramsMap = {}
        for p in params:
            paramsMap[p] = over.get(p, paramName(p))
        for bl in body[1:]:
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
        result.extend(renderLine(bl, lookup) for bl in body)
        i = j
    return '\n'.join(result)

F1_MEMBERS = {
    '_canvas': 'canvas', '_route_picker': 'routePicker', '_record_picker': 'recordPicker',
    '_view_w': 'viewW', '_view_h': 'viewH', '_zoom_box': 'zoomBox', '_margin_box': 'marginBox',
    '_smooth_box': 'smoothBox', '_point_x': 'pointX', '_point_y': 'pointY', '_seg_kind': 'segKind',
    '_seg_bend': 'segBend', '_seg_bend_label': 'segBendLabel', '_hint': 'hint', '_status': 'status',
    '_routes': 'routes', '_pick': 'pick', '_view_px': 'viewPx', '_zoom': 'zoom', '_margin': 'margin',
    '_current': 'current', '_records': 'records', '_record': 'record', '_syncing': 'syncing',
    '_drag': 'drag', 'view_px': 'viewPx', 'selected_point': 'selectedPoint', 'selected_seg': 'selectedSeg',
}
F1_METHODS = {
    'open_for': 'OpenFor', '_path_action': 'PathAction', '_records_of': 'RecordsOf',
    '_normalize_record': 'NormalizeRecord', '_normalize_route': 'NormalizeRoute',
    '_build_ui': 'BuildUi', '_label': 'MakeLabel', '_button': 'MakeButton', '_spin': 'MakeSpin',
    '_sync_controls': 'SyncControls', '_current_route': 'CurrentRoute', '_load_current': 'LoadCurrent',
    '_store_from_canvas': 'StoreFromCanvas', '_sync_record_picker': 'SyncRecordPicker',
    '_store_record': 'StoreRecord', '_load_record': 'LoadRecord',
    '_on_record_selected': 'OnRecordSelected', '_on_add_record': 'OnAddRecord',
    '_on_remove_record': 'OnRemoveRecord', '_blank_record': 'BlankRecord', '_record_name': 'RecordName',
    '_next_record_name': 'NextRecordName', '_on_route_selected': 'OnRouteSelected',
    '_on_add_route': 'OnAddRoute', '_on_remove_route': 'OnRemoveRoute', '_on_view_changed': 'OnViewChanged',
    '_on_smooth_changed': 'OnSmoothChanged', '_on_smooth_pressed': 'OnSmoothPressed',
    '_on_canvas_changed': 'OnCanvasChanged', '_refresh_side': 'RefreshSide', '_on_point_moved': 'OnPointMoved',
    '_on_delete_point': 'OnDeletePoint', '_on_seg_kind': 'OnSegKind', '_on_seg_bend': 'OnSegBend',
    '_on_apply': 'OnApply', '_set_status': 'SetStatus', '_vec2_of': 'Vec2Of',
    'load_route': 'LoadRoute', '_view_world': 'ViewWorld', '_scale': 'Scale', '_center': 'Center',
    'world_to_canvas': 'WorldToCanvas', 'canvas_to_world': 'CanvasToWorld',
    '_draw_grid': 'DrawGrid', '_draw_view_box': 'DrawViewBox', '_draw_path': 'DrawPath',
    '_draw_points': 'DrawPoints', '_add_point_at': 'AddPointAt', '_pick_at': 'PickAt',
    'delete_selected_point': 'DeleteSelectedPoint',
}
F1_SIGNALS = {'applied': 'Applied', 'changed': 'Changed', 'selection_changed': 'SelectionChanged'}

F2_MEMBERS = {
    'data_path': 'dataPath', '_rules': 'rules', '_model': 'model', '_channel_names': 'channelNames',
    '_history': 'history', '_personality': 'personality', '_status': 'status',
    '_current_label': 'currentLabel', '_event_picker': 'eventPicker',
    '_personality_picker': 'personalityPicker', '_speed_spin': 'speedSpin', '_curve': 'curve',
    '_legend': 'legend', '_fields_box': 'fieldsBox', '_scalar_spins': 'scalarSpins',
    '_threshold_spins': 'thresholdSpins', '_event_rows': 'eventRows', '_event_spins': 'eventSpins',
    '_personality_rows': 'personalityRows', '_personality_spins': 'personalitySpins',
}
F2_METHODS = {
    '_build_ui': 'BuildUi', '_on_reload': 'OnReload', '_on_save': 'OnSave',
    '_on_reset_pressed': 'OnResetPressed', '_on_inject_pressed': 'OnInjectPressed',
    '_on_personality_selected': 'OnPersonalitySelected', 'debug_load': 'DebugLoad',
    'debug_load_dict': 'DebugLoadDict', 'debug_save': 'DebugSave', '_load_rules': 'LoadRules',
    '_attach_model': 'AttachModel', '_load_status_text': 'LoadStatusText',
    '_tick_simulation': 'TickSimulation', '_apply_event': 'ApplyEvent', '_record_snapshot': 'RecordSnapshot',
    '_update_current_label': 'UpdateCurrentLabel', '_rebuild_all': 'RebuildAll',
    '_fill_pickers': 'FillPickers', '_rebuild_legend': 'RebuildLegend', '_build_fields': 'BuildFields',
    '_build_dict_section': 'BuildDictSection', '_build_scalar_row': 'BuildScalarRow',
    '_build_array_row': 'BuildArrayRow', '_make_scalar_spin': 'MakeScalarSpin',
    '_on_field_value_changed': 'OnFieldValueChanged', '_make_button': 'MakeButton',
    '_make_plain_label': 'MakePlainLabel', '_make_name_label': 'MakeNameLabel',
    '_make_dim_label': 'MakeDimLabel', '_set_status': 'SetStatus', '_label_for': 'LabelFor',
    '_translated': 'Translated', '_section_label': 'SectionLabel', '_dict_of': 'DictOf',
    '_selected_key': 'SelectedKey', '_pick_selection': 'PickSelection', '_channel_colors': 'ChannelColors',
    '_count_nested': 'CountNested', '_clear_children': 'ClearChildren', '_normalize_path': 'NormalizePath',
    'debug_state': 'DebugState', 'debug_values': 'DebugValues', 'debug_inject': 'DebugInject',
    'debug_tick': 'DebugTick', 'debug_reset': 'DebugReset', 'debug_set_personality': 'DebugSetPersonality',
    'debug_set_threshold': 'DebugSetThreshold', 'debug_set_decay': 'DebugSetDecay',
    'debug_set_event_impulse': 'DebugSetEventImpulse', '_set_spin_value': 'SetSpinValue',
    '_value_y': 'ValueY',
}
F2_CONSTS = {'EmotionModel': 'EMOTION_MODEL'}
F2_PARAM_OVERRIDE = {
    '_load_rules': {'rules': 'rulesData'},
    'debug_load_dict': {'rules': 'rulesData'},
    'debug_set_personality': {'personality': 'personalityKey'},
}
F2_PRE_STRINGS = [
    ('_model.clear()', '_model.Clear()'),
    ('# 不走 setup()：', '# 不走 Setup()：'),
    ('下一次 current() 立刻看到新值', '下一次 Current() 立刻看到新值'),
    ('"data_path":', '"dataPath":'),
    ('"scalar_count":', '"scalarCount":'),
    ('"threshold_count":', '"thresholdCount":'),
    ('"event_count":', '"eventCount":'),
    ('"event_field_count":', '"eventFieldCount":'),
    ('"personality_count":', '"personalityCount":'),
    ('"personality_field_count":', '"personalityFieldCount":'),
    ('"current_emotion":', '"currentEmotion":'),
    ('"panel_probe"', '"panelProbe"'),
]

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
    os.makedirs('Temp/_16k_orig', exist_ok=True)
    for path, members, methods, signals, consts, pov, pre in (
        (F1, F1_MEMBERS, F1_METHODS, F1_SIGNALS, {}, None, None),
        (F2, F2_MEMBERS, F2_METHODS, {}, F2_CONSTS, F2_PARAM_OVERRIDE, F2_PRE_STRINGS),
    ):
        with open(path, 'r', encoding='utf-8') as f:
            orig = f.read()
        base = os.path.basename(path)
        with open('Temp/_16k_orig/' + base, 'w', encoding='utf-8', newline='') as f:
            f.write(orig)
        new = processFile(path, members, methods, signals, consts, pov, pre)
        diff = list(difflib.unified_diff(orig.split('\n'), new.split('\n'), 'orig/' + base, 'new/' + base, lineterm='', n=1))
        with open('Temp/_16k_diff_' + base + '.txt', 'w', encoding='utf-8') as f:
            f.write('\n'.join(diff))
        print(base, 'diff lines:', len(diff))
        if apply:
            writeRetry(path, new)
            print('written', path)

main()
