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
    # func collision: private impl + public alias -> Impl
    used=set()
    for old in sorted([o for o in f if not o.startswith("_")]): used.add(f[old])
    for old in sorted([o for o in f if o.startswith("_")]):
        if f[old] in used: f[old]=f[old]+"Impl"
        else: used.add(f[old])
    for old in list(v):
        if v[old] in used: v[old]=v[old]+"Val"
    return f,v
# new path -> decl rel
NEW2REL={}
for k in inv:
    sub="sim/" if "/sim/" in k else ""
    base=os.path.basename(k)[:-3]
    NEW2REL[f"Assets/Scripts/Adventure/{sub}{pas(base)}.gd"]=k

changed=[]
for root in ("Assets","Addons","tests"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if not f.endswith(".gd"): continue
            p=os.path.join(dp,f).replace(os.sep,"/")
            try: t=open(p,encoding="utf-8",errors="ignore").read()
            except OSError: continue
            consts={}
            for m in re.finditer(r'const ([A-Za-z_]\w*)\s*:?=\s*preload\("res://([^"]+\.gd)"\)',t):
                if m.group(2) in NEW2REL: consts[m.group(1)]=NEW2REL[m.group(2)]
            loads={}
            for m in re.finditer(r'var ([A-Za-z_]\w*)\s*:?=\s*load\("res://([^"]+\.gd)"\)',t):
                if m.group(2) in NEW2REL: loads[m.group(1)]=NEW2REL[m.group(2)]
            binding={}
            for m in re.finditer(r'var ([A-Za-z_]\w*)\s*:?=\s*([A-Za-z_]\w*)\.new\(',t):
                v,c=m.group(1),m.group(2)
                if c in consts: binding[v]=consts[c]
                elif c in loads: binding[v]=loads[c]
            o=t
            for v,rel in binding.items():
                fm,vm=maps(rel)
                for old,new in list(fm.items())+list(vm.items()):
                    t=re.sub(r'(?<![A-Za-z0-9_])'+re.escape(v)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])',f"{v}.{new}",t)
            if t!=o:
                try:
                    open(p,"w",encoding="utf-8",newline="").write(t);changed.append(p)
                except OSError: pass
print("binding-synced:",len(changed))
for c in changed: print(" ",c)
