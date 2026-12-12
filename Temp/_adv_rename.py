import os,re,json

ROOT=os.getcwd().replace("\\","/")
ADV="Assets/Scripts/Adventure"
FILES=["adventure_mgr","adventure_model_define","adventure_service","module","null_adventure_service","walk_logic","world_hosts","world_input","world_input_view","world_loader","world_logic","world_view","map_document","map_gen_job","map_generator","big_map_markers","big_map_pan","fog_minimap_layer","mini_map_markers"]
inv=json.load(open("Temp/_adv_inv.json",encoding="utf-8"))
inv={k.replace("\\","/"):v for k,v in inv.items()}

ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp","fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url","dbg":"Dbg","lod":"Lod","fx":"Fx","sfx":"Sfx","bgm":"Bgm","cpu":"Cpu","gpu":"Gpu","uuid":"Uuid"}
def pas(n):
    if not n: return n
    parts=[p for p in n.split("_") if p!=""]
    out=""
    for p in parts:
        lp=p.lower()
        if lp in ACR: out+=ACR[lp]
        else: out+=p[:1].upper()+p[1:]
    return out
def up(n):
    return re.sub(r'(?<=[a-z0-9])(?=[A-Z])','_',n).upper()

ENGINE={"func":("_ready","_process","_physics_process","_input","_unhandled_input","_gui_input","_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string")}

def split_line(line):
    parts=[];i=0;n=len(line);buf="";in_str=None
    while i<n:
        ch=line[i]
        if in_str:
            buf+=ch
            if ch=="\\":
                if i+1<n: buf+=line[i+1];i+=2;continue
            elif ch==in_str:
                parts.append((False,buf));buf="";in_str=None
            i+=1;continue
        if ch=="#":
            parts.append((True,buf));parts.append((False,line[i:]));break
        if ch=='"':
            parts.append((True,buf));buf='"';in_str='"';i+=1;continue
        buf+=ch;i+=1
    if buf!="": parts.append((False,buf) if in_str else (True,buf))
    return parts

def repl_line(line, pairs, after_dot=False):
    parts=split_line(line); out=[]
    for code,ch in parts:
        if code:
            for a,b in pairs:
                if after_dot:
                    ch=re.sub(r'(?<![A-Za-z0-9_])'+re.escape(a)+r'(?![A-Za-z0-9_])', b, ch)
                else:
                    ch=re.sub(r'(?<![A-Za-z0-9_.])'+re.escape(a)+r'(?![A-Za-z0-9_])', b, ch)
        out.append(ch)
    return "".join(out)

def file_maps(path):
    syms=inv[path]
    funcs={}; vars_={}; signals={}; consts={}
    for name,info in syms.items():
        kind=info["kind"]
        if kind=="func":
            if name in ENGINE["func"]: continue
            nw=pas(name)
            if nw!=name: funcs[name]=nw
        elif kind=="var":
            if name.startswith("_"):
                nw=name[1:]
                if nw: vars_[name]=nw
            else:
                if info["ext_files"]>0:
                    nw=pas(name)
                    if nw!=name: vars_[name]=nw
        elif kind=="signal":
            nw=pas(name)
            if nw!=name: signals[name]=nw
        elif kind=="const":
            if name.isupper(): continue
            nw=up(name)
            if nw!=name: consts[name]=nw
    return funcs,vars_,signals,consts

report={}
for base in FILES:
    rel=f"{ADV}/{base}.gd"
    text=open(rel,encoding="utf-8",newline="").read().replace("\r\n","\n")
    funcs,vars_,sigs,consts=file_maps(rel)
    # top-level pairs: bare token
    pairs=list(funcs.items())+list(vars_.items())+list(sigs.items())+list(consts.items())
    # local prefix pass first (collect per function, original names)
    lines=text.split("\n")
    starts=[i for i,l in enumerate(lines) if re.match(r'^(static )?func ',l)]+[len(lines)]
    for k in range(len(starts)-1):
        s,e=starts[k],starts[k+1]
        body="\n".join(lines[s:e])
        names=set()
        for m in re.finditer(r'\bvar\s+([A-Za-z_]\w*)', body):
            names.add(m.group(1))
        for m in re.finditer(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b', body, re.M):
            names.add(m.group(1))
        for m in re.finditer(r'func\s+\w+\s*\(([^)]*)\)', body):
            for part in m.group(1).split(","):
                p=part.strip().split(":")[0].strip()
                if re.match(r'^[A-Za-z_]\w*$',p): names.add(p)
        loc={n:"_"+n for n in names if not n.startswith("_")}
        locpairs=list(loc.items())
        for i in range(s,e):
            if lines[i].strip().startswith("#"): continue
            lines[i]=repl_line(lines[i], locpairs, after_dot=False)
    text="\n".join(lines)
    # top-level rename (bare + self.)
    for i,l in enumerate(lines):
        pass
    text=text.replace("\r\n","\n")
    # rename top-level with code-safe per line
    lines=text.split("\n")
    for i,l in enumerate(lines):
        if l.strip().startswith("#"): continue
        lines[i]=repl_line(l,pairs,after_dot=False)
    text="\n".join(lines)
    for a,b in pairs:
        text=text.replace("self."+a, "self."+b)
    newbase=pas(base)
    newrel=f"{ADV}/{newbase}.gd"
    open(f"Temp/_adv_new_{newbase}.gd","w",encoding="utf-8",newline="\n").write(text)
    report[rel]={"new":newrel,"func":len(funcs),"var":len(vars_),"signal":len(sigs),"const":len(consts)}
print(json.dumps(report,ensure_ascii=False,indent=1))
