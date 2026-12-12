import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
# Build old(snake) list for npc_world / monster_world public vars
for rel,fname in [("Assets/Scripts/Adventure/npc_world.gd","NpcWorld.gd"),
                  ("Assets/Scripts/Adventure/monster_world.gd","MonsterWorld.gd")]:
    pubs=[n for n,i in inv[rel].items() if i["kind"]=="var" and not n.startswith("_")]
    path=f"Assets/Scripts/Adventure/{fname}"
    t=open(path,encoding="utf-8").read()
    for old in pubs:
        new=pas(old)
        if new==old: continue
        # restore declaration
        t=re.sub(r'(?m)^var '+re.escape(new)+r'\b',f"var {old}",t)
        # restore references (bare / self.)
        t=re.sub(r'(?<![A-Za-z0-9_])self\.'+re.escape(new)+r'(?![A-Za-z0-9_])',f"self.{old}",t)
    open(path,"w",encoding="utf-8",newline="").write(t)
    print("restored",fname,len(pubs))
