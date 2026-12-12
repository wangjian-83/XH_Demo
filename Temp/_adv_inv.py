import os,re,json
ROOT=os.getcwd().replace("\\","/")
FILES=["adventure_mgr","adventure_model_define","adventure_service","module","null_adventure_service","walk_logic","world_hosts","world_input","world_input_view","world_loader","world_logic","world_view","map_document","map_gen_job","map_generator","big_map_markers","big_map_pan","fog_minimap_layer","mini_map_markers"]
paths=[f"Assets/Scripts/Adventure/{n}.gd" for n in FILES]
fnre=re.compile(r'^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(')
varre=re.compile(r'^(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)')
sigre=re.compile(r'^signal\s+([A-Za-z_][A-Za-z0-9_]*)')
constre=re.compile(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)')
rep={}
for p in paths:
    d={"func":[],"var":[],"signal":[],"const":[]}
    for ln in open(p,encoding="utf-8"):
        if ln.startswith(("\t"," ")): continue
        s=ln.rstrip("\r\n")
        for key,rx in (("func",fnre),("var",varre),("signal",sigre),("const",constre)):
            m=rx.match(s)
            if m: d[key].append(m.group(1)); break
    rep[p]=d
texts={}
for dp,ds,ns in os.walk(ROOT+"/Assets"):
    ds[:]=[x for x in ds if x not in (".godot",) and not x.startswith("backup_")]
    for n in ns:
        if n.endswith(".gd"):
            q=os.path.join(dp,n).replace("\\","/")
            texts[q]=open(q,encoding="utf-8",errors="ignore").read()
out={}
for p,d in rep.items():
    syms={}
    for kind in ("func","var","signal","const"):
        for name in d[kind]:
            cnt=0; ext=0
            pat=re.compile(r'(?<![A-Za-z0-9_])'+re.escape(name)+r'(?![A-Za-z0-9_])')
            dotpat=re.compile(r'\.'+re.escape(name)+r'(?![A-Za-z0-9_])')
            for q,t in texts.items():
                if q==p: continue
                if dotpat.search(t): ext+=1
            # declared in how many batch files?
            decl_files=sum(1 for pp,dd in rep.items() if name in dd[kind])
            syms[name]={"kind":kind,"ext_files":ext,"decl_files":decl_files}
    out[p]=syms
json.dump(out,open("Temp/_adv_inv.json","w",encoding="utf-8"),ensure_ascii=False,indent=1)
tot=sum(len(v) for v in out.values())
print("files",len(out),"syms",tot)
for p,s in out.items():
    print(p, len(s))
