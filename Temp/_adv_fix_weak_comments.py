import re,sys
sys.path.insert(0,"Temp")
from _adv_cn2 import cn
FILES=["AdventureMgr","AdventureModelDefine","AdventureService","Module","NullAdventureService","WalkLogic","WorldHosts","WorldInput","WorldInputView","WorldLoader","WorldLogic","WorldView","MapDocument","MapGenJob","MapGenerator","BigMapMarkers","BigMapPan","FogMinimapLayer","MiniMapMarkers"]
for f in FILES:
    p=f"Assets/Scripts/Adventure/{f}.gd"
    lines=open(p,encoding="utf-8").read().split("\n")
    out=[]
    for i,l in enumerate(lines):
        m=re.match(r'^(static |@\w+\s+)?(func|var|const|signal)\s+([A-Za-z_]\w*)',l)
        if m and out and re.match(r'^\s*# .* \.$',out[-1]) and re.search(r'[A-Za-z]',out[-1]):
            nm=m.group(3)
            if nm.startswith("fn_"): txt="回调: "+cn(nm[3:])
            elif nm.startswith("c_"): txt="常量: "+cn(nm[2:])
            elif m.group(2)=="const": txt="常量: "+cn(nm)
            elif m.group(2)=="signal": txt="信号: "+cn(nm)
            else: txt=cn(nm)
            out[-1]="# "+txt+" ."
        out.append(l)
    open(p,"w",encoding="utf-8",newline="").write("\n".join(out))
print("ok")
