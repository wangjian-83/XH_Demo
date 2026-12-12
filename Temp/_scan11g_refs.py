import os, io

tokens = [
 "npc_xingjiao", "npc_daoren", "actor_cell", "object_id", "target_cell", "request_id",
 "no_provider", "no_ground_provider", "ground_out_of_range", "out_of_range", "no_resolver",
 "outer_world", "inner_world", "door_world", "inner_ground", "outer_ground", "outer_px",
 "inner_px", "door_cell", "scene_path", "world_map", "hits_done", "empty_day", "max_bow",
 "random_leg", "turn_back", "hero_cell", "gather_id", "loot_count", "refresh_due",
]

roots = ["Assets", "tests"]
hits = {t: {} for t in tokens}
for root in roots:
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".godot", "import")]
        for fn in filenames:
            if not fn.endswith((".gd", ".json", ".tscn", ".tres", ".md")):
                continue
            p = os.path.join(dirpath, fn)
            try:
                txt = io.open(p, encoding="utf-8", errors="ignore").read()
            except OSError:
                continue
            for t in tokens:
                c = txt.count(t)
                if c:
                    hits[t][p] = c

for t in tokens:
    d = hits[t]
    total = sum(d.values())
    print("=== %s : %d refs / %d files" % (t, total, len(d)))
    for p, c in sorted(d.items(), key=lambda x: -x[1])[:25]:
        print("   %4d %s" % (c, p))
    if len(d) > 25:
        print("   ... %d more" % (len(d) - 25))
