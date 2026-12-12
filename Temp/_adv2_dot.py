import os,re,json,collections
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
rep=json.load(open("Temp/_adv2_rename_report.json",encoding="utf-8"))
# reconstruct maps (same logic as rename script)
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
maps={}
for rel,syms in inv.items():
    m={}
    for name,info in syms.items():
        k=info["kind"];nw=None
        if k=="func":
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
        elif k=="var":
            nw=name[1:] if name.startswith("_") else pas(name)
        elif k=="signal": nw=pas(name)
        elif k=="const":
            if not name.isupper(): nw=up(name)
        if nw and nw!=name: m[name]=nw
    maps[rel]=m
# dot occurrences in batch files (internal cross-object) and outside files
batch=set(inv.keys())
rows=[]
for rel,m in maps.items():
    for old,new in m.items():
        pat=re.compile(r'([A-Za-z_][A-Za-z0-9_]*)\.'+re.escape(old)+r'(?![A-Za-z0-9_])')
        for root in ("Assets","Addons"):
            for dp,_,fs in os.walk(root):
                for f in fs:
                    if not f.endswith(".gd"): continue
                    q=os.path.join(dp,f).replace(os.sep,"/")
                    try: t=open(q,encoding="utf-8",errors="ignore").read()
                    except: continue
                    if old not in t: continue
                    for i,l in enumerate(t.split("\n"),1):
                        for mm in pat.finditer(l):
                            rows.append({"decl":rel.split("/")[-1],"old":old,"new":new,"receiver":mm.group(1),"file":q,"line":i,"text":l.strip()[:150]})
json.dump(rows,open("Temp/_adv2_dot.json","w",encoding="utf-8"),ensure_ascii=False,indent=0)
# summary: receiver names per (decl,old)
summ=collections.defaultdict(collections.Counter)
for r in rows:
    summ[(r["decl"],r["old"],r["new"])][r["receiver"]]+=1
print("total dot occurrences",len(rows),"symbols with dot occ",len(summ))
for (d,o,n),cnt in sorted(summ.items(),key=lambda x:-sum(x[1].values())):
    print(f"{d}: {o} -> {n} | "+", ".join(f"{k}x{v}" for k,v in cnt.most_common(8)))
