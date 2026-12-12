import re, io
from collections import defaultdict

files = [
 "Assets/Scripts/Adventure/InteractionService.gd",
 "Assets/Scripts/Adventure/interactions/CallableProvider.gd",
 "Assets/Scripts/Adventure/interactions/ChestProvider.gd",
 "Assets/Scripts/Adventure/interactions/DigProvider.gd",
 "Assets/Scripts/Adventure/interactions/EnterProvider.gd",
 "Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd",
 "Assets/Scripts/Adventure/interactions/GatherProvider.gd",
 "Assets/Scripts/Adventure/interactions/InteractionGateway.gd",
 "Assets/Scripts/Adventure/interactions/InteractionProvider.gd",
 "Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd",
 "Assets/Scripts/Adventure/WorldDigView.gd",
 "Assets/Scripts/Adventure/WorldDigLedger.gd",
 "Assets/Scripts/Adventure/GatherNodeStore.gd",
 "Assets/Scripts/Adventure/WalkLogic.gd",
 "Assets/Scripts/Adventure/PathTask.gd",
]
ENGINE = {"_ready", "_process", "_physics_process", "_input", "_unhandled_input", "_gui_input",
 "_notification", "_init", "_static_init", "_enter_tree", "_exit_tree", "_draw", "_to_string",
 "_get", "_set", "_get_property_list", "_validate_property", "_get_configuration_warnings",
 "_shortcut_input", "_unhandled_key_input", "_input_event", "_property_get_revert", "_property_can_revert"}

hits = defaultdict(list)
for f in files:
    raw = io.open(f, encoding="utf-8").read().split("\n")
    triple = None
    for ln, line in enumerate(raw, 1):
        buf = []
        i, n = 0, len(line)
        while i < n:
            if triple:
                if line.startswith(triple, i):
                    triple = None
                    i += 3
                else:
                    i += 1
                continue
            if line.startswith('"""', i):
                triple = '"""'
                i += 3
                continue
            c = line[i]
            if c == '#':
                break
            if c == '"' or c == "'":
                q = c
                j = i + 1
                while j < n:
                    if line[j] == chr(92) and j + 1 < n:
                        j += 2
                        continue
                    if line[j] == q:
                        break
                    j += 1
                buf.append(' ')
                i = j + 1
                continue
            buf.append(c)
            i += 1
        code = ''.join(buf)
        for m in re.finditer(r'\b[A-Za-z_][A-Za-z0-9_]*_[A-Za-z0-9_]+\b', code):
            name = m.group()
            if name in ENGINE:
                continue
            hits[name].append((f.split('/')[-1], ln, line.strip()[:110]))

print("UNIQUE snake-ish identifiers:", len(hits))
for name, occ in sorted(hits.items()):
    print("###", name, len(occ))
    for b, l, s in occ[:4]:
        print("   ", b, l, s)
