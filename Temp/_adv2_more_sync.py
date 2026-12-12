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
# receivers -> batch2 decls (extend as found)
BIND={
 "Assets/Scripts/Adventure/WorldLoader.gd":{
   "objects":"Assets/Scripts/Adventure/world_object_view.gd",
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "_object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "enemy_growth":"Assets/Scripts/Adventure/world_enemy_growth.gd",
 },
 "Assets/Scripts/Adventure/WorldNpcView.gd":{
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "_object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "objects_mod":"Assets/Scripts/Adventure/world_object_view.gd",
   "_objects_mod":"Assets/Scripts/Adventure/world_object_view.gd",
 },
 "Assets/Scripts/Adventure/sim/world_sim.gd":{
   "_enemy_growth":"Assets/Scripts/Adventure/world_enemy_growth.gd",
   "_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "store":"Assets/Scripts/Adventure/world_object_store.gd",
 },
 "Assets/Scripts/Adventure/WorldTeamView.gd":{
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
 },
 "Assets/Scripts/Adventure/WorldHeroView.gd":{
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
 },
 "Assets/Scripts/Adventure/WorldMonsterBridge.gd":{
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "_object_store":"Assets/Scripts/Adventure/world_object_store.gd",
   "enemy_growth":"Assets/Scripts/Adventure/world_enemy_growth.gd",
 },
 "Assets/Scripts/Adventure/WorldMarkers.gd":{
   "object_store":"Assets/Scripts/Adventure/world_object_store.gd",
 },
 "Assets/Scripts/Adventure/InteractionService.gd":{
   "store":"Assets/Scripts/Adventure/world_object_store.gd",
   "_store":"Assets/Scripts/Adventure/world_object_store.gd",
 },
}
for p,recvmap in BIND.items():
    if not os.path.exists(p): continue
    t=open(p,encoding="utf-8").read();o=t
    for recv,decl in recvmap.items():
        f,v=maps(decl)
        for old,new in list(f.items())+list(v.items()):
            t=re.sub(r'(?<![A-Za-z0-9_])'+re.escape(recv)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])',f"{recv}.{new}",t)
    if t!=o:
        open(p,"w",encoding="utf-8",newline="").write(t)
        print("synced",p)
