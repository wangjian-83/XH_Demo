import re

files = ['tests/test_ai_editor.gd', 'tests/_path_editor_probe.gd',
         'tests/_ai_vocab_probe.gd', 'tests/_bt_layout_probe.gd', 'tests/_bt_wiring_probe.gd']
pat_str = re.compile(r'\.(get|set|call)\("([^"]+)"')
pat_dbg = re.compile(r'\.(debug_[A-Za-z_]+)\(')
pat_fld = re.compile(r'debug_field\("([^"]+)"\)')
for f in files:
    text = open(f, encoding='utf-8').read()
    print('###', f)
    keys = {}
    for kind, name in pat_str.findall(text):
        keys[(kind, name)] = keys.get((kind, name), 0) + 1
    for (kind, name), c in sorted(keys.items()):
        print('  %s("%s") x%d' % (kind, name, c))
    dbg = {}
    for name in pat_dbg.findall(text):
        dbg[name] = dbg.get(name, 0) + 1
    print('  debug:', ', '.join('%s x%d' % (k, v) for k, v in sorted(dbg.items())))
    fld = {}
    for name in pat_fld.findall(text):
        fld[name] = fld.get(name, 0) + 1
    print('  debug_field:', ', '.join('%s x%d' % (k, v) for k, v in sorted(fld.items())))
