import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv3_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
"_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
"_get","_set","_get_property_list","_validate_property","_property_can_revert"}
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
    used=set()
    for old in sorted([o for o in f if not o.startswith("_")]): used.add(f[old])
    for old in sorted([o for o in f if o.startswith("_")]):
        if f[old] in used: f[old]=f[old]+"Impl"
        else: used.add(f[old])
    for old in list(v):
        if v[old] in used: v[old]=v[old]+"Val"
    return f,v
NEW2REL={}
for k in inv:
    sub="sim/" if "/sim/" in k else ""
    base=os.path.basename(k)[:-3]
    NEW2REL[f"Assets/Scripts/Adventure/{sub}{pas(base)}.gd"]=k
# explicit receivers -> decl (static consts / typed vars seen in errors)
BIND={
 "Assets/Scripts/Adventure/sim/WorldSim.gd":{
   "MODEL":"Assets/Scripts/Adventure/sim/world_sim_model_define.gd",
   "SIM_MODEL":"Assets/Scripts/Adventure/sim/world_sim_model_define.gd",
   "CODEC":"Assets/Scripts/Adventure/sim/world_sim_codec.gd",
   "WorldSimCodec":"Assets/Scripts/Adventure/sim/world_sim_codec.gd",
   "WorldSimModel":"Assets/Scripts/Adventure/sim/world_sim_model_define.gd",
 },
 "Assets/Scripts/Adventure/BirdLayer.gd":{
   "ObjectStreamLayer":"Assets/Scripts/Adventure/object_stream_layer.gd",
   "OBJECT_STREAM_LAYER":"Assets/Scripts/Adventure/object_stream_layer.gd",
 },
}
n=0
for p,recvmap in BIND.items():
    if not os.path.exists(p): continue
    t=open(p,encoding="utf-8").read();o=t
    for recv,decl in recvmap.items():
        f,v=maps(decl)
        for old,new in list(f.items())+list(v.items()):
            t=re.sub(r'(?<![A-Za-z0-9_])'+re.escape(recv)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])',f"{recv}.{new}",t)
    if t!=o:
        open(p,"w",encoding="utf-8",newline="").write(t);n+=1;print("synced",p)
print("done",n)
