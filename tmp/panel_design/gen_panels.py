# -*- coding: utf-8 -*-
import os

OUT = os.path.dirname(os.path.abspath(__file__))

BG = "#10121a"
PANEL = "#1b1f2b"
PANEL2 = "#232838"
BORDER = "#8a7340"
GOLD = "#e0bd63"
GOLD_HI = "#ffe6a8"
GOLD_DK = "#6b5424"
JADE = "#59b6a6"
TEXT = "#e9e4d6"
TEXT2 = "#a9adba"
DIM = "#5c6272"
NODE_FILL = "#262b3a"
NODE_STROKE = "#454b5c"
LOCK_FILL = "#191c25"
LOCK_STROKE = "#2e323d"
FONT = "'Microsoft YaHei','PingFang SC','SimHei',sans-serif"


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def txt(x, y, s, size=14, fill="#e9e4d6", anchor="start", weight="normal"):
    return ('<text x="{x}" y="{y}" font-family="{f}" font-size="{s}" fill="{c}" '
            'text-anchor="{a}" font-weight="{w}">{t}</text>').format(
        x=x, y=y, f=FONT, s=size, c=fill, a=anchor, w=weight, t=esc(s))


def rect(x, y, w, h, fill="none", stroke="none", sw=1, rx=0):
    return ('<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{f}" '
            'stroke="{s}" stroke-width="{sw}"/>').format(
        x=x, y=y, w=w, h=h, rx=rx, f=fill, s=stroke, sw=sw)


def circle(cx, cy, r, fill="none", stroke="none", sw=1):
    return ('<circle cx="{x}" cy="{y}" r="{r}" fill="{f}" stroke="{s}" '
            'stroke-width="{sw}"/>').format(x=x, y=cy and cy, r=r, f=fill, s=stroke, sw=sw) if False else (
        '<circle cx="{x}" cy="{y}" r="{r}" fill="{f}" stroke="{s}" stroke-width="{sw}"/>').format(
        x=cx, y=cy, r=r, f=fill, s=stroke, sw=sw)


def line(x1, y1, x2, y2, stroke="#a9adba", sw=1.5, dash=""):
    d = ' stroke-dasharray="%s"' % dash if dash else ""
    return ('<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{s}" '
            'stroke-width="{sw}"{d}/>').format(x1=x1, y1=y1, x2=x2, y2=y2, s=stroke, sw=sw, d=d)


def scrollbar(x, y, h, thumb_y, thumb_h):
    p = []
    p.append(rect(x, y, 12, h, "#0d0f16", "#2b3040", 1, 6))
    p.append(rect(x + 2, thumb_y, 8, thumb_h, GOLD_DK, GOLD, 1, 4))
    return "".join(p)


def titlebar(w, title, subtitle):
    p = []
    p.append(rect(0, 0, w, 52, PANEL2, BORDER, 1))
    p.append(rect(0, 0, w, 4, GOLD))
    p.append(txt(24, 34, title, 22, GOLD, weight="bold"))
    p.append(txt(120, 34, subtitle, 13, TEXT2))
    p.append(txt(w - 28, 34, "✕", 18, TEXT2, anchor="end"))
    return "".join(p)


# ---------------- 天赋面板 ----------------
def talent_panel():
    W, H = 960, 820
    p = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (W, H, W, H)]
    p.append(rect(0, 0, W, H, BG))
    p.append(titlebar(W, "天 赋", "角色卡牌 · 原始晋升词条"))

    p.append(rect(16, 64, 928, 76, PANEL, BORDER, 1))
    p.append(circle(60, 102, 28, GOLD_DK, GOLD, 2))
    p.append(txt(60, 110, "剑", 22, GOLD_HI, anchor="middle", weight="bold"))
    p.append(txt(100, 94, "剑客 · 青锋", 18, TEXT, weight="bold"))
    p.append(txt(100, 120, "等级 13　　品质 橙　　天赋上限 30 档", 13, TEXT2))
    p.append(txt(916, 94, "已激活 5 档", 16, GOLD, anchor="end", weight="bold"))
    p.append(txt(916, 120, "30 为天赋满级，不等于角色等级上限", 12, TEXT2, anchor="end"))

    p.append(rect(16, 150, 928, 30, PANEL2, "#2b3040", 1))
    p.append(txt(66, 170, "档位", 12, TEXT2, anchor="middle"))
    p.append(txt(470, 170, "每档候选（只能选 1 个）", 12, TEXT2, anchor="middle"))

    LX, LY, LW, LH = 16, 184, 928, 456
    p.append(rect(LX, LY, LW, LH, PANEL, "#2b3040", 1))
    p.append('<clipPath id="talentClip"><rect x="%d" y="%d" width="%d" height="%d"/></clipPath>' % (LX + 1, LY + 1, LW - 2, LH - 2))
    p.append('<g clip-path="url(#talentClip)">')

    tiers = [
        (1,  ["天生神力"], 0, "on"),
        (4,  ["格挡", "暴击", "命中"], 1, "on"),
        (7,  ["追击", "破甲", "回怒"], 0, "on"),
        (10, ["横扫", "铁壁", "迅捷"], 2, "on"),
        (13, ["焚心", "会心", "穿刺", "吸血", "反击"], 2, "on"),
        (16, None, -1, "ready"),
        (20, None, -1, "ready"),
        (24, None, -1, "ready"),
        (28, None, -1, "ready"),
        (30, None, -1, "ready"),
    ]
    rh = 62
    for i, (lv, cands, chosen, state) in enumerate(tiers):
        ry = LY + i * rh
        if i % 2 == 1:
            p.append(rect(LX + 1, ry + 1, LW - 2, rh - 2, PANEL2))
        if i > 0:
            p.append(line(LX + 1, ry, LX + LW - 1, ry, "#2b3040", 1))

        badge_fill = GOLD_DK if state == "on" else LOCK_FILL
        badge_stroke = GOLD if state == "on" else LOCK_STROKE
        badge_text = GOLD_HI if state == "on" else DIM
        p.append(rect(28, ry + 11, 76, 40, badge_fill, badge_stroke, 1, 5))
        p.append(txt(66, ry + 37, "Lv %d" % lv, 14, badge_text, anchor="middle", weight="bold"))

        nx, nw, nh, gap = 124, 104, 36, 12
        if state == "ready":
            for j in range(3):
                x = nx + j * (nw + gap)
                p.append(rect(x, ry + 13, nw, nh, LOCK_FILL, LOCK_STROKE, 1, 5))
                p.append(txt(x + nw / 2, ry + 36, "· · ·", 13, DIM, anchor="middle"))
        else:
            for j, name in enumerate(cands):
                x = nx + j * (nw + gap)
                if j == chosen:
                    p.append(rect(x, ry + 13, nw, nh, GOLD_DK, GOLD, 1.5, 5))
                    p.append(txt(x + nw / 2, ry + 36, name, 13, GOLD_HI, anchor="middle", weight="bold"))
                    p.append(circle(x + nw - 10, ry + 18, 4, JADE, BG, 1))
                else:
                    p.append(rect(x, ry + 13, nw, nh, NODE_FILL, NODE_STROKE, 1, 5))
                    p.append(txt(x + nw / 2, ry + 36, name, 13, TEXT2, anchor="middle"))

    p.append('</g>')
    p.append(scrollbar(920, LY + 12, LH - 24, LY + 30, 110))

    p.append(rect(16, 652, 928, 152, PANEL, BORDER, 1))
    p.append(txt(32, 676, "图例与规则", 14, GOLD, weight="bold"))
    p.append(rect(150, 665, 20, 14, GOLD_DK, GOLD, 1, 3))
    p.append(txt(180, 677, "已选", 12, TEXT2))
    p.append(rect(232, 665, 20, 14, NODE_FILL, NODE_STROKE, 1, 3))
    p.append(txt(262, 677, "本档候选（未选）", 12, TEXT2))
    p.append(rect(404, 665, 20, 14, LOCK_FILL, LOCK_STROKE, 1, 3))
    p.append(txt(434, 677, "开放未激活", 12, TEXT2))
    p.append(txt(32, 707, "激活节点固定为 1、4、7、10、13、16、20、24、28、30。", 13, TEXT))
    p.append(txt(32, 733, "30 是天赋满级，不一定是角色最大等级；到 30 后不再激活新天赋。", 13, TEXT))
    p.append(txt(32, 759, "品质较低时天赋只到 10 或 20；上限之外的档位不显示，开放未激活的档位显示为灰点。", 13, TEXT))
    p.append(txt(32, 785, "每档只能选 1 个，进入下一档同样只能选 1 个；不存在一档多选，也不存在某档不选。", 13, TEXT))
    p.append("</svg>")
    return "".join(p)


# ---------------- 心法面板 ----------------
def heart_panel():
    W, H = 960, 800
    p = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (W, H, W, H)]
    p.append(rect(0, 0, W, H, BG))
    p.append(titlebar(W, "心 法", "武学根基 · 技能来源"))

    # 心法点条
    p.append(rect(16, 64, 928, 48, PANEL, BORDER, 1))
    p.append(txt(36, 95, "心法点", 14, TEXT2))
    p.append(txt(110, 97, "12", 22, GOLD, weight="bold"))
    p.append(circle(150, 88, 11, GOLD_DK, GOLD, 1.5))
    p.append(txt(172, 95, "用修炼获得的心法点，激活心法节点，让角色学会技能", 13, TEXT2))
    p.append(txt(916, 95, "所有后续技能都出自心法", 12, JADE, anchor="end"))

    # ===== 左栏：所有心法列表（纵向）=====
    LX, LY, LW, LH = 16, 124, 230, 660
    p.append(rect(LX, LY, LW, LH, PANEL, BORDER, 1))
    p.append(txt(30, 150, "角色", 12, TEXT2))
    p.append(circle(48, 182, 20, GOLD_DK, GOLD, 1.5))
    p.append(txt(48, 189, "剑", 16, GOLD_HI, anchor="middle", weight="bold"))
    p.append(txt(78, 179, "剑客 · 青锋", 15, TEXT, weight="bold"))
    p.append(txt(78, 198, "等级 26", 12, TEXT2))
    p.append(line(28, 214, 234, 214, "#2b3040", 1))
    p.append(txt(30, 238, "所有心法", 12, TEXT2))

    # 列表可视区 + 裁剪
    CLY, CLH = 248, 528
    p.append('<clipPath id="heartClip"><rect x="%d" y="%d" width="%d" height="%d"/></clipPath>' % (LX + 6, CLY, LW - 30, CLH))
    p.append('<g clip-path="url(#heartClip)">')
    hearts = [
        ("焚心心法", "火", "已激活 2/3", True),
        ("玄水心法", "水", "已激活 1/3", False),
        ("金刚心法", "金", "未激活", False),
        ("流云心法", "风", "未激活", False),
        ("碧木心法", "木", "未激活", False),
        ("裂石心法", "土", "未激活", False),
        ("雷鸣心法", "雷", "未激活", False),
        ("阴阳心法", "阴", "未激活", False),
        ("星陨心法", "星", "未激活", False),
    ]
    rh = 60
    for i, (name, el, st, sel) in enumerate(hearts):
        y = CLY + i * rh
        p.append(rect(26, y, 186, 52, GOLD_DK if sel else NODE_FILL, GOLD if sel else NODE_STROKE, 1.5 if sel else 1, 5))
        p.append(rect(34, y + 8, 36, 36, GOLD if sel else "#3a4050", BG, 1, 4))
        p.append(txt(52, y + 33, el, 16, GOLD_HI if sel else TEXT2, anchor="middle", weight="bold"))
        p.append(txt(80, y + 23, name, 14, GOLD_HI if sel else TEXT, weight="bold" if sel else "normal"))
        p.append(txt(80, y + 42, st, 11, TEXT2))
    p.append('</g>')
    p.append(scrollbar(222, CLY, CLH, CLY + 20, 120))

    # ===== 右栏：节点连线（方块节点，横向多列），上下滑动 =====
    RX, RY, RW, RH = 258, 124, 686, 660
    p.append(rect(RX, RY, RW, RH, PANEL, BORDER, 1))
    p.append(txt(274, 152, "焚心心法 · 节点树", 16, GOLD, weight="bold"))
    p.append(txt(918, 152, "已激活 2 / 3", 12, TEXT2, anchor="end"))
    p.append(line(274, 166, 928, 166, "#2b3040", 1))

    # 节点区可视窗口 + 裁剪（超出上下滚动）
    VY, VH = 176, 600
    p.append('<clipPath id="nodeClip"><rect x="%d" y="%d" width="%d" height="%d"/></clipPath>' % (RX + 2, VY, RW - 30, VH))
    p.append('<g clip-path="url(#nodeClip)">')

    S = 72                 # 方块边长（缩小）
    HALF = S / 2.0
    C = [340, 470, 600, 730, 860]   # 5 列中心
    R1, R2, R3, R4, R5 = 244, 380, 516, 652, 788   # 5 层

    def edge(x1, y1, x2, y2, color, dash=""):
        p.append(line(x1, y1 + HALF, x2, y2 - HALF, color, 1.8, dash))

    # 连线：父节点底边 -> 子节点顶边，横向散开成多列
    for x in (C[1], C[2], C[3]):
        edge(600, R1, x, R2, GOLD)
    edge(C[1], R2, C[0], R3, GOLD)
    edge(C[1], R2, C[1], R3, NODE_STROKE, "5 4")
    edge(C[2], R2, C[2], R3, NODE_STROKE, "5 4")
    edge(C[3], R2, C[3], R3, NODE_STROKE, "5 4")
    edge(C[3], R2, C[4], R3, NODE_STROKE, "5 4")
    for i in range(5):
        edge(C[i], R3, C[i], R4, NODE_STROKE, "5 4")
    for i in (0, 2, 4):
        edge(C[i], R4, C[i], R5, NODE_STROKE, "5 4")

    def sq_node(cx, cy, title, sub, state):
        x, y = cx - HALF, cy - HALF
        if state == "on":
            fill, stroke, tc, sc = GOLD_DK, GOLD, GOLD_HI, "#d8c48a"
        elif state == "ready":
            fill, stroke, tc, sc = "#1f2b2c", JADE, "#a9e2d6", "#8fc9be"
        else:
            fill, stroke, tc, sc = LOCK_FILL, LOCK_STROKE, DIM, DIM
        p.append(rect(x, y, S, S, fill, stroke, 2 if state != "off" else 1, 6))
        p.append(txt(cx, cy - 2, title, 12, tc, anchor="middle", weight="bold" if state == "on" else "normal"))
        p.append(txt(cx, cy + 16, sub, 9, sc, anchor="middle"))

    sq_node(600, R1, "心法根基", "焚心", "on")
    sq_node(C[1], R2, "火焰增伤", "火系 +18%", "on")
    sq_node(C[2], R2, "暴击", "暴击 +4%", "ready")
    sq_node(C[3], R2, "攻击强化", "攻击 +6%", "off")
    sq_node(C[0], R3, "烈焰精通", "火伤 +12%", "on")
    sq_node(C[1], R3, "灼烧", "灼烧效果", "off")
    sq_node(C[2], R3, "焚心决意", "暴伤 +15%", "off")
    sq_node(C[3], R3, "破甲", "防御 -8%", "off")
    sq_node(C[4], R3, "狂战", "攻速 +10%", "off")
    sq_node(C[0], R4, "火焰印记", "叠层 +1", "off")
    sq_node(C[2], R4, "会心一击", "暴伤 +10%", "off")
    sq_node(C[4], R4, "嗜血", "吸血 +6%", "off")
    sq_node(C[0], R5, "焚天", "终极", "off")
    sq_node(C[2], R5, "无双", "终极", "off")
    sq_node(C[4], R5, "浴血", "终极", "off")
    p.append('</g>')
    p.append(scrollbar(920, VY + 8, VH - 16, VY + 24, 130))
    p.append("</svg>")
    return "".join(p)


def write(name, content):
    path = os.path.join(OUT, name)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(content)
    print(name, os.path.getsize(path), "bytes")


write("talent_panel.svg", talent_panel())
write("heart_panel.svg", heart_panel())
