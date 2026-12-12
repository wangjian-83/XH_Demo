import os,re,json

ADV="Assets/Scripts/Adventure"
RENAME={}
names=["world_hero_view","world_team_ledger","world_team_view",
"npc_brain","npc_dialogue_host","npc_speech","npc_world","world_npc_view",
"monster_brain","monster_scheduler","monster_world","world_enemy_growth",
"world_monster_bridge","world_monster_ledger","world_spawner",
"gather_node_store","interact_shapes","interaction_service","world_markers",
"world_object_store","world_object_view","path_task"]
inter=["callable_provider","chest_provider","dig_provider","enter_provider",
"forest_tree_provider","gather_provider","interaction_gateway",
"interaction_provider","npc_talk_provider"]
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    parts=[p for p in n.split("_") if p]
    o=""
    for p in parts:
        lp=p.lower()
        o+=ACR.get(lp,p[:1].upper()+p[1:])
    return o
for n in names:
    RENAME[f"{ADV}/{n}.gd"]=f"{ADV}/{pas(n)}.gd"
for n in inter:
    RENAME[f"{ADV}/interactions/{n}.gd"]=f"{ADV}/interactions/{pas(n)}.gd"

n=0
for root in ("Assets","Addons"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if not f.endswith((".gd",".tscn",".tres")): continue
            p=os.path.join(dp,f).replace(os.sep,"/")
            try: t=open(p,encoding="utf-8").read()
            except OSError: continue
            t2=t
            for old,new in RENAME.items():
                t2=t2.replace(old,new)
            if t2!=t:
                open(p,"w",encoding="utf-8",newline="").write(t2); n+=1
print("path-synced files:",n)
