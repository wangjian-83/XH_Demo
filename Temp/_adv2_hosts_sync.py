import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
"_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"}
def maps(rel):
    f={};v={}
    for name,info in inv[rel].items():
        k=info["kind"]
        if k=="func":
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
            if nw!=name: f[name]=nw
        elif k=="var":
            nw=name[1:] if name.startswith("_") else pas(name)
            if nw!=name: v[name]=nw
    return f,v
# view.<member> -> class; also view.loader / view.input_view
MEMBERS={
 "hero_view":"Assets/Scripts/Adventure/world_hero_view.gd",
 "team":"Assets/Scripts/Adventure/world_team_view.gd",
 "npc":"Assets/Scripts/Adventure/world_npc_view.gd",
 "monster":"Assets/Scripts/Adventure/world_monster_bridge.gd",
 "objects":"Assets/Scripts/Adventure/world_object_view.gd",
 "loader":"Assets/Scripts/Adventure/world_loader.gd",
 "input_view":"Assets/Scripts/Adventure/world_input_view.gd",
 "snapshot":"Assets/Scripts/Adventure/world_snapshot.gd",
 "env":"Assets/Scripts/Adventure/world_env_bridge.gd",
 "battle":"Assets/Scripts/Adventure/world_battle_bridge.gd",
 "hud_view":"Assets/Scripts/Adventure/world_hud_bridge.gd",
}
# batch2 members inside view: only sync hero_view/team/npc/monster/objects
BATCH2={"hero_view","team","npc","monster","objects"}
p="Assets/Scripts/Adventure/WorldHosts.gd"
t=open(p,encoding="utf-8").read();o=t
for mem in BATCH2:
    f,v=maps(MEMBERS[mem])
    for old,new in list(f.items())+list(v.items()):
        t=re.sub(r'(?<![A-Za-z0-9_])view\.'+re.escape(mem)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])',
                 f"view.{mem}.{new}",t)
if t!=o:
    open(p,"w",encoding="utf-8",newline="").write(t)
    print("WorldHosts synced")
else:
    print("no change")
