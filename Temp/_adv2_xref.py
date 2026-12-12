import os,re,json,collections
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
batch=set(inv.keys())
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp","fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url","dbg":"Dbg","lod":"Lod","fx":"Fx","sfx":"Sfx","bgm":"Bgm","cpu":"Cpu","gpu":"Gpu","uuid":"Uuid"}
def pas(n):
    parts=[p for p in n.split("_") if p]
    o=""
    for p in parts:
        lp=p.lower()
        o+=ACR.get(lp,p[:1].upper()+p[1:])
    return o
def up(n): return re.sub(r'(?<=[a-z0-9])(?=[A-Z])','_',n).upper()
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input","_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"}
# build maps per file
maps={}
for p,syms in inv.items():
    m={}
    for name,info in syms.items():
        k=info["kind"]; nw=None
        if k=="func":
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
        elif k=="var":
            if name.startswith("_"): nw=pas(name[1:]); nw=nw[:1].lower()+nw[1:]
            elif info["ext_files"]>0: nw=pas(name)
        elif k=="signal": nw=pas(name)
        elif k=="const":
            if not name.isupper(): nw=up(name)
        if nw and nw!=name: m[name]=(nw,k)
    maps[p]=m
# all declarations across Assets to know uniqueness
decl=collections.defaultdict(set)
for root,_,fs in os.walk("Assets"):
    for f in fs:
        if not f.endswith(".gd"): continue
        p=os.path.join(root,f).replace(os.sep,"/")
        try: t=open(p,encoding="utf-8",errors="ignore").read()
        except: continue
        for mm in re.finditer(r'^\s*(?:static\s+)?(?:func|var|const|signal)\s+([A-Za-z_]\w*)', t, re.M):
            decl[mm.group(1)].add(p)
# external occurrences
ext=collections.defaultdict(list)
for root in ("Assets","Addons"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if not f.endswith((".gd",".tscn")): continue
            p=os.path.join(dp,f).replace(os.sep,"/")
            if p in batch: continue
            try: t=open(p,encoding="utf-8",errors="ignore").read()
            except: continue
# one pass per name
out=[]
for p,m in maps.items():
    for name,(nw,k) in m.items():
        pat=re.compile(r'(?<![A-Za-z0-9_])'+re.escape(name)+r'(?![A-Za-z0-9_])')
        occ=[]
        for root in ("Assets","Addons"):
            for dp,_,fs in os.walk(root):
                for f in fs:
                    if not f.endswith(".gd"): continue
                    q=os.path.join(dp,f).replace(os.sep,"/")
                    if q in batch: continue
                    try: t=open(q,encoding="utf-8",errors="ignore").read()
                    except: continue
                    if name not in t: continue
                    for i,l in enumerate(t.split("\n"),1):
                        if pat.search(l): occ.append(f"{q}:{i}: {l.strip()[:150]}")
        uniq=len(decl.get(name,set()))<=1
        out.append({"old":name,"new":nw,"kind":k,"decl":p.split("/")[-1],"uniq":uniq,"ndecl":len(decl.get(name,set())),"occ":occ})
json.dump(out,open("Temp/_adv2_xref.json","w",encoding="utf-8"),ensure_ascii=False,indent=0)
print("total symbols",len(out),"with ext occ",sum(1 for o in out if o["occ"]))
for o in sorted(out,key=lambda x:-len(x["occ"]))[:35]:
    print(o["kind"],o["old"],"->",o["new"],"@",o["decl"],"uniq",o["uniq"],"occ",len(o["occ"]))
