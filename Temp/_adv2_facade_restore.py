import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
# facade public vars (restored snake): map Pascal -> snake
for rel in ["Assets/Scripts/Adventure/npc_world.gd","Assets/Scripts/Adventure/monster_world.gd"]:
    pubs=[n for n,i in inv[rel].items() if i["kind"]=="var" and not n.startswith("_")]
    inv_map={pas(o):o for o in pubs if pas(o)!=o}
    for p in ["Assets/Scripts/Adventure/WorldNpcView.gd","Assets/Scripts/Adventure/WorldMonsterBridge.gd"]:
        t=open(p,encoding="utf-8").read();o=t
        for new,old in inv_map.items():
            t=re.sub(r'(?<![A-Za-z0-9_])world\.'+re.escape(new)+r'(?![A-Za-z0-9_])',f"world.{old}",t)
        if t!=o:
            open(p,"w",encoding="utf-8",newline="").write(t);print("facade restore",p)
