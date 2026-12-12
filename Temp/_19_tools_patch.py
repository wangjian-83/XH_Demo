# -*- coding: utf-8 -*-
import io, re
p = 'Temp/_19_tools_rename.py'
s = io.open(p, encoding='utf-8').read()

# 1) Addon 路径同步（目录/文件现名）
pairs = [
 ('res://Addons/data_editor/data_schema.gd', 'res://Addons/DataEditor/DataSchema.gd'),
 ('res://Addons/data_editor/data_store.gd', 'res://Addons/DataEditor/DataStore.gd'),
 ('res://Addons/data_editor/data_validator.gd', 'res://Addons/DataEditor/DataValidator.gd'),
 ('res://Addons/data_editor/data_editor_page.gd', 'res://Addons/DataEditor/DataEditorPage.gd'),
 ('res://Addons/EventEditor/event_graph_store.gd', 'res://Addons/EventEditor/EventGraphStore.gd'),
]
art = "ART = {\n" + "".join(" %r: %r,\n" % ('"' + a + '"', '"' + b + '"') for a, b in pairs) + "}\n"
s = re.sub(r"ART = \{[^}]*\}", art, s, count=1)

# 2) 字符串键大小写后校正：纯 Pascal 词 → camel；字符串门上下文还原现方法/信号名
post = '''
def snake_of2(n): return re.sub(r'([a-z0-9])([A-Z])', r'\\1_\\2', n).lower()

def fix_key_case(txt):
    def repl(m):
        q, name = m.group(1), m.group(2)
        if not re.fullmatch(r'[A-Z][A-Za-z0-9]+', name):
            return m.group(0)
        c = name[0].lower() + name[1:]
        return q + c + q
    txt = re.sub(r'(["\\'])([A-Z][A-Za-z0-9]+)\\1', repl, txt)
    def gate(m):
        fn, q, name = m.group(1), m.group(2), m.group(3)
        key = snake_of2(name)
        if fn == 'has_method' and key in func_by_snake:
            return fn + '(' + q + func_by_snake[key] + q
        if fn in ('emit_signal',) and key in sig_by_snake:
            return fn + '(' + q + sig_by_snake[key] + q
        if fn == 'callable' and key in func_by_snake:
            return m.group(0).replace(q + name + q, q + func_by_snake[key] + q)
        return m.group(0)
    txt = re.sub(r'(has_method|emit_signal)\\(([\\'"])([A-Za-z_][A-Za-z0-9_]*)\\2', lambda m: gate(m), txt)
    return txt
'''
anchor = "def write(p, t):"
assert anchor in s
s = s.replace(anchor, post + "\n" + anchor)

old = "    for _a,_b in ART.items(): t2=t2.replace(_a,_b)"
assert old in s
s = s.replace(old, old + "\n    t2 = fix_key_case(t2)")

io.open(p, 'w', encoding='utf-8').write(s)
print('patched')
