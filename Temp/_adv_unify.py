import os,re
ADV="Assets/Scripts/Adventure"
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
def pas(n): return "".join(p[:1].upper()+p[1:] for p in n.split("_") if p)
dec=[]
for new in FILES:
    p=f"{ADV}/{new}.gd"
    t=open(p,encoding="utf-8").read()
    lines=t.split("\n")
    i=0
    while i<len(lines):
        m=re.match(r'^(static )?var ([A-Za-z_]\w*)\b',lines[i])
        if not m:
            i+=1; continue
        name=m.group(2); base=name.lstrip("_")
        # block end
        end=len(lines); k=i+1
        while k<len(lines):
            l=lines[k]
            if l and not l[0].isspace() and re.match(r'^(var |static |func |const |signal |@|class_name|extends|enum )',l):
                end=k; break
            k+=1
        body="\n".join(lines[:i]+lines[end:])
        forms={"lower":base,"pascal":pas(base),"under":"_"+base}
        counts={}
        for key,val in forms.items():
            counts[key]=len(re.findall(r'(?<![\w])'+re.escape(val)+r'(?!\w)',body))
        # choose dominant among non-zero, prefer pascal/lower over under
        best=None
        for key in ("pascal","lower","under"):
            if counts[key]>0 and (best is None or counts[key]>counts[best]):
                best=key
        if best is None:
            i=end if end>i+1 else i+1; continue
        target=forms[best]
        if target==name:
            i=end if end>i+1 else i+1; continue
        for x in range(i,end):
            lines[x]=re.sub(r'(?<![\w.])'+re.escape(name)+r'(?!\w)',target,lines[x])
        # also fix stray other forms inside block (e.g. lowerCamel usage inside getter)
        for x in range(i,end):
            for key,val in forms.items():
                if val!=target:
                    lines[x]=re.sub(r'(?<![\w.])'+re.escape(val)+r'(?!\w)',target,lines[x])
        dec.append((new,name,"->",target,counts))
        i=end if end>i+1 else i+1
    open(p,"w",encoding="utf-8",newline="").write("\n".join(lines))
for d in dec: print(d)
print("total",len(dec))
