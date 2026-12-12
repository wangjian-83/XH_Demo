import re
W2={"size":"尺寸","w":"宽度","h":"高度","root":"根","clip":"裁剪","pairs":"配对","capability":"能力","capabilities":"能力","tile":"瓦片","tilew":"瓦宽","tileh":"瓦高","neutral":"中立","fill":"填充","spawn":"刷出","ring":"环","heroes":"英雄","path":"路径","draworder":"绘制顺序","events":"事件","refs":"引用","ref":"引用","ready":"就绪","notification":"通知","at":"在","request":"请求","requested":"请求","teleport":"传送","back":"返回","character":"选人","interact":"交互","cancel":"取消","controller":"控制器","loaded":"已装载","min":"最小","max":"最大","map":"地图","instance":"实例","live":"运行","staticinit":"初始化","host":"宿主","items":"条目","status":"状态","options":"选项","open":"打开","step":"步进","clock":"时钟","grid":"网格","dig":"挖掘","tuning":"调参","zone":"区域","land":"陆地","sea":"海","noise":"噪声","fbm":"分形噪声","seed":"种子","starting":"起点","starts":"起点","intact":"完好","settlement":"村落","rects":"矩形","npc":"NPC","npcs":"NPC","of":"的","by":"按","id":"编号","def":"定义","local":"本地","rect":"矩形","pos":"位置","px":"像素","facing":"朝向","dir":"方向","amount":"量","phase":"相位","pose":"姿态","angle":"角度","leg":"腿","body":"身体","bob":"起伏","lift":"抬起","swing":"摆动","stun":"眩晕","tint":"色调","until":"直到","minute":"分钟","encounter":"遭遇","pending":"待处理","turn":"回合","move":"移动","moving":"移动中","blocked":"受阻","direct":"直接","walking":"行走","camera":"镜头","zoom":"缩放","active":"激活","arrival":"到达","msec":"毫秒","stick":"摇杆","joystick":"摇杆","button":"按钮","panel":"面板","bar":"栏","bottom":"底栏","title":"标题","label":"标签","toggle":"开关","team":"队伍","slot":"槽位","edit":"编辑","ai":"AI","hud":"HUD","ui":"界面","scene":"场景","center":"中心","other":"其他","weather":"天气","rain":"雨","snow":"雪","cloud":"云","flash":"闪电","typhoon":"台风","fog":"迷雾","mini":"小","minimap":"小地图","big":"大","markers":"标记","overlay":"覆盖层","edge":"边界","range":"范围","image":"图像","texture":"贴图","material":"材质","sprite":"精灵","token":"棋子","glow":"光晕","xray":"透视","layer":"层","group":"组","groups":"组","object":"物件","objects":"物件","store":"仓库","stream":"流式","monster":"怪物","battle":"战斗","rounds":"回合","settlement":"村落","cells":"格","cell":"格","units":"单位","unit":"单位","name":"名字","names":"名字","buff":"增益","item":"物品","quest":"任务","shop":"商店","bag":"背包","craft":"制造","make":"制作","recipe":"配方","recipes":"配方","audio":"音频","volume":"音量","prefs":"偏好","pref":"偏好"}
def words(n):
    n=n.lstrip("_")
    parts=re.split(r'_|(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])',n)
    return [p.lower() for p in parts if p]
def cn(n):
    ws=words(n)
    if not ws: return n
    out=[]
    for w in ws:
        out.append(W2.get(w,w))
    return "".join(out)
