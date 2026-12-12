import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp","fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url"}
def pas(n):
    o=""
    for p in [x for x in n.split("_") if x]: o+=ACR.get(p.lower(),p[:1].upper()+p[1:])
    return o
def build(f):
    rel=f"Assets/Scripts/Adventure/{f}.gd"; m={}
    for name,info in inv.get(rel,{}).items():
        k=info["kind"]; nw=None
        if k=="func": nw=pas(name)
        elif k=="var":
            if name.startswith("_"): nw=name[1:]
            elif info["ext_files"]>0: nw=pas(name)
        if nw and nw!=name: m[name]=nw
    return m
chains=[("loader.",build("world_loader")),("input_view.",build("world_input_view")),("_document.",build("map_document")),("document.",build("map_document")),("doc.",build("map_document")),("WORLD_LOGIC.",build("world_logic")),("WorldLogic.",build("world_logic")),("GEN.",build("map_generator")),("Gen.",build("map_generator")),("fog_layer.",build("fog_minimap_layer")),("_job.",build("map_gen_job")),("job.",build("map_gen_job"))]
comp=[]
for pre,m in chains:
    alts="|".join(sorted((re.escape(k) for k in m), key=len, reverse=True))
    pat=re.compile(r'(?<![\w.])'+re.escape(pre)+r'('+alts+r')(?![\w])')
    comp.append((pat,lambda mm,m=m,pre=pre: pre+m[mm.group(1)]))
def fix(t):
    for pat,fn in comp: t=pat.sub(fn,t)
    return t
n=0
for root in ("Assets","Addons","tests"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if not f.endswith((".gd",".tscn")): continue
            p=os.path.join(dp,f)
            try: t=open(p,encoding="utf-8").read()
            except OSError: continue
            t2=fix(t)
            if t2!=t:
                open(p,"w",encoding="utf-8",newline="").write(t2); n+=1
print("files",n)
