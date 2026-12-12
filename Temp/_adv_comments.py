import re,os,sys
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
NAME_CN={}
def cn(name):
    if name in NAME_CN: return NAME_CN[name]
    # fallback: strip leading underscore, keep as-is
    return name.lstrip("_")
def condense(comment_lines):
    txt=""
    for l in comment_lines:
        s=re.sub(r'^\s*#+\s?','',l).strip()
        if not s: continue
        if s.startswith("region") or s.startswith("endregion"): continue
        if txt: txt+=", "
        txt+=s
    txt=txt.strip()
    # cut at first sentence boundary
    for sep in ("。","；",";"):
        if sep in txt: txt=txt.split(sep)[0]
    txt=txt.rstrip("。，,；;.")
    txt=re.sub(r'[“”"]','',txt)
    return txt
for f in FILES:
    p=f"Assets/Scripts/Adventure/{f}.gd"
    lines=open(p,encoding="utf-8").read().split("\n")
    out=[]
    i=0
    # file header: first comment block
    while i<len(lines):
        l=lines[i]
        m=re.match(r'^(static |@\w+\s+)?(func|var|const|signal)\s+([A-Za-z_]\w*)',l)
        if not m:
            out.append(l); i+=1; continue
        # collect preceding comment block in out
        j=len(out)-1; block=[]
        while j>=0 and re.match(r'^\s*#',out[j]) and not re.match(r'^\s*#region|^\s*#endregion',out[j]):
            block.insert(0,out[j]); j-=1
        if block:
            out=out[:j+1]
            c=condense(block)
            if c: out.append("# "+c+" .")
        else:
            kind=m.group(2); nm=m.group(3)
            out.append("# "+cn(nm)+" .")
        out.append(l); i+=1
    open(p,"w",encoding="utf-8",newline="").write("\n".join(out))
print("done")
