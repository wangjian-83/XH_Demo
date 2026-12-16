def check(text):
    allowed = set(' ,.!\"<>/;*()[]{}')
    t = text.lstrip('#').strip().replace('--', '').replace('==', '')
    bad = []
    for ch in t:
        if ord(ch) > 127 or ch.isspace():
            continue
        if ch.isalnum() or ch in allowed:
            continue
        bad.append(ch)
    if bad:
        raise SystemExit(f"bad punct {bad} in {text!r}")

def insert_comments(path, pairs):
    raw = open(path, 'rb').read()
    text = raw.decode('utf-8')
    lines = text.splitlines(keepends=True)
    idx = {}
    for i, ln in enumerate(lines):
        idx.setdefault(ln.rstrip('\r\n'), []).append(i)
    ins = []
    for anchor, comment in pairs:
        check(comment)
        hits = idx.get(anchor, [])
        if len(hits) != 1:
            raise SystemExit(f"anchor count {len(hits)} in {path}: {anchor!r}")
        i = hits[0]
        end = '\r\n' if lines[i].endswith('\r\n') else '\n'
        ins.append((i, comment + end))
    for i, line in sorted(ins, key=lambda x: x[0], reverse=True):
        lines.insert(i, line)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(f"{path}: inserted {len(ins)} comment lines")

scroll_pairs = [
("func _ready() -> void:", "# 打开裁剪并自建内容宿主与滚动条 ."),
("func _gui_input(event: InputEvent) -> void:", "# 处理滚轮与左键拖动 , 超过阈值后滚动内容 ."),
]

canvas_pairs = [
("func _ready() -> void:", "# 接收点击 , 拖动事件放行给外层滚动视口 ."),
("func _gui_input(event: InputEvent) -> void:", "# 处理鼠标按下、松开、移动 , 区分点击节点与拖动 ."),
("func _event_position(event: InputEvent) -> Vector2:", "# 取鼠标事件在画布内的局部坐标 ."),
("func _draw() -> void:", "# 画全部连线与节点 ."),
]

talent_pairs = [
("func OnOpen() -> void:", "# 面板打开时装配按钮、样式、行与拖拽并读出当前选择 ."),
("func CellsOf(row: Control) -> Array:", "# 收集某档位行里的候选格按钮 ."),
("func StyleBadge(row: Control, active: bool) -> void:", "# 按档位解锁状态刷档位角标样式 ."),
("func SetCellText(cell: Button, nameText: String, modsText: String) -> void:", "# 写候选格的名称与加成文本 ."),
("func ShowFirstChosen() -> void:", "# 打开时默认展示第一个已激活档位的说明 ."),
("func ShowDescription(node: Dictionary) -> void:", "# 展示某候选节点的描述文本 ."),
("func StyleButton(btn: Button) -> void:", "# 给操作按钮套统一底板与悬停样式 ."),
("func ApplyCellStyle(cell: Button, bg: Color, border: Color, textColor: Color) -> void:", "# 给候选格套底色、边框与文字色 ."),
]

heart_pairs = [
("func OnOpen() -> void:", "# 面板打开时装配样式、读条、按钮、列表、节点树与拖拽 ."),
("func HeroDisplayName() -> String:", "# 取当前角色的显示名 ."),
("func _process(delta: float) -> void:", "# 重置确认倒计时到点后恢复按钮文案 ."),
("func OnAbandonConfirmed() -> void:", "# 确认废弃后从角色心法列表移除 , 收起节点并刷新界面 ."),
("func StyleFlatButton(btn: Button) -> void:", "# 给按钮套统一扁平样式 ."),
]

if __name__ == '__main__':
    insert_comments("Assets/Scripts/UI/ScrollView.gd", scroll_pairs)
    insert_comments("Assets/Scripts/UI/views/HeartNodeCanvas.gd", canvas_pairs)
    insert_comments("Assets/Scripts/UI/views/TalentView.gd", talent_pairs)
    insert_comments("Assets/Scripts/UI/views/HeartMethodView.gd", heart_pairs)
