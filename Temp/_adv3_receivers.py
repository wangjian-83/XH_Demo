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
# receivers in WorldView / WorldLoader / WorldInputView bound to batch3 classes
BIND={
 "Assets/Scripts/Adventure/WorldView.gd":{
   "snapshot":"Assets/Scripts/Adventure/world_snapshot.gd",
   "env":"Assets/Scripts/Adventure/world_env_bridge.gd",
   "battle":"Assets/Scripts/Adventure/world_battle_bridge.gd",
   "hud_view":"Assets/Scripts/Adventure/world_hud_bridge.gd",
   "dig":"Assets/Scripts/Adventure/world_dig_view.gd",
 },
 "Assets/Scripts/Adventure/WorldLoader.gd":{
   "hud_view":"Assets/Scripts/Adventure/world_hud_bridge.gd",
   "WeatherLayer":"Assets/Scripts/Adventure/weather_layer.gd",
   "_weather":"Assets/Scripts/Adventure/weather_layer.gd",
   "object_stream":"Assets/Scripts/Adventure/object_stream_layer.gd",
   "bird_layer":"Assets/Scripts/Adventure/bird_layer.gd",
   "fish_layer":"Assets/Scripts/Adventure/fish_layer.gd",
   "disaster_layer":"Assets/Scripts/Adventure/disaster_layer.gd",
   "weather":"Assets/Scripts/Adventure/weather_layer.gd",
   "music_layer":"Assets/Scripts/Adventure/music_region_layer.gd",
   "dig_glow":"Assets/Scripts/Adventure/dig_glow_layer.gd",
   "sim":"Assets/Scripts/Adventure/sim/world_sim.gd",
   "event_runtime":"Assets/Scripts/Adventure/world_event_runtime.gd",
 },
 "Assets/Scripts/Adventure/WorldInputView.gd":{
   "weather_mod":"Assets/Scripts/Adventure/weather_layer.gd",
   "stream_mod":"Assets/Scripts/Adventure/object_stream_layer.gd",
   "bird_mod":"Assets/Scripts/Adventure/bird_layer.gd",
   "fish_mod":"Assets/Scripts/Adventure/fish_layer.gd",
   "disaster_mod":"Assets/Scripts/Adventure/disaster_layer.gd",
   "sim_mod":"Assets/Scripts/Adventure/sim/world_sim.gd",
 },
 "Assets/Scripts/Adventure/WorldHosts.gd":{
   "snapshot":"Assets/Scripts/Adventure/world_snapshot.gd",
   "env":"Assets/Scripts/Adventure/world_env_bridge.gd",
   "battle":"Assets/Scripts/Adventure/world_battle_bridge.gd",
   "hud_view":"Assets/Scripts/Adventure/world_hud_bridge.gd",
   "dig":"Assets/Scripts/Adventure/world_dig_view.gd",
 },
 "Assets/Scripts/Adventure/WorldTeamView.gd":{
   "sim":"Assets/Scripts/Adventure/sim/world_sim.gd",
 },
 "Assets/Scripts/Adventure/WorldNpcView.gd":{
   "sim":"Assets/Scripts/Adventure/sim/world_sim.gd",
 },
 "Assets/Scripts/Adventure/WorldMonsterBridge.gd":{
   "sim":"Assets/Scripts/Adventure/sim/world_sim.gd",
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
