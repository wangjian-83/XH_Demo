import io, re, os
from collections import Counter

FILES = ["audio_mgr.gd", "audio_prefs.gd", "audio_service.gd", "module.gd", "null_audio_service.gd"]
ENGINE_CB = {"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"}

def pascal(n):
    return ''.join(p[:1].upper() + p[1:] for p in n.split('_') if p)

def camel(n):
    parts = n.split('_')
    return parts[0] + ''.join(p[:1].upper() + p[1:] for p in parts[1:] if p)

# 1) 公开方法名（snake → Pascal）
methods = set()
for f in FILES:
    s = io.open('Assets/Scripts/Audio/' + f, encoding='utf-8').read()
    for m in re.finditer(r'\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', s):
        n = m.group(1)
        if '_' in n and not n.startswith('_'):
            methods.add(n)
method_map = {n: pascal(n) for n in methods}

# 2) 私有方法（_snake → _camel，保留下划线前缀表示私有？按口径方法名 Pascal，内部私有方法也 Pascal）
# 但注释与内部调用同批；先列出
private_methods = set()
for f in FILES:
    s = io.open('Assets/Scripts/Audio/' + f, encoding='utf-8').read()
    for m in re.finditer(r'\bfunc\s+(_[A-Za-z][A-Za-z0-9_]*)\s*\(', s):
        if m.group(1) not in ENGINE_CB:
            private_methods.add(m.group(1))

print("=== PUBLIC METHODS", len(method_map), "===")
for k in sorted(method_map): print("  %-30s -> %s" % (k, method_map[k]))
print("\n=== PRIVATE METHODS", len(private_methods), "===")
for k in sorted(private_methods): print("  %-30s -> %s" % (k, pascal(k)))

# 3) 收集所有 snake 标识符（成员/局部/参数/常量），分类
snake_ids = set()
for f in FILES:
    s = io.open('Assets/Scripts/Audio/' + f, encoding='utf-8').read()
    for m in re.finditer(r'\b([A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+)\b', s):
        n = m.group(1)
        if n in ENGINE_CB or n in methods or n in private_methods: continue
        snake_ids.add(n)
print("\n=== OTHER SNAKE IDS", len(snake_ids), "===")
for k in sorted(snake_ids): print("  ", k)
