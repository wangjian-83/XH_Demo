import re, io

BS = chr(92)
files = [
 "Assets/Scripts/Adventure/Module.gd",
 "Assets/Scripts/Adventure/AdventureMgr.gd",
 "Assets/Scripts/Adventure/AdventureModelDefine.gd",
 "Assets/Scripts/Adventure/AdventureService.gd",
 "Assets/Scripts/Adventure/NullAdventureService.gd",
 "Assets/Scripts/Adventure/RunSnapshot.gd",
 "Assets/Scripts/Adventure/WorldSnapshot.gd",
 "Assets/Scripts/Adventure/sim/WorldSimCodec.gd",
 "Assets/Scripts/Adventure/WorldHosts.gd",
 "Assets/Scripts/Adventure/WorldView.gd",
 "Assets/Scripts/Adventure/WorldLoader.gd",
 "Assets/Scripts/Adventure/WorldLogic.gd",
 "Assets/Scripts/Adventure/WorldInput.gd",
 "Assets/Scripts/Adventure/WorldInputView.gd",
 "Assets/Scripts/Adventure/WorldHeroView.gd",
 "Assets/Scripts/Adventure/WorldHudBridge.gd",
 "Assets/Scripts/Adventure/WorldEnvBridge.gd",
 "Assets/Scripts/Adventure/WorldEventRuntime.gd",
 "Assets/Scripts/Adventure/MapDocument.gd",
 "Assets/Scripts/Adventure/MapGenerator.gd",
 "Assets/Scripts/Adventure/MapGenJob.gd",
 "Assets/Scripts/Adventure/InteractShapes.gd",
]
ENGINE_CB = {
 "_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
 "_notification","_init","_static_init","_enter_tree","_exit_tree","_draw",
 "_to_string","_get","_set","_get_property_list","_validate_property",
 "_get_configuration_warnings","_shortcut_input","_unhandled_key_input",
 "_input_event","_property_get_revert","_property_can_revert",
}
TYPE_WORDS = {"Vector2","Vector2i","Vector3","Dictionary","Array","String","int","float","bool",
 "Callable","Variant","Node","Node2D","Control","ColorRect","Rect2","Rect2i","PackedByteArray",
 "PackedInt32Array","AStarGrid2D","RandomNumberGenerator","Object","Texture2D","Image",
 "ImageTexture","StringName","SceneTree","Resource","RefCounted","TextureRect","Label","Button"}

def snake(name):
    return '_' in name.strip('_')
def is_pascal(n): return bool(re.match(r'^[A-Z][A-Za-z0-9]*$', n))
def is_camel(n): return bool(re.match(r'^[a-z][A-Za-z0-9]*$', n))
def is_upper(n): return bool(re.match(r'^[A-Z][A-Z0-9_]*$', n))

viol = []
dotrefs = []
strings = []

for f in files:
    base = f.split("/")[-1]
    raw = io.open(f, encoding="utf-8").read()
    lines = raw.split("\n")
    code_lines = []
    triple = None
    for line in lines:
        out = []
        i, n = 0, len(line)
        while i < n:
            if triple:
                if line.startswith(triple, i):
                    triple = None; i += 3
                else:
                    i += 1
                continue
            if line.startswith('"""', i):
                triple = '"""'; i += 3; continue
            c = line[i]
            if c == '#':
                break
            if c == '"' or c == "'":
                q = c; j = i+1; buf=[]
                while j < n:
                    if line[j] == BS and j+1 < n:
                        buf.append(line[j:j+2]); j += 2; continue
                    if line[j] == q: break
                    buf.append(line[j]); j += 1
                strings.append((base, len(code_lines)+1, ''.join(buf), line.strip()[:120]))
                out.append('S'); i = j+1; continue
            out.append(c); i += 1
        code_lines.append(''.join(out))
    code = "\n".join(code_lines)
    def ln_of(pos): return code.count("\n", 0, pos)+1
    # func
    for m in re.finditer(r'\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(', code):
        name = m.group(1); line = ln_of(m.start())
        if name not in ENGINE_CB and not is_pascal(name):
            viol.append((base, line, "func_name", name, lines[line-1].strip()[:100]))
    # params
    for m in re.finditer(r'\bfunc\s*[A-Za-z_][A-Za-z0-9_]*\s*\(', code):
        start = m.end()-1; depth=0; i=start; n=len(code)
        while i<n:
            if code[i]=='(': depth+=1
            elif code[i]==')':
                depth-=1
                if depth==0: break
            i+=1
        sig = code[start+1:i]
        line = ln_of(m.start())
        body = code[i:]
        for part in sig.split(','):
            part = part.strip()
            if not part: continue
            pm = re.match(r'([A-Za-z_][A-Za-z0-9_]*)', part)
            if not pm: continue
            pname = pm.group(1)
            if pname in TYPE_WORDS: continue
            used = len(re.findall(r'\b'+re.escape(pname)+r'\b', body)) > 0
            if pname.startswith('_'):
                if used:
                    viol.append((base, line, "param_used_with_underscore", pname, part[:80]))
            else:
                if not used:
                    viol.append((base, line, "param_unused_no_underscore", pname, part[:80]))
                if snake(pname):
                    viol.append((base, line, "param_snake", pname, part[:80]))
    # vars
    for m in re.finditer(r'(?m)^([ \t]*)(?:@[A-Za-z_]+(?:\([^)]*\))?\s*)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)', code):
        indent = len(m.group(1).expandtabs(4)); name = m.group(2); line = ln_of(m.start())
        if indent == 0:
            if name.startswith('_'):
                viol.append((base, line, "member_underscore", name, lines[line-1].strip()[:100]))
            elif snake(name):
                viol.append((base, line, "member_snake", name, lines[line-1].strip()[:100]))
        else:
            if not name.startswith('_'):
                viol.append((base, line, "local_noprefix", name, lines[line-1].strip()[:100]))
            elif snake(name):
                viol.append((base, line, "local_snake", name, lines[line-1].strip()[:100]))
    # for
    for m in re.finditer(r'\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\b', code):
        name = m.group(1); line = ln_of(m.start())
        if not name.startswith('_'):
            viol.append((base, line, "for_noprefix", name, lines[line-1].strip()[:100]))
        elif snake(name):
            viol.append((base, line, "for_snake", name, lines[line-1].strip()[:100]))
    # const
    for m in re.finditer(r'(?m)^([ \t]*)const\s+([A-Za-z_][A-Za-z0-9_]*)', code):
        name = m.group(2); line = ln_of(m.start())
        if not is_upper(name):
            viol.append((base, line, "const_bad", name, lines[line-1].strip()[:100]))
    # signal
    for m in re.finditer(r'(?m)^([ \t]*)signal\s+([A-Za-z_][A-Za-z0-9_]*)', code):
        name = m.group(2); line = ln_of(m.start())
        if snake(name):
            viol.append((base, line, "signal_snake", name, lines[line-1].strip()[:100]))
    # enum
    for m in re.finditer(r'(?m)^([ \t]*)enum\s+([A-Za-z_][A-Za-z0-9_]*)', code):
        name = m.group(2); line = ln_of(m.start())
        if snake(name):
            viol.append((base, line, "enum_snake", name, lines[line-1].strip()[:100]))
    # dot refs
    for m in re.finditer(r'\.([a-z][a-z0-9]*_[a-z0-9_]+)\b', code):
        dotrefs.append((base, ln_of(m.start()), m.group(1), lines[ln_of(m.start())-1].strip()[:100]))

print("=== VIOLATIONS:", len(viol))
for v in viol: print(v)
print()
print("=== DOT SNAKE REFS:", len(dotrefs))
for v in dotrefs: print(v)
print()
sn = [(b,l,s,src) for (b,l,s,src) in strings if re.search(r'[A-Za-z0-9]_[A-Za-z0-9]', s)]
print("=== STRING SNAKE:", len(sn))
uniq = {}
for b,l,s,src in sn:
    uniq.setdefault((b,s), (l,src))
for (b,s),(l,src) in uniq.items():
    print(f'{b}:{l}: {s!r} | {src[:100]}')
