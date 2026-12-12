import re,sys
sys.path.insert(0,"Temp")
from _adv_comment_gen import cn,condense

B2=["WorldHeroView","WorldTeamLedger","WorldTeamView","NpcBrain","NpcDialogueHost","NpcSpeech",
"NpcWorld","WorldNpcView","MonsterBrain","MonsterScheduler","MonsterWorld","WorldEnemyGrowth",
"WorldMonsterBridge","WorldMonsterLedger","WorldSpawner","GatherNodeStore","InteractShapes",
"InteractionService","WorldMarkers","WorldObjectStore","WorldObjectView","PathTask"]
B2I=["CallableProvider","ChestProvider","DigProvider","EnterProvider","ForestTreeProvider",
"GatherProvider","InteractionGateway","InteractionProvider","NpcTalkProvider"]
B3=["BirdBrain","BirdFlyFx","BirdLayer","BirdPath","DigGlowLayer","DisasterLayer","FishJumpFx",
"FishLayer","FishSpotMarker","FishingRig","FishingRules","MusicRegionLayer","ObjectStreamLayer",
"WeatherLayer","WorldDigLedger","WorldDigView","WorldBattleBridge","WorldEnvBridge",
"WorldEventRuntime","WorldHudBridge","RunSnapshot","WorldSnapshot"]
B3S=["WorldSim","WorldSimCodec","WorldSimModelDefine"]

PATHS=[f"Assets/Scripts/Adventure/{f}.gd" for f in B2+B3]
PATHS+=[f"Assets/Scripts/Adventure/interactions/{f}.gd" for f in B2I]
PATHS+=[f"Assets/Scripts/Adventure/sim/{f}.gd" for f in B3S]

for p in PATHS:
    lines=open(p,encoding="utf-8").read().split("\n")
    out=[]
    i=0
    # 文件头注: extends 之后的 ## 块压成一句（紧跟非声明时保留原位）
    hdr=0
    if lines and lines[0].startswith("class_name"):
        out.append(lines[0]); hdr=1
    if hdr<len(lines) and lines[hdr].startswith("extends"):
        out.append(lines[hdr]); i=hdr+1
        # 跳过紧跟的空行与 ## 块：压成一句放回
        j=i
        blanks=[]
        while j<len(lines) and lines[j].strip()=="":
            blanks.append(lines[j]); j+=1
        if j<len(lines) and lines[j].startswith("##"):
            blk=[]
            while j<len(lines) and lines[j].startswith("##"):
                blk.append(lines[j]); j+=1
            out.extend(blanks)
            c=condense(blk)
            if c: out.append("# "+c+" .")
            i=j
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
print("done",len(PATHS))
