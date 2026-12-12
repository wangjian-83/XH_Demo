import re,sys
sys.path.insert(0,"Temp")
from _adv_comment_gen import cn,condense
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
for f in FILES:
    p=f"Assets/Scripts/Adventure/{f}.gd"
    lines=open(p,encoding="utf-8").read().split("\n")
    out=[]
    i=0
    # 文件头注: 若开头有注释块则压成一句
    if lines and lines[0].startswith("##"):
        b=[]
        while i<len(lines) and lines[i].startswith("##"):
            b.append(lines[i]); i+=1
        c=condense(b)
        if c: out.append("# "+c+" .")
    elif lines and lines[0].startswith("#"):
        pass
    while i<len(lines):
        l=lines[i]
        m=re.match(r'^(static |@\w+\s+)?(func|var|const|signal)\s+([A-Za-z_]\w*)',l)
        if not m:
            out.append(l); i+=1; continue
        j=len(out)-1; block=[]
        while j>=0 and re.match(r'^\s*#',out[j]) and not re.match(r'^\s*#region|^\s*#endregion',out[j]):
            block.insert(0,out[j]); j-=1
        if block:
            out=out[:j+1]
            c=condense(block)
            if c: out.append("# "+c+" .")
        else:
            kind=m.group(2); nm=m.group(3); ind=m.group(1) or ""
            if kind=="var" and ind.startswith("@onready"):
                c=cn(nm)+"节点"
            elif nm.startswith("fn_"):
                c="回调: "+cn(nm[3:])
            elif nm.startswith("c_"):
                c="常量: "+cn(nm[2:])
            elif kind=="const":
                c="常量: "+cn(nm)
            elif kind=="signal":
                c="信号: "+cn(nm)
            else:
                c=cn(nm)
            out.append("# "+c+" .")
        out.append(l); i+=1
    open(p,"w",encoding="utf-8",newline="").write("\n".join(out))
print("done")
