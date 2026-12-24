# -*- coding: utf-8 -*-
"""NPC AI 框架类图生成器（中文不 print 到控制台）"""
import os

OUT_SVG = r"E:/GodotProject/WebGameGD/XunHuanGD/docs/NPC_AI框架类图_2026-12-20.svg"
W, H = 1564, 1210
TOP = 92


def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            .replace('"', "&quot;"))


def box_h(n_lines):
    return 44 + n_lines * 15.5 + 10


def rect(x, y, w, h, title, lines, kind="class"):
    colors = {
        "class": ("#ffffff", "#2f4f6f", "#eaf2fb"),
        "plan":  ("#fffdf2", "#9a7b2f", "#fdf6dd"),
        "base":  ("#f4f4f7", "#5a5a6a", "#e8e8ee"),
        "data":  ("#f4fbf4", "#2f6f4f", "#e4f3e6"),
    }
    fill, stroke, hdr = colors.get(kind, colors["class"])
    o = []
    o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="{fill}" stroke="{stroke}" stroke-width="1.6"/>')
    o.append(f'<rect x="{x}" y="{y}" width="{w}" height="28" rx="6" fill="{hdr}" stroke="{stroke}" stroke-width="1.6"/>')
    o.append(f'<rect x="{x}" y="{y+18}" width="{w}" height="12" fill="{hdr}"/>')
    o.append(f'<text x="{x+w/2}" y="{y+19}" text-anchor="middle" font-size="13" font-weight="bold" fill="{stroke}">{esc(title)}</text>')
    yy = y + 44
    for ln in lines:
        o.append(f'<text x="{x+10}" y="{yy}" font-size="11.5" fill="#222">{esc(ln)}</text>')
        yy += 15.5
    return "\n".join(o)


def path(pts, dashed=False, color="#335577", marker="arrow", width=1.6):
    d = "M " + " L ".join(f"{x},{y}" for x, y in pts)
    dash = ' stroke-dasharray="6 4"' if dashed else ""
    mk = f' marker-end="url(#{marker})"' if marker else ""
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}"{dash}{mk}/>'


def label(x, y, text, size=10.5, color="#335577", anchor="middle", bg=True):
    w = len(text) * size * 0.95
    o = []
    if bg:
        if anchor == "middle":
            rx = x - w / 2 - 3
        elif anchor == "start":
            rx = x - 3
        else:
            rx = x - w - 3
        o.append(f'<rect x="{rx}" y="{y-size-1}" width="{w+6}" height="{size+6}" fill="#ffffff" fill-opacity="0.92"/>')
    o.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-size="{size}" fill="{color}">{esc(text)}</text>')
    return "\n".join(o)


markers = """
<defs>
  <marker id="arrow" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">
    <path d="M0,0 L9,4.5 L0,9 z" fill="#335577"/>
  </marker>
  <marker id="arrowG" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">
    <path d="M0,0 L9,4.5 L0,9 z" fill="#2f6f4f"/>
  </marker>
  <marker id="arrowO" markerWidth="9" markerHeight="9" refX="8" refY="4.5" orient="auto">
    <path d="M0,0 L9,4.5 L0,9 z" fill="#9a7b2f"/>
  </marker>
  <pattern id="grid" width="24" height="24" patternUnits="userSpaceOnUse">
    <path d="M 24 0 L 0 0 0 24" fill="none" stroke="#e6e9ee" stroke-width="1"/>
  </pattern>
</defs>
"""

body = []
L = []

# ============ C0 底座 (x 24..250) ============
x0, w0 = 24, 226
body.append(rect(x0, TOP, w0, box_h(3), "Kernel / ModuleCatalog", [
    "启动装配模块、依赖排序",
    "ai 模块 deps=[data]",
    "data/aiSettings.json 开关",
], "base"))
y = TOP + box_h(3) + 20
body.append(rect(x0, y, w0, box_h(4), "Events 事件总线", [
    "Topics 常量表",
    "ROOM_ENTER_REQUESTED",
    "NPC_ENTERED_BUILDING / LEFT_BUILDING",
    "EMOTION_EVENT / NPC_TALK_REQUESTED",
], "base"))
y = y + box_h(4) + 20
body.append(rect(x0, y, w0, box_h(3), "DataMgr / DataSchema", [
    "内容表数据服务 / 编辑器字段定义",
    "emotions / npcs / npcSpeech",
    "dialogues / buildings / groups",
], "base"))
y = y + box_h(3) + 20
body.append(rect(x0, y, w0, box_h(3), "AIMgr / MemoryMgr", [
    "门面：Instance 永不为空",
    "Bind(真) / Unbind(空壳)",
    "IsLive() 判可用",
], "base"))

# ============ C1 AI 核心 (x 296..540) ============
x1, w1 = 296, 244
c1 = [
    ("AIService", [
        "行为树解释器 RunBtNode",
        "IntentFromDefinition",
        "子树 / 条件 / 黑板",
        "emotion.* 镜像进黑板",
        "ApplyEmotionEvent(actor,event,source)",
    ], "class"),
    ("EmotionModel", [
        "情绪纯计算层：4 通道",
        "事件增量 × 性格系数",
        "每分钟衰减 2.0",
    ], "class"),
    ("AILogic / NodeCatalog", [
        "条件算子 gt/eq/exists...",
        "业务条件表按 id 派发",
        "inRain / isNight / npcNear...",
    ], "class"),
    ("MemoryService（空实现）", [
        "Bias 恒 1.0 / Remember 写内存",
        "经 MemoryMgr 门面，D 阶段升级",
    ], "class"),
]
c1_pos = {}
cy = TOP
for title, lines, kind in c1:
    h = box_h(len(lines))
    c1_pos[title] = (cy, h)
    body.append(rect(x1, cy, w1, h, title, lines, kind))
    cy += h + 20

# ============ C2 NPC 世界 (x 600..860) ============
x2, w2 = 600, 260
c2 = [
    ("WorldView（世界主场景）", [
        "组合根：_process 帧调度",
        "内景开>30s 冻结 NPC/怪物",
        "OnRoomEnterRequested 开内景",
        "AlignNpcAfterInterior 关内景对齐",
        "loader.sim.Tick(dt) 时钟照走",
    ], "class"),
    ("WorldNpcView（NPC 视图）", [
        "NpcUnits / 贴图 / 黄环 / 遮挡",
        "NpcHomeCell → BuildingDoorStandCell",
        "OnNpcEnterBuilding / OnNpcLeaveBuilding",
        "insideNpcs + 进屋/出屋消息",
        "AlignNpcIntentAfterInterior",
    ], "class"),
    ("NpcSpeech（对白层）", [
        "SayLine → 气泡 + PushChat",
        "只读 lines；分块 states/emotions/targets 死数据",
    ], "class"),
    ("NpcDialogueHost", [
        "NPC_TALK_REQUESTED 宿主",
        "对话弹窗 / 选项推进",
        "RunTrigger：reward/battle/teleport/panel/quest/request",
        "imprison 未接 / 未知类型只 Toast",
    ], "class"),
    ("NpcBrain（执行器）", [
        "TickNpcAI 按 aiKind 分发",
        "home→走到大门→NpcEnterBuilding",
        "切走状态→NpcLeaveBuilding 显形",
        "wander/goto/follow/say/provoke...",
        "NpcHiddenEnter/Exit",
    ], "class"),
    ("NpcWorld（世界门面）", [
        "Callable 注入 path/solid/occupied",
        "NpcEnterBuilding / NpcLeaveBuilding",
    ], "class"),
    ("NpcActiveWindow", [
        "空间索引：块→单位 / activeUnits",
    ], "class"),
]
c2_pos = {}
cy = TOP
for title, lines, kind in c2:
    h = box_h(len(lines))
    c2_pos[title] = (cy, h)
    body.append(rect(x2, cy, w2, h, title, lines, kind))
    cy += h + 20

# ============ C3 交互与内景 (x 960..1200) ============
x3, w3 = 960, 240
c3 = [
    ("InteractionService", [
        "点击/范围/E 键/直接交互",
        "NpcHidden 判定拦截进屋 NPC",
        "Providers：Enter/NpcTalk/Gather...",
        "EnterProvider.BuildingEntry 身份补全",
    ], "class"),
    ("BuildingInteriorView", [
        "全屏 screen 层 UIView",
        "insideNpcs → 卡片",
        "订阅进屋/出屋事件实时刷新",
        "Esc/返回关闭",
    ], "class"),
    ("WorldLoader / MapDocument", [
        "interactShapes / interactBuildings",
        "生成地图 + 物件仓库",
    ], "class"),
    ("MapGenerator", [
        "PlaceGroupInstance 落组",
        "建筑实例 npcs 绑定名单",
        "NPC 物件 homeBuilding",
    ], "class"),
    ("WorldSim", [
        "时钟 / 天气排班 / 战斗暂停",
        "Tick(dt) 时钟推进",
    ], "class"),
]
c3_pos = {}
cy = TOP
for title, lines, kind in c3:
    h = box_h(len(lines))
    c3_pos[title] = (cy, h)
    body.append(rect(x3, cy, w3, h, title, lines, kind))
    cy += h + 20

# ============ C4 数据 + 规划 (x 1270..1500) ============
x4, w4 = 1270, 230
data_lines = [
    "ai/*.json 行为树 21 张",
    "emotions.json 情绪规则",
    "npcs.json 人物表",
    "npcSpeech.json 台词",
    "dialogues/*.json 对话",
    "buildings.json 建筑模型",
    "groups.json 组绑定",
]
h_data = box_h(len(data_lines))
body.append(rect(x4, TOP, w4, h_data, "内容数据表（热更）", data_lines, "data"))

PLAN = [
    ("地点库 PlaceMgr（B）", [
        "门面+空壳，aiSettings 开关",
        "按类型找最近物件实例",
        "goto/useObject 加 place 参数",
    ]),
    ("作息库 ScheduleMgr（C）", [
        "按时段写 plan.place / plan.action",
        "图只读黑板变量",
        "关库→走 isNight 旧分支",
    ]),
    ("记忆库升级 MemoryService（D）", [
        "TTL / 存盘 / 查询接口",
        "复用现有门面与空壳",
        "消费点=情绪 bias 已挂",
    ]),
    ("通用值轴引擎 + 关系库（E）", [
        "规则 JSON + 纯计算 + 镜像黑板",
        "关系 = 第一个实例（单向多轴）",
        "relation.<对象>.<轴>",
    ]),
    ("需求库 NeedMgr（F）", [
        "复用 E 引擎第二个实例",
        "精力 / 饥饿 / 社交...",
        "回家条件 = 精力低 or isNight",
    ]),
    ("画像库 / 知识库（G/H）", [
        "画像轴 / 兴趣 → 黑板镜像",
        "知识库：公共素材 + 掌握集合",
        "占位符 {knowledge:..}",
    ]),
    ("驱动层（I，默认不做）", [
        "效用选组节点 / 打断恢复",
        "先用优先级选择器凑",
    ]),
]
plan_pos = []
py = TOP + h_data + 24
for title, lines in PLAN:
    h = box_h(len(lines))
    body.append(rect(x4, py, w4, h, title, lines, "plan"))
    plan_pos.append((py, h))
    py += h + 14
plan_bottom = py - 14

# ============ 连线 ============
p_k = c1_pos["AIService"]
p_mem = c1_pos["MemoryService（空实现）"]
# Kernel -> AIService
L.append(path([(250, 142), (296, 142)]))
L.append(label(273, 136, "Bind", 10, bg=False))
# AIMgr -> AIService (门面) 走 x=280 竖线
L.append(path([(250, 500), (280, 500), (280, 200), (296, 200)], dashed=True))
# 门面 -> MemoryService
L.append(path([(250, 540), (296, 540)], dashed=True))

# 数据 -> AIService（顶部 y=42）
L.append(path([(1270, 120), (1250, 120), (1250, 42), (422, 42), (422, 92)], dashed=True, color="#2f6f4f", marker="arrowG"))
L.append(label(820, 38, "RunBtNode 读行为树 / 条件词表（data/ai/*.json）", color="#2f6f4f"))

# Events -> WorldView（顶部 y=62）
L.append(path([(250, 250), (268, 250), (268, 62), (700, 62), (700, 92)], dashed=True))
L.append(label(500, 58, "room.enterRequested → OnRoomEnterRequested"))

# Events -> NpcDialogueHost（走 C0/C1 走廊 x=272 下到 AILogic/MemoryService 缝隙 y=474，再走 C1/C2 走廊 x=572）
dh_y = c2_pos["NpcDialogueHost"][0] + 30
L.append(path([(250, 240), (272, 240), (272, 474), (572, 474), (572, dh_y), (600, dh_y)], dashed=True))
L.append(label(430, 481, "npc.talkRequested", 10))

# 世界列内部
wv = c2_pos["WorldView（世界主场景）"]
wn = c2_pos["WorldNpcView（NPC 视图）"]
sp = c2_pos["NpcSpeech（对白层）"]
br = c2_pos["NpcBrain（执行器）"]
nw = c2_pos["NpcWorld（世界门面）"]
L.append(path([(730, wv[0] + wv[1]), (730, wn[0])]))
L.append(label(786, wv[0] + wv[1] + 15, "持有", 10, bg=False))
L.append(path([(730, wn[0] + wn[1]), (730, sp[0])]))
L.append(label(786, sp[0] - 6, "气泡 / SayLine", 10))
# WorldNpcView -> NpcBrain（走右侧走廊 x=884）
L.append(path([(860, 300), (884, 300), (884, br[0] + 40), (860, br[0] + 40)]))
L.append(label(950, br[0] + 34, "TickNpcAI", 10))
# NpcBrain -> NpcWorld
L.append(path([(730, br[0] + br[1]), (730, nw[0])]))
L.append(label(786, nw[0] - 6, "world.*", 10))

# WorldView -> BuildingInteriorView（走廊 x=944）
bi = c3_pos["BuildingInteriorView"]
L.append(path([(860, wv[0] + 100), (944, wv[0] + 100), (944, bi[0] + 60), (960, bi[0] + 60)]))
L.append(label(868, wv[0] + 94, "OpenScreen", 10, anchor="start"))
# 进屋隐藏判定不画箭头（线段会横穿内景框），语义写在 InteractionService 框内第二行

# WorldLoader -> MapGenerator
wl = c3_pos["WorldLoader / MapDocument"]
mg = c3_pos["MapGenerator"]
L.append(path([(1080, wl[0] + wl[1]), (1080, mg[0])]))
L.append(label(1128, mg[0] - 6, "CreateJob", 10))

# 规划列 -> 门面总线 -> AIService（最右走廊 x=1526，顶部 y=22）
bus_x = 1526
top_y = 22
for idx, (pyy, ph) in enumerate(plan_pos):
    L.append(path([(x4 + w4, pyy + 22), (bus_x, pyy + 22)], dashed=True, color="#9a7b2f", marker=""))
L.append(path([(bus_x, plan_pos[0][0] + 22), (bus_x, top_y), (470, top_y), (470, 92)], dashed=True, color="#9a7b2f", marker="arrowO"))
L.append(label(1040, 18, "规划库只经门面接入（不 preload 核心实现）", color="#9a7b2f"))

# ============ 底部图例与说明 ============
fy = plan_bottom + 40
foot = []
foot.append(f'<rect x="24" y="{fy}" width="18" height="12" fill="#eaf2fb" stroke="#2f4f6f"/>')
foot.append(f'<text x="48" y="{fy+11}" font-size="11" fill="#333">现有实现（已落地）</text>')
foot.append(f'<rect x="200" y="{fy}" width="18" height="12" fill="#fdf6dd" stroke="#9a7b2f"/>')
foot.append(f'<text x="224" y="{fy+11}" font-size="11" fill="#333">后续规划（门面 + 空壳 + 数据表 + 开关，可热更拔插）</text>')
foot.append(f'<rect x="640" y="{fy}" width="18" height="12" fill="#e8e8ee" stroke="#5a5a6a"/>')
foot.append(f'<text x="664" y="{fy+11}" font-size="11" fill="#333">底座 / 门面</text>')
foot.append(f'<rect x="790" y="{fy}" width="18" height="12" fill="#e4f3e6" stroke="#2f6f4f"/>')
foot.append(f'<text x="814" y="{fy+11}" font-size="11" fill="#333">内容数据表</text>')
foot.append(f'<path d="M 920 {fy+6} L 970 {fy+6}" stroke="#335577" stroke-width="1.6" marker-end="url(#arrow)"/>')
foot.append(f'<text x="978" y="{fy+11}" font-size="11" fill="#333">调用 / 持有</text>')
foot.append(f'<path d="M 1110 {fy+6} L 1160 {fy+6}" stroke="#9a7b2f" stroke-width="1.6" stroke-dasharray="6 4" marker-end="url(#arrowO)"/>')
foot.append(f'<text x="1168" y="{fy+11}" font-size="11" fill="#333">规划接入（只经门面）</text>')
foot.append(f'<text x="24" y="{fy+44}" font-size="11.5" fill="#444">拆卸规则：每个库 = 门面(Instance 永不为空) + 空壳 + 实现 + data/&lt;name&gt;.json + aiSettings 开关 + 探针；核心 AIService / NpcBrain / NpcCtx 只认门面，永不 preload 库实现。</text>')
foot.append(f'<text x="24" y="{fy+65}" font-size="11.5" fill="#444">拔库验收：关开关 → 空壳返回空 / 恒真 → 行为走旧分支，NpcGroupProbe / NpcSocialProbe / 对话探针全绿；modules.json 与 ModuleCatalog 不改。</text>')
foot.append(f'<text x="24" y="{fy+100}" font-size="16" font-weight="bold" fill="#223">NPC AI 框架类图（2026-12-20）：每个框 = 一个类，框内首行 = 类名，其余行 = 职责 / 关键字段</text>')

H = fy + 130
print("SVG_PLANNED_H", H)

svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Microsoft YaHei, SimHei, sans-serif">
<rect width="{W}" height="{H}" fill="#ffffff"/>
<rect width="{W}" height="{H}" fill="url(#grid)"/>
{markers}
{chr(10).join(body)}
{chr(10).join(L)}
{chr(10).join(foot)}
</svg>
'''
os.makedirs(os.path.dirname(OUT_SVG), exist_ok=True)
with open(OUT_SVG, "w", encoding="utf-8") as f:
    f.write(svg)
print("SVG_WRITTEN_BYTES", os.path.getsize(OUT_SVG))
