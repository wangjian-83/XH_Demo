import os,re,json,collections
ADV="Assets/Scripts/Adventure"
FILES=["adventure_mgr","adventure_model_define","adventure_service","module","null_adventure_service","walk_logic","world_hosts","world_input","world_input_view","world_loader","world_logic","world_view","map_document","map_gen_job","map_generator","big_map_markers","big_map_pan","fog_minimap_layer","mini_map_markers"]
rep=json.load(open("Temp/_adv_rename_report.json",encoding="utf-8"))
# collect global declarations of old names across all gd
decl=collections.defaultdict(set)
for root,_,fs in os.walk("Assets"):
    for f in fs:
        if not f.endswith(".gd"): continue
        p=os.path.join(root,f)
        try: t=open(p,encoding="utf-8",errors="ignore").read()
        except: continue
        for m in re.finditer(r'^\s*(?:static\s+)?(?:func|var|const|signal)\s+([A-Za-z_]\w*)', t, re.M):
            decl[m.group(1)].add(p.replace("\\","/"))
# build maps per file with old->new and kind
import importlib.util
spec=importlib.util.spec_from_file_location("r","Temp/_adv_rename.py")
# cannot import (executes). Recompute using inventory-based logic duplicated:
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp","fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url"}
def pas(n):
    parts=[p for p in n.split("_") if p]
    o=""
    for p in parts:
        lp=p.lower()
        o+=ACR.get(lp,p[:1].upper()+p[1:])
    return o
def up(n): return re.sub(r'(?<=[a-z0-9])(?=[A-Z])','_',n).upper()
pairs=[]
for base in FILES:
    rel=f"{ADV}/{base}.gd"
    for name,info in inv[rel].items():
        k=info["kind"]; nw=None
        if k=="func" and name not in("_ready","_process","_physics_process","_input","_unhandled_input","_gui_input","_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"):
            nw=pas(name)
        elif k=="var":
            if name.startswith("_"): nw=name[1:]
            elif info["ext_files"]>0: nw=pas(name)
        elif k=="signal": nw=pas(name)
        elif k=="const" and not name.isupper(): nw=up(name)
        if nw and nw!=name: pairs.append((name,nw,k,rel,info["ext_files"]))
# scan all Assets + tests + tscn json for occurrences
files=[]
for root in ("Assets","tests"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if f.endswith((".gd",".tscn",".tres",".json",".cfg")): files.append(os.path.join(dp,f))
texts={}
for p in files:
    try: texts[p]=open(p,encoding="utf-8",errors="ignore").read()
    except: pass
dups=collections.defaultdict(set)
for n,nw,k,rel,ef in pairs: dups[n].add(rel)
out=[]
for n,nw,k,rel,ef in pairs:
    decls=decl.get(n,set())
    uniq = len(decls)<=1
    occ=[]
    pat=re.compile(r'(?<![A-Za-z0-9_])'+re.escape(n)+r'(?![A-Za-z0-9_])')
    for p,t in texts.items():
        pp=p.replace("\\","/")
        if pp==rel: continue
        for i,l in enumerate(t.split("\n"),1):
            if pat.search(l): occ.append(f"{pp}:{i}: {l.strip()[:160]}")
    out.append({"old":n,"new":nw,"kind":k,"decl":rel,"ext":ef,"uniq":uniq,"ndecl":len(decls),"n":len(occ),"occ":occ[:60]})
out.sort(key=lambda x:-x["n"])
json.dump(out,open("Temp/_adv_xref.json","w",encoding="utf-8"),ensure_ascii=False,indent=0)
for o in out[:40]:
    print(o["kind"],o["old"],"->",o["new"],"ext",o["ext"],"globaldecl",o["ndecl"],"occ",o["n"])
print("total renamed",len(out),"with external occ",sum(1 for o in out if o["n"]))
