import os,re,json
ROOT=os.getcwd().replace("\\","/")
ADV="Assets/Scripts/Adventure"
FILES=["world_hero_view","world_team_ledger","world_team_view",
"npc_brain","npc_dialogue_host","npc_speech","npc_world","world_npc_view",
"monster_brain","monster_scheduler","monster_world","world_enemy_growth",
"world_monster_bridge","world_monster_ledger","world_spawner",
"gather_node_store","interact_shapes","interaction_service","world_markers",
"world_object_store","world_object_view","path_task"]
INTER=["callable_provider","chest_provider","dig_provider","enter_provider",
"forest_tree_provider","gather_provider","interaction_gateway",
"interaction_provider","npc_talk_provider"]
paths=[f"{ADV}/{n}.gd" for n in FILES]+[f"{ADV}/interactions/{n}.gd" for n in INTER]
fnre=re.compile(r'^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(')
varre=re.compile(r'^(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)')
sigre=re.compile(r'^signal\s+([A-Za-z_][A-Za-z0-9_]*)')
constre=re.compile(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)')
rep={}
for p in paths:
    d={"func":[],"var":[],"signal":[],"const":[]}
    for ln in open(p,encoding="utf-8"):
        if ln.startswith(("\t"," ")): continue
        s=ln.rstrip("\r\n")
        for key,rx in (("func",fnre),("var",varre),("signal",sigre),("const",constre)):
            m=rx.match(s)
            if m: d[key].append(m.group(1)); break
    rep[p]=d
texts={}
for dp,ds,ns in os.walk(ROOT+"/Assets"):
    ds[:]=[x for x in ds if x not in (".godot",) and not x.startswith("backup_")]
    for n in ns:
        if n.endswith(".gd"):
            q=os.path.join(dp,n).replace("\\","/")
            texts[q]=open(q,encoding="utf-8",errors="ignore").read()
out={}
for p,d in rep.items():
    syms={}
    for kind in ("func","var","signal","const"):
        for name in d[kind]:
            ext=0
            dotpat=re.compile(r'\.'+re.escape(name)+r'(?![A-Za-z0-9_])')
            for q,t in texts.items():
                if q==p: continue
                if dotpat.search(t): ext+=1
            decl_files=sum(1 for pp,dd in rep.items() if name in dd[kind])
            syms[name]={"kind":kind,"ext_files":ext,"decl_files":decl_files}
    out[p]=syms
json.dump(out,open("Temp/_adv2_inv.json","w",encoding="utf-8"),ensure_ascii=False,indent=1)
tot=sum(len(v) for v in out.values())
print("files",len(out),"syms",tot)
for p,s in out.items():
    print(p, len(s))
