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

pairs = [
("extends UIView", "# 角色面板 , 展示角色属性、装备人偶、背包格子与物品详情 , 支持穿戴、卸下、学习图纸与心法、使用物品、分离放置和拖拽整理 ."),
("const CATEGORY_FILTERS := [", "# 背包分类筛选表 , 空键表示全部 ."),
("const STAT_ROWS := [", "# 属性面板固定行 , 含键、显示名与后缀 ."),
("const PANEL_SIZE := Vector2(520.0, 700.0)", "# 面板默认宽高 ."),
("const PERCENT_STAT_KEYS := [\"crit\", \"dodge\", \"thorns\", \"skillDamage\"]", "# 按百分比显示的属性键 ."),
("const EXTRA_STAT_LABELS := {", "# 主属性表之外的属性显示名 ."),
("const DOLL_SHORT_NAMES := {\"weapon\": \"主手\", \"weaponOff\": \"副手\"}", "# 人偶槽位短名 ."),
("const PANEL_DRAG := preload(\"res://Assets/Scripts/UI/PanelDrag.gd\")", "# 通用面板拖拽 ."),
("const HERO_PORTRAIT := preload(\"res://Assets/Scripts/UI/HeroPortrait.gd\")", "# 头像与物品贴图工具 ."),
("const ITEM_GRADE := preload(\"res://Assets/Scripts/UI/ItemGrade.gd\")", "# 品质配色与文案工具 ."),
("const NEW_ITEM_FRAME_COLOR := Color(0.30, 0.85, 1.0, 1.0)", "# 新获得物品格边框色 ."),
("var data = null", "# 数据服务 ."),
("var meta = null", "# 养成服务 ."),
("var heroId := \"\"", "# 当前查看的角色 id ."),
("var bag := 0", "# 当前背包页号 ."),
("var category := \"\"", "# 当前分类筛选键 ."),
("var dollButtons := {}", "# 装备槽名到人偶按钮 ."),
("var bagCells: Array = []", "# 背包格按钮列表 ."),
("var bagViewStacks: Array = []", "# 当前页各格显示的堆叠 ."),
("var bagViewInstances: Array = []", "# 当前页各格显示的装备实例 ."),
("var bagSelectedSlot := -1", "# 当前选中堆叠槽号 ."),
("var bagSelectedInstance := \"\"", "# 当前选中装备实例 uid ."),
("var bagDragSuppressUntil := 0", "# 拖拽后屏蔽点击的时间戳 ."),
("var lastBlueprintClickSlot := -1", "# 上次点图纸的格号 ."),
("var lastBlueprintClickMs := 0", "# 上次点图纸的毫秒时间 ."),
("var lastHeartBookClickSlot := -1", "# 上次点心法书的格号 ."),
("var lastHeartBookClickMs := 0", "# 上次点心法书的毫秒时间 ."),
("var lastEquipClickIndex := -1", "# 上次点穿戴的格号 ."),
("var lastEquipClickMs := 0", "# 上次点穿戴的毫秒时间 ."),
("var lastBuffClickSlot := -1", "# 上次点增益物品的格号 ."),
("var lastBuffClickMs := 0", "# 上次点增益物品的毫秒时间 ."),
("var heldSlot := -1", "# 分离后暂存的源槽号 , 负一表示没有 ."),
("var heldStack: Dictionary = {}", "# 分离后暂存的堆叠 ."),
("var heldPreview: Control = null", "# 分离后跟随鼠标的预览节点 ."),
("var heroButtons: Array = []", "# 角色按钮与角色 id 的对应表 ."),
("var categoryButtons: Array = []", "# 分类按钮与分类键的对应表 ."),
("var panelDrag = null", "# 拖拽组件 ."),
("var enchantPickCb := Callable()", "# 附魔选装回调 , 正在选目标时有值 ."),
("var newItemFrame: StyleBoxFlat = null", "# 新物品高亮样式 ."),
("var selectFrame: StyleBoxFlat = null", "# 选中高亮样式 ."),
("func BeginEnchantTargetPick(callback: Callable) -> void:", "# 进入附魔选目标状态 , 提示点击已穿戴装备 ."),
("func EndEnchantTargetPick() -> void:", "# 退出附魔选目标状态 ."),
("func OnOpen() -> void:", "# 面板打开时初始化模板、按钮、拖拽与事件订阅 , 并聚焦新物品 ."),
("func OnBack() -> bool:", "# 返回键先取消暂存操作 , 没有再关闭面板 ."),
("func _process(_delta: float) -> void:", "# 有暂存预览时让它跟随鼠标 ."),
("func PlacePanel() -> void:", "# 按窗口可用空间调整面板尺寸与位置 , 拖拽中只做边界钳制 ."),
("func CollectDollButtons() -> void:", "# 收集人偶区里以 Slot 开头的装备槽按钮 ."),
("func OnDollSlotPressed(slot: String) -> void:", "# 点装备槽 , 正在附魔时交给回调 , 否则选中并显示详情 ."),
("func DollDragData(_atPosition: Vector2, slot: String) -> Variant:", "# 生成从装备槽拖出的拖拽数据 ."),
("func BuildBagCells() -> void:", "# 复制模板生成整页背包格 , 绑定点击与拖拽转发 ."),
("func BuildHeroButtons() -> void:", "# 按已拥有角色生成角色切换按钮 ."),
("func SelectHero(targetId: String) -> void:", "# 选中角色 , 不存在时退回第一个已拥有角色 ."),
("func SelectBag(bagIndex: int) -> void:", "# 切换背包页并清掉选中 ."),
("func OnSortBag() -> void:", "# 整理当前背包并提示结果 ."),
("func BuildCategoryButtons() -> void:", "# 按分类筛选表生成分类按钮 ."),
("func SelectCategory(categoryName: String) -> void:", "# 切分类 , 非全部时回到第一页并刷新 ."),
("func Refresh() -> void:", "# 刷新页签、分类、角色按钮、名称、属性、人偶、背包与金币 ."),
("func RefreshTabs() -> void:", "# 刷背包页签按下状态 ."),
("func RefreshHeroButtons() -> void:", "# 刷角色按钮按下状态 ."),
("func RefreshCategoryButtons() -> void:", "# 刷分类按钮按下状态 ."),
("func RefreshAttrs(summary: Dictionary) -> void:", "# 按属性行重填角色属性列表 ."),
("func RefreshDoll(summary: Dictionary) -> void:", "# 刷新人偶槽图标、名字与品质边框 ."),
("func RefreshBag() -> void:", "# 重填当前背包页格子 , 跳过暂存中的槽位并刷新选中态 ."),
("func BagEntriesForPage(bagIndex: int) -> Array:", "# 取某背包页对应的条目 , 按整页格数补齐空位 ."),
("func AllEntries() -> Array:", "# 取全部背包条目 ."),
("func CategoryEntries() -> Array:", "# 取当前分类的背包条目 ."),
("func SortedEntries(categoryFilter: String) -> Array:", "# 收集并排序堆叠 , 再把散装装备实例接在后面 ."),
("func LooseEquipment() -> Array:", "# 取未穿戴的装备实例 , 分类为装备时把已穿戴的也附上 ."),
("func RenderInstanceCell(cell: Button, instance: Dictionary) -> void:", "# 把装备实例画到背包格上 ."),
("func RefreshBagSelection() -> void:", "# 刷新格子选中框与新物品高亮框 ."),
("func FocusPendingNewItem() -> void:", "# 跳到最新获得物品所在页并选中 , 显示其详情 ."),
("func FindBoardStack(uid: String) -> Dictionary:", "# 按 uid 找背包堆叠 ."),
("func EntryPageOf(uid: String) -> int:", "# 算某 uid 所在背包页号 , 找不到返回负一 ."),
("func IsNewItemUid(uid: String) -> bool:", "# 判断 uid 是否仍带新物品标记 ."),
("func SetBagCategory(cell: Button, def: Dictionary, qty: int) -> void:", "# 写堆叠格的分类角标、数量角标与品质边框 ."),
("func ClearBagCell(cell: Button) -> void:", "# 清空格子图标、文本、角标与边框 ."),
("func ShowItemDetail(def: Dictionary, qty: int) -> void:", "# 在提示区显示普通物品详情 ."),
("func ShowInstanceDetail(instance: Dictionary) -> void:", "# 在提示区显示装备实例详情 , 含词条、技能与附魔 ."),
("func AttrBlock(attrLines: Array) -> Array:", "# 把属性行整理成提示文本行 ."),
("func ItemTypeText(def: Dictionary) -> String:", "# 拼出物品类型显示文本 ."),
("func InstanceTypeText(instance: Dictionary, def: Dictionary) -> String:", "# 拼出装备实例类型显示文本 ."),
("func PriceText(def: Dictionary) -> String:", "# 拼出价格文本 , 无价格时返回空 ."),
("func ItemAttrLines(def: Dictionary) -> Array:", "# 取物品属性行 , 战斗道具改列战斗效果 ."),
("func InstanceAttrLines(instance: Dictionary) -> Array:", "# 取装备实例属性行 , 含词条、技能与附魔 ."),
("func BattleEffectLines(def: Dictionary) -> Array:", "# 把战斗道具效果转成提示行 ."),
("func FocusHintEnd(text: String) -> void:", "# 在提示区末尾追加一行并滚到顶部 ."),
("func ModsText(mods: Dictionary) -> String:", "# 把属性修正表拼成一行文本 ."),
("func ModsLines(mods: Dictionary) -> Array:", "# 把属性修正表拆成逐行文本 ."),
("func TriggerText(enchant: Dictionary) -> String:", "# 拼出附魔触发技能说明 ."),
("func StatLabel(key: String) -> String:", "# 取属性键的显示名 ."),
("func NumberText(value: float) -> String:", "# 去掉浮点尾零的数值文本 ."),
("func ClearItemDetail() -> void:", "# 清空提示区 ."),
("func OnBagCellPressed(index: int) -> void:", "# 背包格点击处理 , 分发暂存放置、选中、双击穿戴、学习图纸心法、使用物品与分离 ."),
("func IsDailyConsumable(def: Dictionary) -> bool:", "# 是否是可对角色使用的回复消耗品 ."),
("func UseDailyConsumable(stack: Dictionary, def: Dictionary) -> void:", "# 对当前角色使用回复消耗品 ."),
("func IsUsableBuff(def: Dictionary) -> bool:", "# 是否是可直接使用的增益或揭示物品 ."),
("func UseBuffItem(stack: Dictionary, def: Dictionary) -> void:", "# 使用增益或揭示物品 ."),
("func EquipInstance(instance: Dictionary) -> void:", "# 把装备实例穿到当前角色 ."),
("func EquipStack(stack: Dictionary, def: Dictionary) -> void:", "# 把背包里的装备堆叠生成实例并穿上 ."),
("func OnSplitDone(_result: Dictionary = {}) -> void:", "# 分离弹窗完成回调 ."),
("func OnInventoryChanged(payload: Variant) -> void:", "# 背包变化回调 , 刷新面板并聚焦新物品 ."),
("func OnProfileChanged(_payload: Variant = null) -> void:", "# 档案变化回调 , 刷新面板 ."),
("func LearnBlueprint(stack: Dictionary, def: Dictionary) -> void:", "# 学会图纸并扣掉一张图纸物品 ."),
("func IsHeartManual(def: Dictionary) -> bool:", "# 是否是心法书物品 ."),
("func UseHeartManual(stack: Dictionary, def: Dictionary) -> void:", "# 让当前角色学习心法并扣掉心法书 ."),
("func OnSplitHold(result: Dictionary) -> void:", "# 分离成功后进入暂存放置状态 , 生成跟随预览 ."),
("func PlaceHeld(index: int) -> void:", "# 把暂存堆叠放到目标格 ."),
("func CancelHeld() -> void:", "# 取消暂存放置 ."),
("func ClearHeld() -> void:", "# 清暂存状态与预览节点 ."),
("func SpawnHeldPreview() -> void:", "# 生成跟随鼠标的暂存物品预览 ."),
("func BagStack(index: int) -> Dictionary:", "# 取当前页某格的堆叠 ."),
("func BagInstance(index: int) -> Dictionary:", "# 取当前页某格的装备实例 ."),
("func BagDragData(_atPosition: Vector2, index: int) -> Variant:", "# 生成从背包格拖出的拖拽数据 ."),
("func BagDragPreview(cell: Button) -> Control:", "# 复制格子做一个不拦截鼠标的拖拽预览 ."),
("func BagCanDrop(_atPosition: Vector2, dragData: Variant, index: int) -> bool:", "# 判断拖拽数据能否落到该背包格 ."),
("func BagDrop(_atPosition: Vector2, dragData: Variant, index: int) -> void:", "# 处理落到背包格的拖拽 , 分发合成盒退回、人偶卸下与背包整理 ."),
("func DropDollToBag(dragData: Dictionary, index: int) -> void:", "# 把人偶上的装备卸回背包 ."),
("func StatText(value: Variant, suffix: String) -> String:", "# 按后缀格式化属性数值 ."),
]

if __name__ == '__main__':
    insert_comments("Assets/Scripts/UI/views/CharacterView.gd", pairs)
