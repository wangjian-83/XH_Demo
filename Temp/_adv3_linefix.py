import os,re,json,subprocess

GODOT=r"C:/Godot_v4.5.2-stable_win64/Godot_v4.5.2-stable_win64_console.exe"
PROJ="E:/GodotProject/WebGameGD/XunHuanGD"
ACR={"ui":"UI","ai":"AI","npc":"Npc","hud":"Hud","id":"Id","hp":"Hp","mp":"Mp","rp":"Rp",
"fps":"Fps","ttl":"Ttl","aoe":"Aoe","json":"Json","http":"Http","url":"Url","dbg":"Dbg",
"lod":"Lod","fx":"Fx","sfx":"Sfx","bgm":"Bgm","cpu":"Cpu","gpu":"Gpu","uuid":"Uuid"}
def pas(n):
    return "".join(ACR.get(p.lower(),p[:1].upper()+p[1:]) for p in n.split("_") if p)
ENGINE={"_ready","_process","_physics_process","_input","_unhandled_input","_gui_input",
"_notification","_init","_static_init","_enter_tree","_exit_tree","_draw","_to_string",
"_get","_set","_get_property_list","_validate_property","_property_can_revert"}
def load_maps(path):
    m={}
    try: inv=json.load(open(path,encoding="utf-8"))
    except OSError: return m
    for rel,syms in inv.items():
        for name,info in syms.items():
            if info.get("kind")!="func": continue
            if name in ENGINE: continue
            nw=pas(name.lstrip("_"))
            if nw!=name: m.setdefault(name,set()).add(nw)
    return m
maps={}
for p in ("Temp/_adv2_inv.json","Temp/_adv3_inv.json"):
    for k,v in load_maps(p).items(): maps.setdefault(k,set()).update(v)

def run_smoke():
    try:
        r=subprocess.run([GODOT,"--headless","--path",PROJ,"res://tests/_bird_depth_probe.tscn"],
            capture_output=True,text=True,timeout=240,encoding="utf-8",errors="ignore")
        return r.stdout+r.stderr
    except subprocess.TimeoutExpired as e:
        out=(e.stdout or "")+(e.stderr or "")
        if isinstance(out,(bytes,bytearray)): out=out.decode("utf-8","ignore")
        return out

for rnd in range(1,15):
    log=run_smoke()
    lines=log.split("\n")
    errs=[]
    for i,l in enumerate(lines):
        m=re.search(r"Nonexistent function '([A-Za-z_]\w*)",l)
        if not m: continue
        old=m.group(1)
        spot=None
        for j in range(i,min(i+8,len(lines))):
            fm=re.search(r"\(res://([^:]+\.gd):(\d+)\)",lines[j])
            if fm: spot=(fm.group(1),int(fm.group(2)));break
        if spot: errs.append((old,spot[0],spot[1]))
    fixed=[]
    for old,rel,ln in errs:
        cands=maps.get(old)
        if not cands: continue
        if len(cands)>1: continue
        new=next(iter(cands))
        p=os.path.join(PROJ,rel)
        try: src=open(p,encoding="utf-8",errors="ignore").read().split("\n")
        except OSError: continue
        if ln<1 or ln>len(src): continue
        o=src[ln-1]
        line=re.sub(r'\.'+re.escape(old)+r'\(','.'+new+'(',o)
        line=line.replace('"'+old+'"','"'+new+'"')
        if line!=o:
            src[ln-1]=line
            open(p,"w",encoding="utf-8",newline="").write("\n".join(src))
            fixed.append((rel,ln,old,new))
    fails=[l.strip() for l in lines if l.strip().startswith("FAIL")]
    print(f"round {rnd}: runtime-errors {len(errs)}, lines fixed {len(fixed)}, FAILs {len(fails)}")
    for f in fixed[:10]: print("   ",f)
    if not fixed:
        for f in fails[:10]: print("  FAIL:",f[:120])
        break
