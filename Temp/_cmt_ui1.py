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

tracker_pairs = [
("extends Control", "# 任务追踪面板 , 列当前任务行 , 可折叠 , 可拖拽 , 点行发 QuestClicked ."),
("const QUEST_ROW_SCENE := preload(\"res://Assets/Resources/UI/Quest/QuestRow.tscn\")", "# 任务行场景 ."),
("const PANEL_DRAG := preload(\"res://Assets/Scripts/UI/PanelDrag.gd\")", "# 通用面板拖拽 ."),
("const ROW_HEIGHT := 78.0", "# 单行高度 ."),
("const HEADER_HEIGHT := 30.0", "# 标题栏高度 ."),
("signal QuestClicked(questId: String)", "# 点任务行时广播任务 id ."),
("var rows: Array = []", "# 当前任务行节点 ."),
("var collapsed := false", "# 是否折叠 ."),
("var panelDrag = null", "# 拖拽组件 ."),
("func _ready() -> void:", "# 绑定折叠按钮 , 刷新布局并装拖拽 ."),
("func UiDrag() -> Node:", "# 取拖拽组件 ."),
("func SetQuests(quests: Array) -> void:", "# 重建任务行列表 ."),
("func QuestIds() -> Array:", "# 取当前显示的任务 id 列表 ."),
("func SetCollapsed(value: bool) -> void:", "# 设置折叠状态并刷新布局 ."),
("func IsCollapsed() -> bool:", "# 当前是否折叠 ."),
("func OnCollapsePressed() -> void:", "# 折叠按钮回调 ."),
("func OnRowPressed(questId: String) -> void:", "# 任务行点击回调 , 转发任务 id ."),
("func ApplyLayout() -> void:", "# 按行数重算面板与内容高度 , 折叠时只留标题栏 ."),
]

team_ai_pairs = [
("extends PanelContainer", "# 队伍 AI 行为面板 , 按角色切换驻守或跟随模式 , 可拖拽并记住位置 ."),
("signal BehaviorChanged(heroId: String, mode: String)", "# 某角色行为模式改变时广播 ."),
("signal Closed", "# 面板关闭时广播 ."),
("const PANEL_DRAG := preload(\"res://Assets/Scripts/UI/PanelDrag.gd\")", "# 通用面板拖拽 ."),
("const MODE_HOLD := \"hold\"", "# 驻守模式 ."),
("const MODE_FOLLOW := \"follow\"", "# 跟随模式 ."),
("const BAR_GAP := 156.0", "# 与底栏的垂直间距 ."),
("const TOP_Z := 4096", "# 面板层级 , 保证置顶 ."),
("const POS_SAVE_KEY := \"settings/teamAiPanelPos\"", "# 面板位置存档键 ."),
("var rows: Array = []", "# 七个角色行节点 ."),
("var rowIds: Array = []", "# 当前显示的角色 id 列表 ."),
("var panelDrag = null", "# 拖拽组件 ."),
("var lastPos := Vector2.ZERO", "# 上次面板位置 ."),
("var hasLastPos := false", "# 是否已有记录位置 ."),
("func _ready() -> void:", "# 配好七行模式下拉 , 接上关闭按钮并恢复上次位置 ."),
("func OpenPanel(roster: Array, names: Dictionary, behaviors: Dictionary) -> void:", "# 按出场名单填行 , 刷新名称与当前模式并置顶显示 ."),
("func OnModeSelected(index: int, rowIndex: int) -> void:", "# 下拉切换回调 , 转发角色新行为模式 ."),
("func OnClose() -> void:", "# 关闭面板并广播 ."),
("func RememberPosition() -> void:", "# 记下当前位置 ."),
("func SavePosition() -> void:", "# 记位置并写入存档 ."),
("func LoadSavedPosition() -> void:", "# 从存档读回上次位置 ."),
("func OnVisibilityChanged() -> void:", "# 面板隐藏时保存位置 ."),
]

detail_pairs = [
("extends Control", "# 任务详情面板 , 展示标题、描述、目标、条件与奖励 , 奖励格可滚动并点击看说明 ."),
("const QUEST_REWARD_CELL_SCENE := preload(\"res://Assets/Resources/UI/Quest/QuestRewardCell.tscn\")", "# 奖励格场景 ."),
("const QUEST_REWARD_PLANE := preload(\"res://Assets/Scripts/UI/QuestRewardPlane.gd\")", "# 可滚动奖励平面脚本 ."),
("const PANEL_DRAG := preload(\"res://Assets/Scripts/UI/PanelDrag.gd\")", "# 通用面板拖拽 ."),
("const PANEL_WIDTH := 440.0", "# 面板宽度 ."),
("const PAD := 18.0", "# 面板内边距 ."),
("const LINE_HEIGHT := 22.0", "# 文本行高 ."),
("const DESC_HEIGHT := 72.0", "# 描述区高度 ."),
("const CELL := 44.0", "# 奖励格边长 ."),
("const CELL_GAP := 6.0", "# 奖励格间距 ."),
("const CELL_PITCH := CELL + CELL_GAP", "# 奖励格步距 ."),
("const SCROLL_W := 12.0", "# 滚动条宽度 ."),
("const SCROLL_GAP := 4.0", "# 滚动条与内容间距 ."),
("const MAX_ITEM_ROWS := 2", "# 奖励区最多可见行数 ."),
("const NUMERIC_ROW_H := 24.0", "# 数值奖励行高度 ."),
("const INFO_HEIGHT := 120.0", "# 道具说明区高度 ."),
("const INFO_GAP := 6.0", "# 说明区与奖励区间距 ."),
("const INFO_PROMPT := \"点击道具查看说明\"", "# 说明区初始提示 ."),
("signal Closed", "# 面板关闭时广播 ."),
("var questId := \"\"", "# 当前任务 id ."),
("var itemCount := 0", "# 奖励道具总数 ."),
("var itemRows := 0", "# 奖励道具行数 ."),
("var itemCols := 7", "# 每行可放道具格数 ."),
("var infoValue := 0.0", "# 道具说明当前滚动偏移 ."),
("var infoMax := 0.0", "# 道具说明最大滚动偏移 ."),
("var infoHeight := 0.0", "# 道具说明内容总高度 ."),
("var panelDrag = null", "# 拖拽组件 ."),
("func _ready() -> void:", "# 绑定关闭、滚动与拖拽 , 初始隐藏 ."),
("func UiDrag() -> Node:", "# 取拖拽组件 ."),
("func Open(viewModel: Dictionary) -> void:", "# 按视图模型填任务详情并显示面板 ."),
("func Close() -> void:", "# 隐藏面板并广播关闭 ."),
("func IsOpen() -> bool:", "# 面板是否打开 ."),
("func CurrentQuest() -> String:", "# 当前显示的任务 id ."),
("func OnClose() -> void:", "# 关闭按钮回调 ."),
("func BuildRewardCells(cells: Array) -> void:", "# 重建奖励格 , 按列数排布并配置滚动条 ."),
("func OnItemScroll(value: float) -> void:", "# 奖励滚动条变化时移动奖励内容 ."),
("func OnScrolled(deltaRows: float) -> void:", "# 奖励平面滚动回调 , 转给滚动条 ."),
("func OnCellActivated(description: String) -> void:", "# 点奖励格时把道具说明写进说明区 ."),
("func OnInfoScrolled(delta: float) -> void:", "# 说明区滚动回调 ."),
("func ApplyInfoScroll() -> void:", "# 把说明滚动偏移应用到文本节点 ."),
("func RefreshInfoScroll() -> void:", "# 重算说明文本总高度与可滚动范围 ."),
("func Layout(objectiveCount: int, conditionCount: int) -> void:", "# 按目标与条件行数从上到下排各控件并定面板高度 ."),
("func Place(node: Control, top: float, height: float) -> void:", "# 设置控件在面板内的高度区间 ."),
]

select_pairs = [
("extends Control", "# 选角与场景选择界面 , 先选职业再选存档和地图尺寸 , 最后进游戏 ."),
("const PORTRAIT_CELL_SCENE := preload(\"res://Assets/Resources/UI/CharacterSelect/PortraitCell.tscn\")", "# 头像格场景 ."),
("const PORTRAIT_DEFINE := preload(\"res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd\")", "# 职业头像配置表 ."),
("const MAP_GENERATOR := preload(\"res://Assets/Scripts/Adventure/MapGenerator.gd\")", "# 地图生成器 , 用于写初始地图文件 ."),
("var heroGroup := ButtonGroup.new()", "# 职业单选组 ."),
("var saveGroup := ButtonGroup.new()", "# 存档单选组 ."),
("var sceneGroup := ButtonGroup.new()", "# 场景单选组 ."),
("var heroByCell: Dictionary = {}", "# 职业格到职业定义 ."),
("var saveByCell: Dictionary = {}", "# 存档格到存档行 ."),
("var sceneByCell: Dictionary = {}", "# 场景格到场景定义 ."),
("var selectedHero: Dictionary = {}", "# 当前选中职业定义 ."),
("var pendingSaveId := \"\"", "# 新建存档后待选中的角色 id ."),
("var selectedSaveId := \"\"", "# 当前选中存档 id ."),
("var selectedSceneSize := 0", "# 当前选中的地图边长 ."),
("func _ready() -> void:", "# 接按钮与单选组信号 , 建职业和场景格 , 按进页载荷切页 ."),
("func ApplyPage(page: String) -> void:", "# 切到职业页或场景页 , 场景页重建存档格并恢复上次尺寸 ."),
("func RememberedSceneSize() -> int:", "# 从存档取上次选的场景尺寸 , 表里不存在时返回 0 ."),
("func ShowHeroPage() -> void:", "# 切回职业选择页 ."),
("func BackToLogin() -> void:", "# 返回登录场景 ."),
("func BuildHeroCells() -> void:", "# 重建职业格并默认选第一个 ."),
("func HeroPool() -> Array:", "# 取职业表的所有行 ."),
("func OnHeroPressed(cell: Button) -> void:", "# 职业格点击回调 , 更新立绘与说明 ."),
("func OnConfirmPressed() -> void:", "# 确认职业 , 新建角色存档并切到场景页 ."),
("func RebuildSaveCells(selectId: String) -> void:", "# 重建存档格 , 选中指定或当前存档 ."),
("func OnSavePressed(cell: Button) -> void:", "# 存档格点击回调 , 更新选中 id 与立绘 ."),
("func BuildSceneCells() -> void:", "# 按地图尺寸表建场景格 ."),
("func ScenePool() -> Array:", "# 取场景表并按尺寸升序排 ."),
("func OnScenePressed(cell: Button) -> void:", "# 场景格点击回调 , 记尺寸并刷新描述 ."),
("func OnEnterGame() -> void:", "# 确认进游戏 , 保存角色与场景数据后切到世界场景 ."),
("func MakeCell(heroTag: String, group: ButtonGroup) -> Button:", "# 生成一个职业或存档头像格 ."),
("func ApplyArt(target: TextureRect, portrait: Dictionary) -> void:", "# 把头像配置里的贴图套到目标贴图控件 ."),
("func ClearBox(box: Node) -> void:", "# 清空容器里的全部子节点 ."),
]

if __name__ == '__main__':
    insert_comments("Assets/Scripts/UI/QuestTracker.gd", tracker_pairs)
    insert_comments("Assets/Scripts/UI/TeamAIPanel.gd", team_ai_pairs)
    insert_comments("Assets/Scripts/UI/QuestDetail.gd", detail_pairs)
    insert_comments("Assets/Scripts/UI/CharacterSelectView.gd", select_pairs)
