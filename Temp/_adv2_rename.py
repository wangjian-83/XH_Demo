import os,re,json

ADV="Assets/Scripts/Adventure"
FILES=["world_hero_view","world_team_ledger","world_team_view",
"npc_brain","npc_dialogue_host","npc_speech","npc_world","world_npc_view",
"monster_brain","monster_scheduler","monster_world","world_enemy_growth",
"world_monster_bridge","world_monster_ledger","world_spawner",
"gather_node_store","interact_shapes","interaction_service","world_markers",
"world_object_store","world_object_view","path_task"]
INTER=["callable_provider","chest_provider","dig_provider","enter_provider",
"forest_tree_provider","gather_provider","interaction_gateway",
"interaction_provider","npc_talk_provider"]
PATHS=[f"{ADV}/{n}.gd" for n in FILES]+[f"{ADV}/interactions/{n}.gd" for n in INTER]
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv2_inv.json",encoding="utf-8")).items()}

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

def split_code(line):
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
            parts.append((True,buf));parts.append((False,line[i:]));buf="";break
        if ch=='"' or ch=="'":
            parts.append((True,buf));buf=ch;in_str=ch;i+=1;continue
        buf+=ch;i+=1
    if buf!="": parts.append((False,buf) if in_str else (True,buf))
    return parts

def build_maps(syms):
    funcs={};fields={};sigs={};consts={}
    for name,info in syms.items():
        k=info["kind"]
        if k=="func":
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
            if nw!=name: funcs[name]=nw
        elif k=="var":
            nw=name[1:] if name.startswith("_") else pas(name)
            if nw!=name: fields[name]=nw
        elif k=="signal":
            nw=pas(name)
            if nw!=name: sigs[name]=nw
        elif k=="const":
            if not name.isupper():
                nw=up(name)
                if nw!=name: consts[name]=nw
    # public funcs claim their names first; private colliding ones get Impl
    used=set()
    for old in sorted([o for o in funcs if not o.startswith("_")]):
        used.add(funcs[old])
    for old in sorted([o for o in funcs if o.startswith("_")]):
        nw=funcs[old]
        if nw in used: funcs[old]=nw+"Impl"
        else: used.add(nw)
    # field new-name colliding with a func new-name (exact case): suffix Val
    for old in list(fields.keys()):
        if fields[old] in used: fields[old]=fields[old]+"Val"
    return funcs,fields,sigs,consts

report={}
for rel in PATHS:
    src=rel
    if not os.path.exists(src):
        subdir="interactions/" if "/interactions/" in rel else ""
        src=f"Temp/_adv2_orig/{subdir}{os.path.basename(rel)}"
    lines=open(src,encoding="utf-8",newline="").read().replace("\r\n","\n").split("\n")
    funcs,fields,sigs,consts=build_maps(inv[rel])
    all_keys=sorted(set(funcs)|set(fields)|set(sigs)|set(consts),key=len,reverse=True)
    all_pat=re.compile(r'(?<![A-Za-z0-9_.])('+'|'.join(re.escape(k) for k in all_keys)+r')(?![A-Za-z0-9_])') if all_keys else None

    def map_tok(tok,params,locals_,shadow):
        if tok in params: return tok[1:] if tok.startswith("_") else tok
        if tok in locals_: return tok if tok.startswith("_") else "_"+tok
        if tok in fields:
            nw=fields[tok]
            return ("self."+nw) if nw in shadow else nw
        if tok in funcs: return funcs[tok]
        if tok in consts: return consts[tok]
        if tok in sigs: return sigs[tok]
        return tok

    def convert(chunk,params,locals_,shadow):
        if all_pat is None: return chunk
        return all_pat.sub(lambda mm: map_tok(mm.group(1),params,locals_,shadow),chunk)

    def convert_self(chunk):
        def rep(mm):
            tok=mm.group(1)
            if tok in fields: return "self."+fields[tok]
            if tok in funcs: return "self."+funcs[tok]
            return mm.group(0)
        return re.sub(r'self\.([A-Za-z_]\w*)',rep,chunk)

    i=0;out=[]
    while i<len(lines):
        l=lines[i]
        m=re.match(r'^(static\s+)?func\s+([A-Za-z_]\w*)\s*\(',l)
        if not m:
            segs=[]
            for code,ch in split_code(l):
                if code:
                    ch=convert_self(ch)
                    ch=convert(ch,set(),set(),set())
                segs.append(ch)
            out.append("".join(segs));i+=1;continue
        sig=[l];depth=l.count("(")-l.count(")")
        j=i
        while depth>0 and j+1<len(lines):
            j+=1;sig.append(lines[j]);depth+=lines[j].count("(")-lines[j].count(")")
        sigtext="\n".join(sig)
        k=j+1;body=[]
        while k<len(lines):
            bl=lines[k]
            if bl.strip()=="":
                body.append(bl);k+=1;continue
            if not bl.startswith(("\t"," ")):
                break
            body.append(bl);k+=1
        bodytext="\n".join(body)
        pm=re.search(r'\((.*)\)',sigtext,re.S)
        params=set()
        if pm:
            for part in re.split(r',(?![^()\[\]{}]*[\)\]\}])',pm.group(1)):
                p=part.strip().split(":")[0].split("=")[0].strip()
                if re.match(r'^[A-Za-z_]\w*$',p): params.add(p)
        locals_=set()
        for mm in re.finditer(r'^\s*var\s+([A-Za-z_]\w*)',bodytext,re.M): locals_.add(mm.group(1))
        for mm in re.finditer(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b',bodytext,re.M): locals_.add(mm.group(1))
        # shadow on NEW names
        shadow=set()
        for p in params: shadow.add(p[1:] if p.startswith("_") else p)
        for n in locals_: shadow.add(n if n.startswith("_") else "_"+n)
        newbody=[]
        for bl in bodytext.split("\n"):
            segs=[]
            for code,ch in split_code(bl):
                if code:
                    ch=convert_self(ch)
                    ch=convert(ch,params,locals_,shadow)
                segs.append(ch)
            newbody.append("".join(segs))
        segs=[]
        for code,ch in split_code(sigtext):
            if code:
                ch=convert(ch,params,locals_,shadow)
            segs.append(ch)
        out.extend("".join(segs).split("\n"))
        out.extend("\n".join(newbody).split("\n"))
        i=k
    text2="\n".join(out)
    base=os.path.basename(rel)[:-3]
    subdir="interactions/" if "/interactions/" in rel else ""
    newrel=f"{ADV}/{subdir}{pas(base)}.gd"
    os.makedirs("Temp/_adv2_out",exist_ok=True)
    open("Temp/_adv2_out/"+pas(base)+".gd","w",encoding="utf-8",newline="\n").write(text2)
    report[rel]={"new":newrel,"func":len(funcs),"var":len(fields),"signal":len(sigs),"const":len(consts)}
json.dump(report,open("Temp/_adv2_rename_report.json","w",encoding="utf-8"),ensure_ascii=False,indent=1)
for p,r in report.items():
    print(os.path.basename(p),"->",os.path.basename(r["new"]),"f",r["func"],"v",r["var"],"s",r["signal"],"c",r["const"])
