import re
W={"adventure":"冒险","mgr":"管理器","service":"服务","model":"模型","define":"定义","module":"模块","null":"空","walk":"行走","logic":"逻辑","world":"世界","hosts":"宿主","input":"输入","view":"视图","loader":"装载器","map":"地图","document":"文档","gen":"生成","job":"任务","generator":"生成器","big":"大","small":"小","mini":"小","markers":"标记","pan":"平移","fog":"迷雾","minimap":"小地图","layer":"层","cell":"格","cells":"格","hero":"英雄","team":"队伍","npc":"NPC","monster":"怪物","battle":"战斗","object":"物件","objects":"物件","store":"仓库","stream":"流式","weather":"天气","rain":"雨","snow":"雪","cloud":"云","flash":"闪电","typhoon":"台风","disaster":"天灾","fish":"鱼","bird":"鸟","clock":"时钟","grid":"网格","sim":"模拟","snapshot":"快照","env":"环境","bridge":"桥","dig":"挖掘","glow":"光晕","xray":"透视","hud":"HUD","bar":"栏","bottom":"底","top":"顶","button":"按钮","panel":"面板","toggle":"开关","label":"标签","title":"标题","shop":"商店","bag":"背包","craft":"制造","quest":"任务","tracker":"追踪","detail":"详情","chat":"聊天","popup":"弹窗","debug":"调试","settings":"设置","stick":"摇杆","joystick":"摇杆","avatar":"头像","role":"角色","badge":"徽章","portrait":"立绘","token":"棋子","sprite":"精灵","sprites":"精灵","layer":"层","texture":"贴图","image":"图像","material":"材质","shader":"着色","scene":"场景","center":"中心","other":"其他","ui":"界面","range":"范围","edge":"边界","overlay":"覆盖层","active":"激活","image":"图像","texture":"贴图","arrival":"到达","msec":"毫秒","turn":"回合","move":"移动","blocked":"受阻","direct":"直接","walking":"行走","camera":"镜头","zoom":"缩放","pending":"待处理","encounter":"遭遇","id":"编号","weather":"天气","allowed":"允许","intro":"开场","exit":"退出","charge":"蓄力","speed":"速度","px":"像素","facing":"朝向","stun":"眩晕","until":"直到","minute":"分钟","tint":"色调","moving":"移动中","walk":"行走","last":"最后","pos":"位置","def":"定义","local":"本地","rect":"矩形","points":"点位","hip":"胯部","rig":"骨架","soft":"柔和","shadow":"阴影","glow":"光晕","name":"名字","ground":"地面","point":"点","sprite":"精灵","path":"路径","arrival":"到达","listen":"监听","resume":"恢复","restore":"恢复","take":"取","set":"设置","get":"取","has":"是否有","is":"是否","on":"当","of":"的","to":"到","by":"按","from":"从","for":"用于","add":"添加","remove":"移除","clear":"清空","reset":"重置","refresh":"刷新","update":"更新","rebuild":"重建","build":"构建","create":"创建","start":"开始","stop":"停止","finish":"完成","setup":"装配","teardown":"拆除","bind":"绑定","unbind":"解绑","apply":"应用","sync":"同步","reveal":"揭示","explore":"探索","explored":"已探索","import":"导入","export":"导出","restore":"恢复","save":"保存","load":"加载","open":"打开","close":"关闭","toggle":"切换","switch":"切换","control":"控制","target":"目标","delay":"延迟","stop":"停止","new":"新建","timestamp":"时间戳","intact":"完好","starts":"起点","seeds":"种子","generate":"生成","async":"异步","progress":"进度","status":"状态","result":"结果","report":"报告","settlement":"村落","rects":"矩形集","mine":"矿","spacing":"间距","zone":"区域","group":"组","groups":"组","tuning":"调参","options":"选项","world":"世界","free":"自由","pass":"通行","passages":"通道","gate":"门","neighbors":"邻格","around":"周围","bounds":"边界","bounded":"有界","block":"块","shift":"位移","terrain":"地形","forest":"森林","hash":"哈希","tree":"树","water":"水","deep":"深","scan":"扫描","begin":"开始","step":"步进","window":"窗口","search":"搜索","visible":"可见","view":"视图","anchor":"锚点","iso":"等距","camera":"镜头","hero":"英雄","local":"本地","px":"像素","walk":"行走","amount":"量","phase":"相位","pose":"姿态","angle":"角度","leg":"腿","body":"身体","bob":"起伏","lift":"抬起","swing":"摆动","facing":"朝向","dir":"方向","npcs":"NPC","enemies":"敌人","enemy":"敌人","town":"城镇","objects":"物件","object":"物件","by":"按","id":"编号","special":"特殊","road":"道路","river":"河流","lake":"湖","mountain":"山","ridge":"山脊","player":"玩家","players":"玩家","room":"房间","mode":"模式","hud":"HUD","view":"视图","chat":"聊天","text":"文本","content":"内容","fixed":"固定","dynamic":"动态","level":"等级","base":"基础","growth":"成长","enabled":"开关","exp":"经验","per":"每","total":"总数","current":"当前","max":"最大","value":"值","count":"数量","index":"索引","key":"键","data":"数据","type":"类型","shape":"形状","shapes":"形状表","footprint":"占地","footprints":"占地","mass":"山石","blocked":"受阻","blocked":"受阻"}
def words(n):
    n=n.lstrip("_")
    parts=re.split(r'_|(?<=[a-z0-9])(?=[A-Z])',n)
    return [p.lower() for p in parts if p]
def cn(n):
    ws=words(n)
    if not ws: return n
    out=[]
    for w in ws:
        if w in W: out.append(W[w])
        else: out.append(w)
    s="".join(out)
    return s
def condense(block):
    txt=""
    for l in block:
        s=re.sub(r'^\s*#+\s?','',l).strip()
        if not s: continue
        if s.startswith("region") or s.startswith("endregion"): continue
        if txt: txt+=", "
        txt+=s
    for sep in ("。","；",";"):
        if sep in txt: txt=txt.split(sep)[0]
    txt=txt.rstrip("。，,；;.").replace("、",",")
    txt=txt.replace("“","").replace("”","").replace("：",",")
    return txt
