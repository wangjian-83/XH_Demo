import re
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
for new in FILES:
    p=f"Assets/Scripts/Adventure/{new}.gd"
    t=open(p,encoding="utf-8").read()
    lines=t.split("\n")
    i=0
    out=[]
    while i<len(lines):
        l=lines[i]
        m=re.match(r'^(static )?func ([A-Za-z_]\w*)\s*\(',l)
        if not m:
            out.append(l); i+=1; continue
        # gather signature until matching close paren
        sig=[l]; depth=l.count("(")-l.count(")")
        j=i
        while depth>0 and j+1<len(lines):
            j+=1; sig.append(lines[j]); depth+=lines[j].count("(")-lines[j].count(")")
        sigtext="\n".join(sig)
        pm=re.search(r'\((.*)\)',sigtext,re.S)
        params=pm.group(1)
        # body range
        k=j+1
        end=len(lines)
        while k<len(lines):
            if re.match(r'^(static |func |var |const |signal |@|class_name|extends|enum )',lines[k]) or re.match(r'^##',lines[k]):
                end=k; break
            k+=1
        body="\n".join(lines[j+1:end])
        names=re.findall(r'(?:^|,)\s*([A-Za-z_]\w*)\s*(?::|=|,|$)', params)
        changed=False
        for nm in names:
            if not nm.startswith("_"): continue
            pub=nm[1:]
            if not pub: continue
            if re.search(r'(?<![\w.])'+re.escape(nm)+r'(?!\w)',body):
                sigtext=re.sub(r'(?<![\w.])'+re.escape(nm)+r'(?!\w)',pub,sigtext)
                body=re.sub(r'(?<![\w.])'+re.escape(nm)+r'(?!\w)',pub,body)
                changed=True
        lines=lines[:i]+sigtext.split("\n")+lines[j+1:end]+lines[end:]
        i=i+len(sigtext.split("\n"))+ (end-(j+1))
        if changed: pass
    open(p,"w",encoding="utf-8",newline="").write("\n".join(lines))
print("done")
