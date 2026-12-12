import os,re,json
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
"_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string"}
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
    return f,v
# All receivers across whole Assets/Addons bound to batch2 classes by construction pattern.
# Strategy: scan each file; for each `var X = <BATCH2CONST>.new()` or `var X = <batch2 script load>.new()`,
# sync X.<old> -> X.<new>.
DECL={}
for k in inv:
    base=os.path.basename(k)[:-3]
    sub="interactions/" if "/interactions/" in k else ""
    DECL[f"Assets/Scripts/Adventure/{sub}{pas(base)}.gd"]=k
def decl_maps(rel): return maps(rel)

changed=[]
for root in ("Assets","Addons"):
    for dp,_,fs in os.walk(root):
        for f in fs:
            if not f.endswith(".gd"): continue
            p=os.path.join(dp,f).replace(os.sep,"/")
            try: t=open(p,encoding="utf-8",errors="ignore").read()
            except OSError: continue
            # preload consts -> decl rel
            consts={}
            for m in re.finditer(r'const ([A-Za-z_]\w*)\s*:?=\s*preload\("res://([^"]+\.gd)"\)',t):
                if m.group(2) in DECL: consts[m.group(1)]=DECL[m.group(2)]
            loads={}
            for m in re.finditer(r'var ([A-Za-z_]\w*)\s*:?=\s*load\("res://([^"]+\.gd)"\)',t):
                if m.group(2) in DECL: loads[m.group(1)]=DECL[m.group(2)]
            binding={}
            for m in re.finditer(r'var ([A-Za-z_]\w*)\s*:?=\s*([A-Za-z_]\w*)\.new\(',t):
                v,c=m.group(1),m.group(2)
                if c in consts: binding[v]=consts[c]
                elif c in loads: binding[v]=loads[c]
            o=t
            for v,rel in binding.items():
                fm,vm=decl_maps(rel)
                for old,new in list(fm.items())+list(vm.items()):
                    t=re.sub(r'(?<![A-Za-z0-9_])'+re.escape(v)+r'\.'+re.escape(old)+r'(?![A-Za-z0-9_])',f"{v}.{new}",t)
            if t!=o:
                open(p,"w",encoding="utf-8",newline="").write(t)
                changed.append(p)
print("binding-synced:",len(changed))
for c in changed: print(" ",c)
