# -*- coding: utf-8 -*-
import io, os, re
BS = chr(92)
src = io.open('Temp/_19_tools_rename.py', encoding='utf-8').read().split("apply = '--apply'")[0]
ns = {}
exec(compile(src, 't', 'exec'), ns)
files = []
for f in ns['FILES']:
    n = ns['new_stem'](os.path.basename(f)[:-3])
    files.append(os.path.join(os.path.dirname(f), n + '.gd').replace(BS, '/'))

ENGINE_CB = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input','_shortcut_input',
'_unhandled_key_input','_input_event','_notification','_init','_static_init','_enter_tree','_exit_tree',
'_draw','_to_string','_get','_set','_get_property_list','_validate_property','_get_configuration_warnings','_initialize','_finalize'}
probs = []
for p in files:
    if not os.path.exists(p):
        probs.append((p, 0, 'missing', '')); continue
    lines = io.open(p, encoding='utf-8').read().split('\n')
    spans = []
    for i, line in enumerate(lines):
        m = re.match(r'^([ \t]*)(?:static\s+)?func\s+([A-Za-z_]\w*)', line)
        if m:
            d = len(m.group(1)); j = i + 1
            while j < len(lines) and (lines[j].strip() == '' or len(lines[j]) - len(lines[j].lstrip(' \t')) > d):
                j += 1
            spans.append((d, i, j))
    def in_f(i):
        return any(a < i < b for _, a, b in spans)
    for i, line in enumerate(lines):
        m = re.match(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', line)
        if m and m.group(1) not in ENGINE_CB and ('_' in m.group(1) or m.group(1).startswith('_')):
            probs.append((p, i + 1, 'method', m.group(1)))
        m = re.match(r'^\s*class\s+([A-Za-z_]\w*)', line)
        if m and not re.fullmatch(r'[A-Z][A-Za-z0-9]*', m.group(1)):
            probs.append((p, i + 1, 'class', m.group(1)))
        m = re.match(r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)', line)
        if m and not in_f(i):
            n2 = m.group(1)
            if not (re.fullmatch(r'[A-Z][A-Za-z0-9]*', n2) or re.fullmatch(r'[a-z][A-Za-z0-9]*', n2)):
                probs.append((p, i + 1, 'field', n2))
        m = re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', line)
        if m and in_f(i) and not re.fullmatch(r'_[a-z][A-Za-z0-9]*', m.group(1)):
            probs.append((p, i + 1, 'local', m.group(1)))
    for f_ind, a, b in spans:
        sig = lines[a]; k = a
        while sig.count('(') - sig.count(')') > 0 and k + 1 < b:
            k += 1; sig += lines[k]
        ps, pe = sig.find('('), sig.rfind(')')
        if ps >= 0 and pe > ps:
            body = '\n'.join(lines[k + 1:b])
            for pp in sig[ps + 1:pe].split(','):
                pm = re.match(r'\s*([A-Za-z_]\w*)', pp)
                if not pm:
                    continue
                pn = pm.group(1)
                used = re.search(r'\b' + re.escape(pn) + r'\b', body) is not None
                if used and (pn.startswith('_') or '_' in pn):
                    probs.append((p, a + 1, 'param-used', pn))
                if (not used) and not pn.startswith('_') and '_' in pn:
                    probs.append((p, a + 1, 'param-unused', pn))
print('problems:', len(probs))
for x in probs[:30]:
    print(x)
io.open('Temp/_19_filelist.txt', 'w', encoding='utf-8').write('\n'.join(files))
print('filelist saved', len(files))
