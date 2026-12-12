import os,re,json,collections

ADV="Assets/Scripts/Adventure"
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp","fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url","dbg":"Dbg","lod":"Lod","fx":"Fx","sfx":"Sfx","bgm":"Bgm","cpu":"Cpu","gpu":"Gpu","uuid":"Uuid"}
def pas(n):
    parts=[p for p in n.split("_") if p]
    o=""
    for p in parts:
        lp=p.lower()
        o+=ACR.get(lp,p[:1].upper()+p[1:])
    return o
def up(n): return re.sub(r'(?<=[a-z0-9])(?=[A-Z])','_',n).upper()
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
"_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
"_get","_set","_get_property_list","_validate_property","_property_can_revert"}
def build_map(rel):
    syms=inv[rel]
    funcs={};priv={};pub={};sigs={};consts={}
    for name,info in syms.items():
        k=info["kind"]
        if k=="func":
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
            if nw!=name: funcs[name]=nw
        elif k=="var":
            if name.startswith("_"):
                nw=name[1:]
                if nw: priv[name]=nw
            else:
                nw=pas(name)
                if nw!=name: pub[name]=nw
        elif k=="signal":
            nw=pas(name)
            if nw!=name: sigs[name]=nw
        elif k=="const":
            if not name.isupper():
                nw=up(name)
                if nw!=name: consts[name]=nw
    funcnames=set(funcs.values())
    for d in (priv,pub):
        for fold in list(d.keys()):
            if d[fold] in funcnames: del d[fold]
    m={};m.update(funcs);m.update(priv);m.update(pub);m.update(sigs);m.update(consts)
    return m

# old file rel (post-install, files are Pascal now) mapping
OLDREL={}
for rel in inv:
    base=os.path.basename(rel)[:-3]
    sub="interactions/" if "/interactions/" in rel else ""
    OLDREL[rel]=f"{ADV}/{sub}{pas(base)}.gd"

maps={rel:build_map(rel) for rel in inv}

# ---- receiver typing per file: receiver -> declaring old rel ----
# Evidence-based bindings found by inspection:
BIND={
 # WorldNpcView.gd
 f"{ADV}/world_npc_view.gd":{
   "_npc_brain":f"{ADV}/npc_brain.gd",
   "_npc_speech":f"{ADV}/npc_speech.gd",
   "_world":f"{ADV}/npc_world.gd",
   "world":f"{ADV}/npc_world.gd",  # via host dict? no - world is local NPC world? risky -> skip below
   "_monster_scheduler":f"{ADV}/monster_scheduler.gd",
   "_world_markers":f"{ADV}/world_markers.gd",
   "_object_store":f"{ADV}/world_object_store.gd",
   "_gather_nodes":f"{ADV}/gather_node_store.gd",
   "_gateway":f"{ADV}/interactions/interaction_gateway.gd",
   "npc_speech":f"{ADV}/npc_speech.gd",
 },
 # NpcBrain.gd
 f"{ADV}/npc_brain.gd":{
   "_world":f"{ADV}/npc_world.gd",
 },
 # MonsterBrain.gd
 f"{ADV}/monster_brain.gd":{
   "_world":f"{ADV}/monster_world.gd",
 },
 # WorldMonsterBridge.gd
 f"{ADV}/world_monster_bridge.gd":{
   "_monster_scheduler":f"{ADV}/monster_scheduler.gd",
   "monster_scheduler":f"{ADV}/monster_scheduler.gd",
 },
 # WorldTeamView.gd
 f"{ADV}/world_team_view.gd":{
   "_team_ledger":f"{ADV}/world_team_ledger.gd",
 },
 # WorldMonsterLedger consumers use ledger var in WorldMonsterBridge (sim.team_ledger() returns sim's ledger, skip)
 # InteractionService.gd internal providers
 f"{ADV}/interaction_service.gd":{
   "provider":None, # handled per loop var; see special
 },
}
# remove risky ones
BIND[f"{ADV}/world_npc_view.gd"].pop("world",None)
BIND[f"{ADV}/interaction_service.gd"].pop("provider",None)

# providers array receiver: in interaction_service, _providers loop var "provider" -> Interact/Match...
# and gather_node_store usage via "gather" var
SPECIAL=[
 # (file, regex receiver token, decl rel)
 (f"{ADV}/interaction_service.gd","provider",None),
]

changed=[]
for rel,recvmap in BIND.items():
    newpath=OLDREL[rel]
    if not os.path.exists(newpath): continue
    t=open(newpath,encoding="utf-8").read()
    orig=t
    for recv,decl in recvmap.items():
        if decl is None: continue
        m=maps[decl]
        for old,new in m.items():
            pat=re.compile(r'(?<![A-Za-z0-9_])'+re.escape(recv)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])')
            t=pat.sub(f"{recv}.{new}",t)
    if t!=orig:
        open(newpath,"w",encoding="utf-8",newline="").write(t)
        changed.append(newpath)
print("chain-synced:",changed)
