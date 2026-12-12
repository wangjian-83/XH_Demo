import os,re,json
ADV="Assets/Scripts/Adventure"
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
inv={k.replace("\\","/"):v for k,v in json.load(open("Temp/_adv_inv.json",encoding="utf-8")).items()}
oldmap={"AdventureMgr":"adventure_mgr","AdventureModelDefine":"adventure_model_define","AdventureService":"adventure_service","Module":"module","NullAdventureService":"null_adventure_service","WalkLogic":"walk_logic","WorldHosts":"world_hosts","WorldInput":"world_input","WorldInputView":"world_input_view","WorldLoader":"world_loader","WorldLogic":"world_logic","WorldView":"world_view","MapDocument":"map_document","MapGenJob":"map_gen_job","MapGenerator":"map_generator","BigMapMarkers":"big_map_markers","BigMapPan":"big_map_pan","FogMinimapLayer":"fog_minimap_layer","MiniMapMarkers":"mini_map_markers"}
def pas(n):
    return "".join(p[:1].upper()+p[1:] for p in n.split("_") if p)
report={}
for new in FILES:
    p=f"{ADV}/{new}.gd"
    t=open(p,encoding="utf-8").read()
    invf=inv.get(f"{ADV}/{oldmap[new]}.gd",{})
    lines=t.split("\n")
    # collect class-level underscore vars
    fixes=[]
    for i,l in enumerate(lines):
        m=re.match(r'^(static )?var (_[A-Za-z]\w*)\b',l)
        if not m: continue
        un=m.group(2); base=un[1:]
        info=invf.get(base) or invf.get(un)
        if info and info["kind"]=="var":
            target=pas(base) if (not base.startswith("_") and info["ext_files"]>0) else base
        else:
            target=base
        # verify uses
        txt="\n".join(lines)
        if re.search(r'(?<![\w.])'+re.escape(base)+r'(?!\w)',txt) and target==base: pass
        fixes.append((i,un,target))
    # group property blocks: replace from decl until next col-0 non-continuation line
    for i,un,target in fixes:
        j=i
        end=len(lines)
        k=i+1
        while k<len(lines):
            if re.match(r'^[^\t ].*\S', lines[k]) and not lines[k].startswith(" "):
                # column 0 line -> next declaration
                if k>i+0 and (lines[k].startswith("var ") or lines[k].startswith("static ") or lines[k].startswith("func ") or lines[k].startswith("@") or lines[k].startswith("const ") or lines[k].startswith("signal ") or lines[k].startswith("class_name") or lines[k].startswith("extends") or lines[k].startswith("enum ") or lines[k].startswith("##") or lines[k].startswith("#")):
                    end=k; break
            k+=1
        for x in range(i,end):
            lines[x]=re.sub(r'(?<![\w.])'+re.escape(un)+r'(?!\w)', target, lines[x])
        report.setdefault(new,[]).append((un,target))
    open(p,"w",encoding="utf-8",newline="").write("\n".join(lines))
for k,v in report.items():
    if v: print(k,v)
