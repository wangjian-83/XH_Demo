import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
def vmap(rel):
    m={}
    for name,info in inv[rel].items():
        if info["kind"]=="var" and not name.startswith("_"):
            nw=pas(name)
            if nw!=name: m[name]=nw
    return m
mw=vmap("Assets/Scripts/Adventure/monster_world.gd")
nw=vmap("Assets/Scripts/Adventure/npc_world.gd")
print("monster_world:",mw)
print("npc_world:",nw)
