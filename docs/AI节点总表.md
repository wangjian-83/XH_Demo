# AI 节点总表（纯 BT）与开发分工

**图命名（2026-11-17 用户定案）：AI 图名 = NPC 名 + `_bt`。** 旧名对照：
`npc_mood_bt`→`小翠_bt`、`npc_rogue_bt`→`泼皮_bt`、`npc_vendor_bt`→`商贩_bt`、
`npc_wife_bt`→`贤妻_bt`、`npc_daily_life`→`城镇日常_bt`（商人/道人共用）、
`npc_rogue_target`→`泼皮选目标_bt`、`npc_wife_calm`→`贤妻平静_bt`、`npc_wife_angry`→`贤妻生气_bt`。
图里的显示名就是 NPC 名（面板列表/侧栏按它显示）。旧审计与「对话找回」里的旧名保留原样，只作历史。

状态标记：✓ = 已落地并有消费端；① = 第一批（在有执行器的世界里能跑）；② = 待系统（棋战 ctx / 新执行器 / 数据）；③ = 待美术/交互；✕ = 暂缓（当前运行时模型不支持，理由见末节）。

## 一、已落地（✓）

### 图结构（BT）
- ✓ sequence 顺序
- ✓ selector 选择
- ✓ condition 条件叶子
- ✓ action 动作叶子
- ✓ inverter 取反
- ✓ repeat 重复
- ✓ subtree 子树（引用另一张 BT，共用 ctx / 黑板）

### 动作词表
- ✓ cast 施法（skill_id / tag / target）
- ✓ wait / skip / pass / none 等待类
- ✓ cruise / circle / land / perch / takeoff / flee（飞行）
- ✓ wander 闲逛
- ✓ chase 追踪
- ✓ engage 顶上去开战
- ✓ home 回家
- ✓ set 写黑板
- ✓ add 累加黑板
- ✓ perform 表演（通用社交动作：`type` 枚举选挑衅 / 安抚 / 制住…，按类型决定目标筛选与默认情绪包；
  `anim` 是表现 key，节点只存通用键，角色按 key 播自己的动画；`event` / `selfEvent` 引用 emotions.json 的事件做情绪包；
  可选 `line` 开口并把台词 ID 作为对话事件发给目标；面板按 type 显隐字段（字段 `showWhen`），换类型自动清掉隐藏参数）
- ✓ provoke 挑衅（对目标 NPC：`target` 指定 NPC 表 id，留空=最近；目标收 insult，自己收 taunt；兼容入口，内部走 perform）
- ✓ soothe 安抚（对目标怒者：`target` 可指定，留空=最近发怒 NPC；目标收 soothe）
- ✓ vandalize 搞破坏（对最近 prop：范围内目击 NPC 收 attacked）
- ✓ hide 躲藏（回家并隐藏贴图/黄环，离状态自动显形）
- ✓ say 说一句（`line` 台词行 ID 必填、`target` 可选；文本只在数据池，AI 层零文本；
  回应时 target 留空 = 当前事件来源，独白不产生回应事件）

### 条件系统（2026-11-17 重构：框架条件 + 业务条件两张表）

**框架条件（`param_schema.json` 的 `checks`，8 条）**：大于 / 大于等于 / 小于 / 小于等于 / 等于 /
不等于 / 存在 / 总是。一个算子节点只带 **左值 + 比较值**；左值来自数据表 `left_values`（15 条）：
黑板变量、当前状态时长、敌人数、回合数、血量比例、队友最低血、法力比例、状态条数、金币、
当前小时、物品数量、任务状态值、自身有状态、目标有状态、技能可用。加一种左值 = 参数表加一行 +
`left_value.gd` 加一个读法，不新增条件。

**业务条件（`business_conditions.json` + `Assets/Scripts/AI/nodes/business/`，20 个）**：
靠近主角 / 远离主角 / 靠近敌人 / 在雨中 / 远离雨区 / 靠近落点 / 已栖息 / 在空中 / 靠近家 /
靠近点位 / 白天 / 夜晚 / 附近有 NPC / 附近有发怒的 NPC / 附近有可破坏物 / 对话中 / 随机概率 /
敌方有首领 / 敌方有远程 / 敌方有治疗。
它们**不是**框架 `checks` 里的一条，而是**图里的独立节点类型**：卡牌标题就是「在雨中」，
「添加节点 → 业务条件」里直接点，放进图里照常连线；选中后在侧栏改它自己的参数。
加一个业务条件 = 业务表加一条 + 加一个实现文件，框架参数表不动。

- 旧的比较类条件名（bb_gt、hp_below、has_status、hour_gt …）已移除，数据迁移成「算子 + 左值」；
  30 个业务条件节点迁移成独立节点类型（`type` 直接是 `in_rain` 这类 id）。
- 组合条件（all / any / not）里的叶子仍按 id 引用；业务 id 在组合里由注册表找到实现，
  框架 `checks` 里没有它们。

### 条件节点的实现方式（重构后的架构）
- 框架算子：`Assets/Scripts/AI/nodes/conditions/<id>.gd`；业务条件：
  `Assets/Scripts/AI/nodes/business/<id>.gd`。都实现 `evaluate(cond, actor, ctx, low_hp)`。
- 注册表 `Assets/Scripts/AI/nodes/node_catalog.gd`：`CONDITION_SCRIPTS`（框架，含 true/false/never 别名）
  和 `BUSINESS_SCRIPTS`（业务节点类型）两张表。
- 解释器：`AILogic.check_condition` 只做组合语义 + 按 id 派发框架算子；`AIService._run_bt_node`
  先按节点类型查业务注册表，命中就直接跑那个业务节点的实现。解释器不认识任何具体条件。
- 左值解析在 `left_value.gd`：每个左值返回 {ok, value}，ok=false 时比较一律不成立。
- 一致性探针：参数表 ↔ 框架注册表 ↔ 磁盘文件；业务表 ↔ 业务注册表 ↔ 磁盘文件；
  业务 id 不许混进框架 checks；参数表左值 ↔ left_value.gd 读法。

### 黑板
- ✓ 每单位一块（uid 为键），主图 / 引用的 BT / 子树共用
- ✓ 图里 set/add 写；条件 bb_* 读（数值比较 + 文本相等 + 有键）；执行器可读写
- ✓ 面板（2026-11-15 可视化改版）：「黑板」页签是图级变量表——变量名（英文键）/ 中文名 / 类型（数值·文本·开关）/ 初值可增删改；图中 set/add 与 bb_* 从下拉里选变量，不再手写键
- ✓ 图里用到的键自动列出来（含使用处）；`emotion.*` / `target.npc` / `cd.*` / `event.*` / `self.state`
  作为系统键只展示、不自动登记
- ✓ `event.id` / `event.source` / `event.target`：接收方的待处理事件（单槽、TTL、消费即清）
- ✓ `self.state`：当前对外状态名（执行器每拍镜像，只读；图里禁止写入 `self.*`）——
  守卫式 BT 用它 + `state_time` 复现“停留 N 秒再切换”和双阈值迟滞
- ✓ 单位第一次跑图时，按变量表初值补进它的黑板（已有值不覆盖；emotion.* 由情绪层唯一写）

## 二、第一批（① → 2026-11-14 已落地，dialogue_active 顺延到 NPC 执行器）

### 生活动作（✓）
- ✓ goto 走到指定点（格子坐标、到达半径、速度；ctx.point_dist）
- ✓ flee 逃跑（背向主角跑，不触发战斗）
- ✓ follow 跟随（跟主角保持距离，不触发战斗）

### 生活条件（✓）
- ✓ point_near（到达当前 goto 点位）
- ✓ is_day / is_night（白天/夜晚）
- ✓ hour_gt / hour_lt（小时大于/小于）
- ✓ dialogue_active（对话中）—— NPC 执行器已接；对话开始/结束暂停与恢复

### 消费端（✓）
- 动作 → monster_brain（地面执行器）+ NPC 执行器（world_view，接管原硬编码散步）
- 条件 → monster_brain / NPC ctx（时钟、goto 点位距离、对话状态）

## 三、待系统（②）

### 战斗动作（棋战）
- ✓ defend 防御（当回合第一次受伤减半；出手时挂 defending，回合开始清）
- ✓ retreat 撤退（按可达格最大化远离最近敌人，走 move 计划）
- ✓ use_item 使用道具（2026-11-14 接手会话落地：items.json 消耗品行 `battle_use`（target self/ally/enemy + heal/mp/status，数值全数据驱动；小血瓶 heal 60，火把无 battle_use = 棋战不可用）；`grid_battle` 阵营道具池（蓝方=背包快照、红方=敌 raw `battle_items`）+ `use_item` 真实结算（扣池/记账/算行动）+ 战后按 `items_used` 扣背包；ctx 喂 `items` 复用 has_item 条件；AI 计划真实化：叶子 `item` 指定、没写按池序自动挑、目标非法自动兜底；探针 tests/_battle_item_probe.tscn 53 条）

### 战斗条件
- ✓ mp_below（棋战 ctx 已喂 mp / max_mp；value 走百分比写法）
- ✓ status_count_gt（棋战 ctx 已喂 status_count）
- ✓ enemy_type_boss（棋战 ctx 已喂 enemy_boss）
- ✓ has_status / target_has_status（ctx.status_ids / target_status_ids；面板「参数名」填状态 ID）
- ✓ skill_ready（ctx.ready_skills；面板「参数名」填技能 ID）
- ✓ enemy_type_ranged / enemy_type_healer（棋战 ctx 按敌方技能判定）

### 生活结构/动作
- ✓ patrol_route 多点巡逻（地面执行器按点列循环 + 点间停留）
- ✓ guard_point 驻点（到位站住 + 警戒半径转向）
- ✓ random_chance（执行器每次进入状态摇一次 ctx.roll，同状态内稳定）
- ✓ gold_gt（世界 ctx 喂 DataMgr 金币）
- ✓ has_item（世界逻辑拍缓存背包 def_id→qty）
- ✓ quest_state（任务 ID 表 + QuestMgr 状态：0 未接/1 可接/2 完成）

### 分类AI / 角色特定AI（✓ 数据+解析+消费端 2026-11-14）
- ✓ heroes.json 加 role（剑客 warrior / 蚌精 tank / 狐灵 healer）与 ai 覆盖字段
- ✓ 分类图 role_warrior / role_tank / role_healer（面板可编辑）
- ✓ 解析链：角色特定 ai > role_<role> > 空（meta_logic._resolve_ai）
- ✓ 玩家战斗托管开关（2026-11-14 核实已接：战斗 UI「托管」CheckButton（tactics_view.tscn AiToggle）开启后蓝方回合走 `_auto_turn → ai_plan`，role_* 分类图驱动、角色特定 ai 覆盖；出招来源探针在 tests/_battle_item_probe.tscn——树计划 vs 空 ai 不问 AI 的兜底）

### NPC 日常（✓ 2026-11-14 第二批；事件源第三批）
- ✓ NPC 执行器（world_view 接管原硬编码散步，走 ai_graph → choose_intent → ClickControl；对话暂停/朝向/黄环/遮挡保持不变）
- ✓ 情绪计算层（emotions.json：事件加减 + 性格系数 + 衰减；唯一写情绪；黑板镜像 emotion.*；行为图写 emotion.* 被拒）
- ✓ 情绪示例（`小翠_bt`：生气>感动>开心>平静 四支按阈值选，动作直接内联；对话一次发 talk 事件；狐妖·小翠已挂 `小翠_bt`）
- ✓ 性格系数：npc 行 personality（kind/grumpy/default）→ apply_emotion_event 时生效
- ✓ gift 事件源（2026-11-14 接手会话：对话 request 触发器交付成功 = 送礼 → dispatch `EMOTION_EVENT{event:"gift", npc_id/object}` → world_view 按 id 找 NPC 转交情绪层；EMOTION_EVENT 主题首个消费端落地）
- ✓ reunion 事件源（2026-11-14 接手会话：对话开始判久别——上次对话隔了 `emotions.json reunion_days`（默认 3）个游戏天再开口，先发 reunion 再发 talk；天数记 NPC 单位 `last_talk_day`；首次见面不算重逢）
- ✓ happy 情绪闭环（`小翠_bt` 的「开心」支：wander 小半径雀跃；送 3 次礼 happy 过阈值即走这支，性格系数照常生效）
- ✓ attacked 事件源（2026-11-14 主管拍板落地：attacked = **目睹威胁**——①英雄格进入 `perceive_radius_cells`（默认 8）内发一次，边缘检测离开半径+2 复位才可再发；②目睹开战：BATTLE_STARTED 开战点在感知半径内也发一次。消费端 world_view 1Hz 拍 + `_on_battle_started`；探针 tests/_ai_lod_probe.gd 第 16~23 条）
- ✓ 记忆可拔插分支（2026-11-14 定案：MemoryMgr 静态插座 + MemoryService 空壳 + NullMemoryService，缝线在 ai_service.apply_emotion_event——冲量乘 `bias(actor, source)`（空壳恒 1.0）并 `remember` 记一笔；拔掉记忆 AI 行为逐位不变，tests/_memory_probe.gd 24 条锁「空装=60 / 偏置2.0=100 / unbind=60」往返。落盘载体留待真实现，不写任何存档）
- ✓ AI 频率分级 LOD（2026-11-14 定案落地：`Assets/Config/data/ai_settings.json` 数据驱动——near_decision_interval（默认0=每拍）、far_decision_interval（默认1.0s）、view_hysteresis_cells（2）、perceive_radius_cells（8）、enabled；执行器带上一拍档位走门面 `view_tier(cell, was_near)`，视图侧滞回判定（进=视口矩形/离=外扩矩形）；移动插值照每帧，只降决策频率；第三档出活跃窗收执行器+物件回池=不渲染不思考，现有 `_sync_monster_brains` 不动）
- ✓ 情绪参数调制（2026-11-14 定案落地：angry/fear 值归一化 0~1 后乘系数——走速 ×(1+angry×0.5+fear×(-0.2)) 下限 0.3 倍；闲逛半径 +angry×1.0；系数在 ai_settings.modulation；无情绪层/空装 AIMgr 时与旧值逐位一致）
- ✓ 情绪调参面板（2026-11-14：内容在「AI 行为图」停靠面板的**情绪调参页签**（Addons/AiGraph/emotion_tuning_panel.gd）——emotions.json 字段按 JSON 键自动生成、**显示层全中文**（键→中文标签表，未知键回退加「未翻译」），4 通道实时模拟曲线 + 阈值线 + 注入回放；保存前自动备份；str_to_var 加载防整数格式漂移；tests/test_emotion_panel.gd 61 条，全程不碰真实 emotions.json 字节）
- ✓ AI 运行参数面板（2026-11-14：内容在「AI 行为图」停靠面板的**AI 运行参数页签**（Addons/AiGraph/ai_settings_panel.gd）——ai_settings.json 全部字段自动生成（含 2026-11-15 新增的人物走速倍率 / 社交扫描半径 / 对话暂停 / 恢复缓冲 / 默认 AI 图）、**显示层全中文**（总开关/视野内外决策间隔/滞回/感知半径/三个调制系数），保存写回+首存备份；tests/test_ai_settings_panel.gd 61 条，真实文件零字节改动。**注意：ai_settings 会话内缓存，面板改完要重进世界才生效**（面板底部有提示））
- ✓ 面板合并定案（2026-11-14 用户拍板）：AI 只保留**一个**停靠面板「AI 行为图」；独立 dock 与多余工具菜单项已删，工具菜单只剩「重载 AI 行为图编辑器」；面板标题带版本标记——看到旧标题=跑旧脚本，重载项目即可。JSON 键保持英文（数据契约），中文只做显示层。
- ✓ 可视化改版（2026-11-15 用户拍板）：面板四个页签（行为图 / 黑板 / 情绪调参 / AI 运行参数）；节点参数不再让用户手写 JSON——`Addons/AiGraph/param_schema.json` 是唯一词表/字段表，面板按它生成中文控件（字段名、中文标签、默认值、取值来源全在参数表里）；顶栏只有一个行为树图列表、「引用图」、「指定 NPC / 技能 / 状态 / 物品 / 任务 / 情绪事件」都显示数据表里的中文名，存盘仍是英文 id。
- ✓ 纯中文 / 下拉式编辑（2026-11-15 用户复核返工）：界面**不出现图 ID、节点 ID、英文类型名**——节点按中文显示名选择（「状态：平静」「平静 → 生气」「条件：附近有 NPC」「动作：闲逛」）；图 ID 内部自动生成或沿用文件名，节点 ID 自动生成，冷却键内部用节点标识；**连接器全部下拉**（行为树节点选「父节点」），画布拖线仍可用；顶栏只保留一个图列表（只列行为树），选中即打开（不再有「打开」按钮）；「另存为新图」在内存里复制成带「副本」名的新图，点保存才落盘（不弹文件对话框）；黑板变量只填中文名 / 类型 / 初值，内部键自动生成或沿用节点里已有的键；「写变量 / 累加变量」必须先选已登记的黑板变量，没登记就不给自由输入（引导去黑板登记）；情绪事件选项直接来自数据表 emotions.json、技能标签选项直接来自 skills.json 的 tags，数据编辑器加条目这里自动出现。
- ✓ 分工定案（2026-11-15 用户口径）：**AI 面板只做下拉选择**。缺黑板变量 → 在「黑板」页签加；缺 NPC / 技能 / 状态 / 物品 / 任务 / 情绪事件 / 技能标签 → 在数据表（数据编辑器）里加；缺节点类型 → 由工程侧补参数表 + 运行时，不在面板里让用户造类型；缺连接 → 状态机过渡用来源/目标下拉接（该面板已随状态机删除）；**行为树的父子只由画布连线决定，不做下拉**（2026-11-17 用户否决父节点下拉）。面板保留手填的只有必须的字符串与数值：图名、状态名 / 说明、黑板中文名、已登记文本变量的写入值、各数值参数。技术 ID（图/节点/变量内部键）一律隐藏，存盘仍是英文键（运行时契约）。
- ✓ 编辑器只做行为树（2026-11-17 用户定案，取代 2026-11-15 的「切换 FSM / BT」规则）：顶栏没有类型切换，只有「新建行为树」；状态机节点类型、过渡、初始状态、导出/校验分支全部删除。
### 框架补全与消费端（2026-11-15 用户复核：框架必须由工程侧补全）

- ✓ 图级用途 `unit`（**2026-11-17 用户定案：只有两种——日常 / 战斗**，原来的 人物/怪物/飞鸟 合并成日常）：图 JSON 带 unit；面板按用途过滤动作/条件，图列表/引用图显示用途；引用图只列同用途行为树；校验会报“动作/条件不支持当前用途”。旧图打开时按词表推断用途（出现棋战动作/条件就是战斗，其余一律日常），保存写回。
  合并的代价：日常词表是人物+怪+飞鸟的并集，编辑器不再阻止在 NPC 图里选“盘旋/追击”，运行时执行器不认识的动作会被忽略——这是用户明确要的简化。
- ✓ 面板词表与参数分离：`Addons/AiGraph/param_schema.json` 的每个动作/条件带 `units`；参数表是唯一词表/字段表，执行器按用途消费。
- ✓ 树形布局（2026-11-16 用户定案）：行为树按「根在上、子节点下一层、父节点居中于首尾子节点」自动排布；节点宽 200 + 间隔 40、层高 160，同层不重叠。画布换成 `tree_graph.gd`：隐藏 GraphEdit 自带左右端口曲线，按树形习惯画「父节点底部 → 水平总线 → 子节点顶部」的直角折线，线宽按屏幕像素固定，缩小时仍可见；连接数据仍由 GraphEdit 维护。手动拖过节点后保留位置（`editor.layout_manual=true`），工具栏「整理布局」恢复自动排布；打开时根节点居中。
- ✓ 条件组：条件节点支持 单一 / 全部满足 / 任一满足 / 取反 的树形编辑（数组、all、any、not 任意嵌套，`bird_flight_bt` 可改可存）；单条件取反用组模式表达。
- ✓ NPC 执行器补全：`follow`（感动跟随真的跟主角）、动作 `speed` 写回单位模型走速（speed × 情绪倍率；缺省用基准）、通用 `hold`（含 wait 的最短持续，NPC 动作共用字段）、对话暂停开关（ai_settings.npc_pause_on_dialogue，关掉后由 dialogue_active 分支决定）、天气 ctx（in_rain/rain_far 对人物/地面怪可读）。
- ✓ 硬参数暴露：npc_walk_speed_scale / npc_social_scan_radius / npc_dialogue_resume_buffer / npc_default_ai 进 ai_settings + 中文面板；wander 加「闲逛中心（出生格/当前位置）」；face 加「朝向（主角/指定点）」；社交动作加 `once` / `repeat`；过渡加优先级；情绪阈值与图过渡不一致时面板给提示（不阻止保存）。
- ✓ 引用/内容键：引用图旁「打开」按钮；`npc_daily` 旧图改名「NPC 日常（旧占位）」、`城镇日常_bt` 改名「NPC 日常（生活）」，不再出现无意义 (2)；面板显示当前图被哪些 NPC 使用 + 对白表覆盖；状态动作整行是可点列表按钮（当前条高亮），「＋动作/＋条件」固定在列表上方；点条目打开独立编辑窗口（动作/条件下拉和参数在窗口内完整展开，上移/下移/删除本条在窗口底部），不再受侧栏窄高限制；状态属性不显示技术数据键（对白属于内容数据），黑板页只给中文情绪对白说明。
- ✓ 新增探针：`tests/_ai_param_probe.gd` 锁“参数表字段 ↔ 用途执行器读取”；编辑器探针覆盖用途过滤/多动作/条件组/任意来源/优先级/follow/speed/bb_str_eq 等。live 探针固定白天时钟，不再赌系统时间。
- ✓ 明确未做（P2，需立项）：区域/室内外、最近设施/schedule/affinity、通用 emit_event、NPC 战斗 parity（chase/engage/flee）、棋战 move/approach、真正的定时等待（BT Running）、共享冷却键/巡逻循环模式、vandalize 碎裂/生活动作美术。

- ✓ 性能探针：tests/_ai_perf_probe.gd（BT ≈22µs/次 @ 4 万次；合成世界级段：真图 monster_guard_bt 2000 怪单拍全量决策 ≈250ms，远超 16.7ms 帧预算 → 活跃窗策略成立，阈值 1000ms 只拦数量级退化（正常 250~290ms，留 4 倍余量避免并行跑探针时误报）。2026-11-17 状态机移除后已删掉原 FSM 对照段）+ tests/_ai_world_window_probe.tscn（真地图活跃窗：14~27 只怪按 seed 波动，每怪单拍全链 ≈40~85µs（决策+寻路+挪格），真入口单帧 ≈0.5~1.8ms，远低于 16.7ms 帧预算；战斗态守卫会在遭遇战时让怪空转，探针已放行并注明）

### 执行器分体与门面铁律（2026-11-14 主管架构审计整改）

- ✓ NPC 执行器拆件：`npc_brain.gd`（628 行，26 个执行器函数，全体 NPC 共用一个实例）+ `npc_world.gd` 门面（Callable 注入）；`world_view.gd` 保留同名薄转发+装配（`_setup_npc_brain`），行为零变化（5606→5290 行，AI 逻辑不再寄生视图）。三套执行器对位：怪=monster_brain+monster_world、鸟=bird_brain、NPC=npc_brain+npc_world。
- ✓ 生活动作时长单源：`AIModelDefine.LIFE_DURATIONS`（sit/sleep/work/eat/use_object），monster_brain/npc_brain 两侧只起别名引用，数值不许再写第二份。
- ✓ 走格采样单源（2026-11-16 wander 试点）：`walk_logic.gd` 只放纯计算——16 次采样/跳过原地/(半径, 原点)挑格、到点歇息（数字或 [min,max]）、失败重试 0.6s。怪物与 NPC 各自只提供“这格能不能站”的回调（怪物一次问 `cell_free`，NPC 是英雄格/边界/地形/占用分开判），并各自保留迈步实现（怪物格子推进 / NPC ClickControl）。`follow` 与两个寻路门面（`_valid_path` / `_npc_walk_to`）是刻意例外，已在函数注释标明；home/goto/face/patrol_route/guard_point/定时生活六个动作待后续按同一模式迁移。
- **门面铁律**：执行器（RefCounted，npc_brain/monster_brain/bird_brain）**禁止直接调 Kernel/DataMgr/QuestMgr/ClockMgr 等 autoload**，全部走门面 Callable（`talk`/`gold`/`items`/`quests`/`view_tier` 等）。理由：autoload 直调会让执行器在 `--script` 无头探针下编译失败（Identifier not found，曾连锁编辑器弹窗）、破坏「执行器不认视图/全局」的插座原则。缓存生产者（_build_item_counts/_build_quest_states 每秒刷缓存）留在视图侧，执行器只读门面缓存，避免缓存自喂死循环。
- ✓ 词表一致性锁：tests/_ai_vocab_probe.gd 35 条——参数表 param_schema.json ↔ ai_logic 条件白名单 ↔ WORLD/BATTLE_ACTIONS + 执行器动作 match 全对照，豁免集合显式登记；并断言参数表里已无状态机节点类型分组。

### 分层边界：框架 ≠ 剧情内容（2026-11-14 主管拍板）

- **AI 框架只交付机制与能力**：情绪通道/事件源/调制公式/LOD/图执行 + 编辑器（可编辑的图模板与写法示例）。框架保证"任何 NPC 挂上任意图就能跑"。
- **给哪个 NPC 挂哪张图、什么性格、什么数值、演什么——属于剧情/内容配置**：在 npcs.json 行填 `ai`/`personality`、在编辑器配图，按剧情进度决定。工程侧不预设、不批量安排、不把"某 NPC 要不要挂情绪机"列为工程待办或汇报项。
- 现有挂载（小翠挂 `小翠_bt`）是演示示例数据，不是框架对剧情的规定；商人/道人保持 城镇日常_bt 是内容现状，等剧情需要时由内容侧自行配置（一行数据，无需改代码）。

## 四、待美术 / 交互（③）—— 逻辑已接，表现待美术

- ③ sit 坐下（逻辑✓：到位/计时/循环；**视觉占位已落 2026-11-14**：头顶动作字「坐」+ 状态切换自动挂/清，见 world_view 生活动作视觉占位段；真坐姿动画待美术）
- ③ sleep 睡觉（逻辑✓；**视觉占位已落**：头顶「Zzz」+ 角色贴图调暗 0.55/0.55/0.62，离开自动恢复；真睡姿动画待美术）
- ③ work 工作（逻辑✓；**视觉占位已落**：头顶「工」；真工作动画待美术）
- ③ eat 吃饭（逻辑✓；**视觉占位已落**：头顶「食」；真吃饭动画待美术）
- ③ use_object 使用物件（逻辑✓；**视觉占位已落**：头顶「用」；真交互表现待美术）
- ✓ talk 交谈（NPC 执行器：主角在 dist 内发 NPC_TALK_REQUESTED；怪只转向）
- ✓ face 转向（逻辑✓）

### 生活动作视觉占位（2026-11-14 主管口径：不伪造动画，先给状态反馈）

- `world_view.gd` 生活动作视觉占位段：`LIFE_ACTION_MARKS`（动作→头顶字，集中可调）+ `LIFE_SLEEP_DIM`（睡觉暗色，只调角色 sprite，不碰影子/黄环/头顶挂件）。
- 挂点 = NPC 状态切换块（`_tick_npc_ai`）：换状态先撤旧视觉，新状态是生活动作才挂；AI 回落兜底也清。探针 17 条含 enter/exit/真实切换清旧 5 条断言。
- 现有日常图（城镇日常_bt）只有 home/wait/wander，生活动作当前无图消费——占位是为将来挂图即得视觉；美术贴图到位后删占位函数换动画驱动。

## 五、结构节点（2026-11-14 全部落地；2026-11-16 补优先级选择）

- ✓ sequence / selector（顺序 / 选择；BT 根与分支的基础逻辑）
- ✓ priority_selector（2026-11-16 补：直接子节点的 `props.priority` 数字大的先执行；同级保持连线顺序；面板在子节点属性里显示「优先级」）
- ✓ parallel（单动作并行：条件并行跑，动作取第一个 halt）
- ✓ random_selector（用执行器每次进入状态摇的 ctx.roll 稳定选支）
- ✓ cooldown（黑板 cd.<key> 时间戳；冷却中整支失败）
- ✓ inverter / repeat / subtree（取反 / 重复 / 子树复用）
- ✓ force_success / force_fail（控制糖，运行时已支持）
- 添加节点下拉按参数表 `group` 分组：基础逻辑 / 装饰器 / 复用 / 叶子；分组标题是禁用项，不会当成节点类型添加。

### 真多动作并行：明确不做（2026-11-14 主管复核定案）

**结论：保持单动作语义，不升级 Running/多动作运行时。** 理由三条：

1. **零消费端**：`Assets/Config/ai` 现有全部图（monster_guard_bt / 城镇日常_bt / 小翠_bt / role_* 系 / enemy_* 系 / bird_flight_bt）没有任何节点用 `parallel`（全目录 grep 0 匹配）。按本表验收口径"没有消费端的节点不落"，运行时升级同理——先有需要"边跑边追"的图，再升级运行时。
2. **执行模型冲突**：本表与交接文档 1.2 定案"一拍只产出一个动作；长动作的持续由执行器承担，BT 每拍从根重估、无 Running 记忆"。真并发要求 BT 持有跨拍 Running 栈（每节点状态记忆 + 中断语义 + 多动作输出），与"每拍从根重估"直接矛盾；落地 = AIService + 世界执行器 + 战斗计划器三处接口翻新，不是局部升级，现有 579 条探针断言的行为语义全部要重校。
3. **收益已被拿走**：当前"条件并行 + 动作取第一 halt"已覆盖并行的主要用途（同拍多条件判定）；棋战的"边走边打"由 move_then_skill 计划承担、世界侧持续行为由执行器承担。

**重启触发条件**：第一张真正需要多动作同拍持续的图出现时（面板可编辑 parallel），先在本表登记该图（消费端），再立项升级运行时。语义锁定探针在 tests/_ai_graphs_probe.gd（"parallel: 单动作语义"断言，28 条之一）——升级时它会红，属有意设计，提醒改语义必须连执行模型一起重审。

## 六、黑板键约定（2026-11-15 可视化改版后定稿）

- `emotion.*`：情绪数值（anger / moved / fear / happy），情绪层唯一写；面板显示为「愤怒 / 感动 / 恐惧 / 快乐（情绪）」
- `target.npc`：社交动作选中的 NPC 表 id（BT 用 `set` 写，`provoke/soothe` 的 target 留空时由 AIService 从这里取）；面板显示「社交目标」
- `need.*`：需求值（hunger / energy / social…），日常系统写
- `fact.*`：世界事实（last_seen_hero、dialogue_target…），执行器写
- `tmp.*`：图内临时变量（动作冷却、随机种子结果）
- `cd.*`：cooldown 节点自己写的冷却时间戳；面板显示「冷却键」
- 图里只读 `emotion.*`；写只走 set/add（行为节点不许直接改情绪，只发事件由情绪层裁决）
- 编辑器侧：以上系统键在「黑板」页签只展示使用处，不登记成用户变量；用户变量在变量表里定中文名 / 类型 / 初值，图里只选不写键

## 七、开发分工（建议的 agent 波次）

文件所有权先定死，避免并行改同一个文件：

- **Wave 1（并行）**
  - Agent A「生活执行器」：`monster_brain.gd` + `monster_world.gd` + `world_view.gd`（goto/flee/follow + ctx：时钟/对话/点位距离）+ 探针
  - Agent B「编辑器面板」：`ai_graph_panel.gd` + `tests/test_ai_editor.gd`（新动作/条件下的中文标签、默认值、结构化字段、图引用）
  - Agent C「战斗 ctx」：`grid_battle.gd`（+ 战斗侧 ctx 喂 mp/statuses/类型）+ 探针（可选，先不阻塞生活线）
- **Wave 2（串行，依赖 Wave 1）**
  - Agent D「NPC 执行器」：复用地面执行器接管 world_view 的 NPC 散步；对话暂停/遮挡/头顶气泡保持现状
  - Agent E「情绪层」：事件表 + 性格系数 + 衰减 + `emotion.*` 黑板；情绪层挂 `小翠_bt`（一支一情绪）
- **Wave 3**
  - 我：合流、全量探针、回归、面板手测清单
- **模型通道说明**
  - 本机 Agent 工具没有 model 参数，子 agent 的模型由 agent 定义决定，不能按任务指定；ZCode 是无 CLI 的 Electron 应用。ZCode 的 GLM-5.3-Flash 只能经本机网关 `127.0.0.1:8788` 当“生成/审查工人”调用（已实测可用，中文需 UTF-8 文件传参），不能自主读写仓库/跑探针。

## 八、验收口径

- 每个节点三件套：面板中文项 + 默认参数 + 运行时消费端 + 探针至少一条断言。
- 没有消费端的节点不落（避免死节点）；暂缓项只在表里登记。
- 面板交付必须报：停靠面板名 + 点哪里 + 需要重载插件。

### 探针清单（2026-11-14 接手会话收尾 + 主管复核返工，全绿）

统一命令：`C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe --headless --path . <目标>`。

| 探针 | 断言数 | 覆盖 |
| --- | --- | --- |
| `--script res://tests/test_ai_editor.gd` | 349 | 编辑器面板全量（图定义打开/校验，含六张真 BT 图；2026-11-15 加可视化参数/中文显示/黑板页签/条目编辑窗口/树形布局/直角连线；2026-11-16 加优先级选择/分组下拉/节点折叠与拖动子树跟随/结构节点摘要与类型说明/小地图白边；2026-11-17 删掉状态机 26 条断言，改为「只做行为树」契约；同时修掉一处调用已删 `debug_state_actions` 导致的脚本错误，被它跳过的 14 条断言恢复运行） |
| `--script res://tests/_ai_vocab_probe.gd`（新） | 71 | 词表一致性：参数表 param_schema.json ↔ ai_logic 白名单 ↔ 执行器动作 match（豁免显式登记） |
| `--script res://tests/_ai_param_probe.gd`（新 2026-11-15） | 393 | 参数消费链：参数表字段必须有用途/执行器读取；动作/条件 units 合法；point/bb_value 字段按 x/y/value 校验 |
| `--script res://tests/_monster_brain_probe.gd` | 32 | 怪执行器动作语义 |
| `--script res://tests/_ai_graphs_probe.gd` | 28 | 黑板/子树/结构节点（含 parallel 单动作语义锁定 + 图级黑板初值播种 + priority_selector 优先级/回落/同级顺序）；2026-11-17 状态机移除后删掉跑图/过渡优先级两段 |
| `res://tests/_battle_ctx_probe.tscn` | 41 | 棋战 ctx 喂值（含 ctx.items 同形状兼容） |
| `res://tests/grid.tscn` | 135 | 战斗核全量回归 |
| `--script res://tests/_emotion_probe.gd` | 14 | 情绪层基础（talk→moved→衰减） |
| `--script res://tests/_emotion_event_probe.gd` | 43 | gift/reunion/attacked 事件→情绪→换图 + reunion_days + 性格系数 + 阈值双份一致性/迟滞 |
| `--script res://tests/_memory_probe.gd`（新） | 24 | 记忆可拔插：空装=60 / 偏置2.0=100 / unbind=60 往返 + remember 计数 |
| `--script res://tests/_ai_lod_probe.gd`（新） | 28 | LOD 近/远档决策次数、enabled=false 旧行为、滞回不翻档、感知 fear 边缘复位、目睹开战、情绪调制乘区、空装一致（单元层，假门面） |
| `res://tests/_npc_daily_probe.tscn` | 23 | NPC 执行器 + 真世界事件源接线 + 生活动作视觉占位 + **真世界集成断言**（真档位 0/1、感知真拍 fear 0→20+armed 复位、小翠_bt 走「开心」支 gift×4→happy/wander）；0 NPC 时自动重试防 seed 波动 |
| `res://tests/_monster_ai_probe.tscn` | 31 | 怪 AI 图全链 |
| `res://tests/_monster_world_probe.tscn` | 8 | 怪世界门面 |
| `--script res://tests/_ai_perf_probe.gd` | 3 | 决策性能 + 合成世界级 2000 怪吞吐基线（原 FSM 对照段随状态机删除） |
| `res://tests/_battle_item_probe.tscn` | 53 | 棋战道具全链：池初始化/AI 计划/结算/兜底/红方道具/托管出招来源 |
| `res://tests/_ai_world_window_probe.tscn` | 5 | 真地图活跃窗执行器开销（怪数/每怪单拍全链/真入口单帧）+ LOD 普查断言（英雄格==0、near+far==window） |
| `--script res://tests/test_emotion_panel.gd`（新） | 61 | 情绪调参面板：字段自动生成/模拟曲线/保存写回+备份/真实文件零字节改动 |
| `--script res://tests/test_ai_settings_panel.gd`（新） | 61 | AI 运行参数面板：字段遍历/保存写回+备份/类型不漂移/真实 ai_settings.json 零字节改动 |
| `--script res://tests/_npc_social_probe.gd`（新 2026-11-15） | 46 | 社交词表：三个距离条件 + 挑衅/安抚/破坏/躲藏消费端 + 同状态只发一次 + ctx 近邻快照 + 三张真图状态迁移（贤妻躲→探头→回怒） |
| `res://tests/_npc_social_world_probe.tscn`（新 2026-11-15） | 18 | 真世界：固定组 grp_ai_test3 落点、三个 NPC 挂图、真近邻、泼皮 taunt→商贩 soothe、贤妻 insult→hiding→hide（不可见）→探头显形→回 angry |
| `--script res://tests/_monster_scheduler_probe.gd`（新 2026-11-15） | 17 | 怪物统一列表分帧：移动每帧全跑、思考预算轮转不饿死、预算 0 至少一只、空位跳过、真执行器移动/思考拆分与 LOD 累计 |
| `--script res://tests/_bt_independence_probe.gd`（新 2026-11-16） | 36 | 纯 BT 结构：无 fsm 段、照常出动作、state_name 不泄漏、对外状态名覆盖 |
| `--script res://tests/_mood_bt_probe.gd`（新 2026-11-16） | 15 | 小翠_bt 原生结构：13 个节点、四支按 生气>感动>开心>平静 选、纯阈值条件、动作直接内联（wander/follow）、对外状态名 |
| `--script res://tests/_npc_speech_probe.gd`（2026-11-16 迁移） | 13 | 对白层：按 ID 取词出泡泡、回传 expects_response、未知 ID 走默认行、无 tick（无自动选句） |
| `res://tests/_npc_speech_live_probe.tscn`（2026-11-16 迁移） | 4 | 真世界：对白层装配、不再按状态/情绪自动冒泡（开口只由 BT 的 say 决定） |
| `--script res://tests/dialogue_event_probe.gd`（新 2026-11-16） | 30 | 事件 ID 契约：投递/目标过滤/单槽/TTL/消费清除；`bb_has`/`bb_str_eq` 读 event.id；say 只透传 ID；参数表 say 词条 |
| `res://tests/_npc_say_line_probe.tscn`（新 2026-11-16） | 11 | 真世界 say 显示链路：按 ID 出泡泡、文本来自数据行、同句进聊天框、expects_response 回传、事件投递到目标黑板、非目标读不到 |
| `--script res://tests/_bt_native_probe.gd`（新 2026-11-17） | 73 | 八张树结构（根选择器/无黑板阶段变量/无 set 阶段写入/无旧骨架）+ 六张主树行为优先级 + 对话分派 |
| `--script res://tests/_bt_layout_probe.gd`（新 2026-11-17） | 24 | 自动布局锁：同一父节点的孩子必须同一行（顶端 y 相同）、卡片零重叠、孩子全在父节点下方；八张图各 3 条 + 打印包围盒 |
| `--script res://tests/_bt_wiring_probe.gd`（新 2026-11-17，**要真窗口**） | 4 | 侧栏无「父节点」下拉；用鼠标从父节点右端口拖到子节点左端口能真的落下连线，`_parent_of` 读到的就是它（父子关系的唯一入口） |
| `res://tests/_path_editor_probe.tscn` | 90 | 轨迹编辑窗口 + 面板接线（路径数据/窗口/记录库/动作与条件下拉/类型下拉即时转换/真图整链导出） |
| `--script res://tests/_walk_logic_probe.gd`（新 2026-11-16） | 17 | 共用走格件 WalkLogic（wander 试点）：采样半径/16 次/跳过原地、可站谓词、停止条件、歇息时长与改造前两份实现逐位对账 |

合计（2026-11-17 状态机移除后重跑）：panel 349 / vocab 71 / param 393 / graphs 28 / independence 36 / native 73 / mood 15 / path 90 / layout 24 / wiring 4 全绿；`_fsm_path_probe` 随状态机删除，原先的 2 条旧失败一并消失。其余计数沿用上轮。

## 九、补充候选（ZCode GLM-5.3-Flash 评审，2026-11-14）

由本机网关 `127.0.0.1:8788` 的 `zcode/GLM-5.3-Flash` 对总表做缺口评审，建议项（尚未拍板，标 ②/③ 表示依赖）：

- 【战斗】attack 普攻（cast 的别名，tag=attack）—— ② 可做，避免每棵树手写 cast+tag
- 【战斗】select_target 选目标写黑板（最近/最脆/仇恨最高）—— ② 与 cast 的目标选择重叠，先不单列
- 【战斗】in_battle 战斗中/脱战（根分流）—— ② 世界与棋战分属两套执行器，先不单列
- 【战斗】受击/仇恨条件（近 N 回合被打过/被嘲讽）—— ② 棋战 ctx 补事件标记
- 【战斗】force_success / force_fail / retry 装饰器 —— ✕ 与暂缓的装饰器同因（无记忆），retry 需要尝试计数
- 【生活】schedule 日程查询（按时段把"该去哪/做什么"写入黑板）—— ② 需要日程数据表；比逐时段条件分支省节点
- 【生活】find_nearest 最近设施查询（空床/椅子/工作台写入黑板）—— ② 需要设施索引；use_object/goto 的前置选点
- 【生活】affinity 好感度/关系条件 —— ② 需要关系数据表
- 【生活】in_region 区域/室内外/禁区判定 —— ② 需要分区数据
- 【生活】emote 表情/动作/音效 —— ③ 需要表现层

评审备注：该通道是原始模型（不是 agent），长回答会先消耗大量推理 token；`max_tokens` 给到 8192 才拿到正文，不能自主读写仓库或跑探针。

## 十、社交动作与 AI 测试场景（2026-11-15）

### 10.1 词表（通用能力，不含人名/剧情）

- 条件：`npc_near` / `npc_angry_near` / `prop_near`，都吃执行器每拍喂的 ctx 距离
  （`npc_dist` / `npc_angry_dist` / `prop_dist`，格；扫描上限 `SOCIAL_SCAN_RADIUS=12`）。
  "发怒"按情绪层 `current_emotion == "angry"` 判定（阈值仍由 emotions.json 定）。
- 动作：`provoke` / `soothe` / `vandalize` / `hide`（面板中文：挑衅 / 安抚 / 搞破坏 / 躲藏）。
  - `provoke`：走到目标 NPC（`target` 指定 id，留空=最近；`dist` 搜索半径默认 6 /
    `reach` 到位距离默认 3.5）→ 目标收 `event`（默认 `insult`），自己收 `self_event`
    （默认 `taunt`）；`hold`/`focus` 默认 4/4.5 秒。
  - `soothe`：走到目标发怒 NPC（`target` 可选，留空=最近）→ 目标收 `event`
    （默认 `soothe`，降怒/降惧）。
  - `vandalize`：走到最近 `type=prop` 物件 → `witness` 格内（默认 6）目击 NPC 收 `event`
    （默认 `attacked`）；物件碎裂表现暂缺（占位口径）。
  - `hide`：走回出生格 → `hidden=true`，角色贴图与黄环一起隐藏；状态切走由 `_npc_life_visual_exit` 统一显形。
  - 情绪事件名与距离参数都写进动作 props（面板属性 JSON 可改），执行器只认事件名，不认剧情。
  - 四个动作同状态只触发一次（`unit.act_fired`），节奏由图的状态时间/过渡控制，不在执行器写冷却。
- 跨 NPC 情绪全部走 `EMOTION_EVENT` 主题（门面 `emotion_event`），执行器不直调别人的情绪层。

### 10.2 示例场景（内容配置，不是框架规定）

- `npcs.json` 三行：`npc_ai_rogue`（泼皮·癞三，rogue）、`npc_ai_wife`（浣衣娘子·柳氏，kind）、
  `npc_ai_vendor`（货郎·王二，shrewd）；各自带同 id 的对话文件。
- 图：`泼皮_bt`（闲逛→挑衅→破坏→夜里回家）、`贤妻_bt`（平静↔生气↔躲藏↔探头）、`商贩_bt`（守摊↔安抚→夜里回家）。
- 数据：`emotions.json` 加 `taunt {angry:+15}`、`soothe {angry:-35, fear:-10}`，性格 `rogue` / `shrewd`。
- 固定落位：地图模板 `world.json` 的 `grp_ai_test3`（锚点 132,295，fixed=true），
  成员局部坐标：茅屋 (3,3)、贤妻 (5,2)、泼皮 (7,4)、石灯 (9,5)、商贩 (13,9)。
- **组内建筑整块占地（红格+通道环）会全部预约**：NPC/物件的局部坐标若落进建筑整块，
  生成器按"数据冲突宽容降级"把它改到盒内随机格（不是失败）。固定落点必须放在建筑 footprint 外；
  实测踩过一次：贤妻原本放门格、泼皮放在石灯通道环里，两个都被降级成随机落点。
- 观察口径：泼皮每约 8 秒挑衅最近 NPC；贤妻 3 次挑逗生气、4 次回屋隐藏 45 秒；
  商贩对 9 格内发怒 NPC 走过去安抚（taunt 让泼皮上头、soothe 把他压回去）。

### 10.3 大唐双龙传剧情场景（2026-12-18，内容配置）

- 目的：验证「动作 = 动画 key + 参数化情绪包 + 台词」这套通用表演动作能撑起一段完整剧情，全程不写角色专用代码。
- 数据：`npcs.json` 两行 `npcKouZhong`（寇仲，ai=`寇仲Bt`）/ `npcSongYuzhi`（宋玉致，ai=`宋玉致Bt`）；
  台词 6 条进 `npcSpeech.json` 的 `lines`（`kouzhong.startle` / `songyuzhi.trade` / `kouzhong.tease` /
  `songyuzhi.warn` / `kouzhong.mock` / `songyuzhi.calm`），前五条 `expectsResponse=true`，最后一条收场。
- 图：`寇仲Bt`（夜行 → 遇宋玉致近身就 `perform` 制住并说第一句 → 事件支线回嘴 → 僵持 6 秒回夜行）、
  `宋玉致Bt`（夜行 → 被制后按事件一句句顶回去 → 僵持 5 秒回夜行）。触发条件 `isNight` + `npcNear{key:"npcSongYuzhi", value:8}`
  + `cooldown 90 秒`；制住动作 `type=subdue`、`event=insult`、`line=kouzhong.startle`、`focus=3.5`。
- 节奏：每句 `say` 的 `hold` 控制轮次间隔；`focus` 与 `hold` 必须小于 `aiSettings.npcDialogueEventTtl`
  （本场景已调为 8 秒；世界逻辑拍 1Hz 记时，实际寿命会比 ttl 少最多 1 秒）。
  行为对齐已由 `tests/DatangBehaviorProbe.gd` 仿真锁住：白天转夜后六句严格轮转、聊天期间不动、结束后回夜行。
- 行为修复：社交停顿生效时（被制住 / 被搭话）`WorldNpcView.TickNpcUnits` 会立刻 aborts 正在走的路线，
  不会一边冒泡一边走完闲逛路；`AIService.ExpireEvents` 参数同名遮蔽成员时钟的旧 bug 已修
  （此前世界跑过 ttl 秒后所有对话事件会被 1Hz 拍立刻清掉）。
- 状态线修复：两棵树的 `lineNightFrom` 守卫原先只认 `nightWalk` 与空状态，白天闲逛切到 `idle` 后
  入夜再也回不到夜行线，会永久停在兜底闲逛（实机「完全没有交互」的根因）。
  现在守卫补上 `idle`，白天转夜仍能触发会面；`DatangBehaviorProbe` 也改成先白天 6 秒再入夜。
- 决策修复：远档（1 秒才问一次意图）下，被搭话方社交停顿结束时如果还没到决策拍，会先执行 `wander`
  开始走动；移动中 `TickNpcAI` 整拍跳过，等走完再问时 8 秒对话事件 TTL 已过，表现为「只冒出第一句，
  对方不回、各自散开」。现在 `NpcSocialFocusTick` 从生效跨到结束的那一拍置 `aiAskNow`，
  `NpcShouldAsk` 强制立刻问一次意图；`DatangBehaviorProbe` 用 `ViewTier=1` 远档锁回归（12/12），
  真世界 `tests/DatangLiveProbe.tscn` 走「白天 idle → 自然跨 21:00 入夜」路径验证六句完整（5/5）。
- 固定落位：随机地图模板 `world.json` 的 `groups` 增固定组 `grp_datatang`（锚点 500,510，fixed=true）：
  寇仲 (0,0)、宋玉致 (4,0) 两个局部坐标成员，落在心法 NPC 组下方，生成时清盒落位。
  NPC 行 `ai` 字段已指向 `寇仲Bt` / `宋玉致Bt`（数据编辑器「人物 → AI 模板」列）。

### 10.4 世界头顶名字标签（2026-12-19，表现层）

- 图层：`Assets/Scripts/Adventure/WorldNameTags.gd` 挂在 `MapRoot` 下，层深 `HERO_XRAY_Z - 1 = 4095`，
  位于黑雾（4096）之下，未探索区不漏名字；缩放按 1/zoom 反向抵消，屏幕上恒定 16 号字。
- 显示范围：全部 NPC、当前英雄角色、跟随队员一律显示；普通怪物不显示；精英怪（`teamKind=elite`）显示。
- 颜色与描边：己方（NPC / 英雄 / 队员）绿色 `FRIEND_COLOR`，敌方（精英怪 / 带 `hostile` 或敌对阵营的 NPC）红色
  `ENEMY_COLOR`，全部带深色描边（宽 4，色 `OUTLINE_COLOR`），任何地形都看得清。
- 气泡让位：`WorldMarkers` 的 NPC 标记与台词气泡底边按 `NAME_HEIGHT + NAME_GAP` 在屏幕像素上再抬高，
  名字在头顶、气泡在名字上方，互不遮挡；台词气泡再额外抬高 `SPEECH_STEM_LIFT=10` 给连线留高度。
- 对白归属：`WorldMarkers.TickSpeech` 不再把同时说话的气泡竖直叠罗汉。气泡相交时按说话人屏幕左右关系
  各让一半水平分开（`SPEECH_SIDE_GAP=8` 屏幕像素），气泡再高也不遮另一个人。
- 指向线头：每个气泡从底边中心伸出一段**黑色短弧**（`SPEECH_STEM_LENGTH=12`、宽 `SPEECH_STEM_WIDTH=1.6`、
  弧度 `SPEECH_STEM_CURVE=3` 屏幕像素，二次贝塞尔采样 7 点），朝说话人头顶方向弯一下即止，不再连到角色；
  线头挂在层深 4094 的 `WorldSpeechStems` 下层，比名字层 4095 更低，穿过名字时被文字盖住。
- 说话节奏：`NpcSpeech.SayLine` 回传这句气泡的 `seconds`；执行器 `NpcDeliverLine` 把下一句对话事件挂到
  `aiTalkEvent`，等气泡念完再加 `SPEECH_GAP_DEFAULT=0.8` 秒才投递，`TickNpcAI` 在 `aiTalkWait>0` 期间直接跳过
  执行并维持 `socialUntil`（`NpcHoldSpeech` 同时锁住听话人），双方站定面向对方不迈步。效果是任意时刻最多
  一个气泡、上一句读完才轮到下一句，不再出现两个人头上同时顶着一大堆字；有抢答需求时把 `seconds` 配短即可。
- 接线：`WorldLoader` 在 `SetupNpcUnits` 后调 `SetupNameTags`（先于 `SetupWorldMarkers` 建层），
  `WorldView._process` 每帧经 `WorldNpcView.TickWorldMarkers` 调 `TickNameTags`。
- 探针：`tests/NameTagProbe.tscn`（单测颜色 / 描边 / 锚点 / 气泡让位 / 并列分开 / 线头颜色长度弧度朝向 / 精英筛选，42/42）与
  `tests/NameTagLiveProbe.tscn`（真世界装载 + 并列双气泡连线实机截图 `tests/speechSeparationLive.png`，21/21）。

## 十一、怪物更新分帧（2026-11-15 主管定案）

**问题实测**：世界「走路」段单帧 90~800ms（绘制仅 1ms），不是 NPC 社交 AI 造成的
（6 个 NPC 的 `_tick_npc_units` 平均 0.57ms、峰值 2.6ms）。逐项拆开后的完整账：

1. 活跃窗内十几只怪同一帧同步走 A*：单只怪到主角一次寻路 0.3~63ms，15 只同拍重算叠加；
2. **怪每迈一格**走 `_on_store_object_moved` 时，交互层因"没登记过这个 id"触发
   `refresh()` 整表重建——单步实测 100ms+（这是 FPS 最低谷的直接原因）；
3. 同一步还触发物件层 `flush_order()` 整层重排 + 遮挡采样（单步 62~74ms）；
4. 同一步还触发鸟层 `refresh_monsters()` 全物件表扫描。
旧 perf 记录里「走路」峰值已有 137~177ms，说明这套每步重活在社交 NPC 之前就有。

**定案**：不用随机错拍。活跃窗内的怪统一进一份有序列表，移动每帧全跑、决策分帧轮转；
单次寻路再加节点预算兜底。新增 `Assets/Scripts/Adventure/monster_scheduler.gd`：

- `set_brains()`：世界侧在活跃窗同步后按明确顺序重建列表（字典/节点顺序不参与遍历）。
- `tick(delta)`：所有怪先 `tick_motion(delta)`（迈步插值、计时，不能降频）；
  再按时间预算轮转 `tick_think()`（问 AI + 动作规划 + 寻路），游标不重置/不饿死。
- 预算 0 也至少跑一只；列表含空执行器安全跳过。
- 执行器拆分：`monster_brain.tick_motion(delta)` / `tick_think()`；`tick(delta)` 保留兼容
  （单元探针/旧调用移动+思考各一次）。被跳过的帧时间攒进 `_think_delta`，LOD 询问节拍
  跨帧累计，不丢拍。
- 寻路节点预算：`world_view._find_path_budgeted()`，怪物门面用
  `ai_settings.monster_path_node_budget`（默认 400，0 = 不限）。400 节点实测约 4.8ms
  （不限时同一目标 61~63ms）；够不着的目标按 `_repath` 节拍重试，不把整张图跑穿。
- 可调参数（AI 运行参数页签，改完重进世界生效）：
  `monster_think_budget_ms`（每帧思考预算，默认 2.0 毫秒）、
  `monster_path_node_budget`（单次寻路节点预算，默认 400）。

**同轮修掉的每步重活（2026-11-15，缺一不可）**：

- 交互层：`interaction_service.move_object()` 对"表里没登记过的 id"直接早退，不再为本
  不是可交互物的怪（或树/普通道具）整表 `refresh()`。
- 物件层：怪挪格不再调用 `flush_order()` 整层重排；层序交给下一次 `_resort_sprites`
  （英雄换格/流式/镜头）统一校准，与 NPC 每步不重排同一口径。只有 token 离开视野还池时
  把层序缓存标记失效，防池节点复用后拿旧层序写到别的 token 上。
- 鸟层：威胁格表改为 `on_monster_added/removed/moved` 增量维护，不再每步 / 每次增删
  扫描整张物件表。

**验收口径**：真世界探针 `tests/_monster_live_perf_probe.tscn` 站到测试组跑 6 秒，
控制台只应出现一次 `MONSTER_SCHEDULER active budget=2.0ms path_nodes=400`；
`MONSTER_TICK_SLOW` / `MONSTER_SYNC_SLOW` 一条都不应出现。最终跑通记录为 0 条慢帧
（修复前同场景：每步 62~180ms，单帧聚合到 840~2100ms）。

- 诊断工具（只读，不参与全量断言）：
  `tests/_walk_cost_probe.tscn`——加载真世界、站到测试组，分段打印 NPC/怪/遮挡/交互/标记/
  寻路的真实耗时；`tests/_monster_live_perf_probe.tscn`——不关 `_process` 真跑 6 秒，
  靠上面的慢帧日志验收。

## 十二、NPC 对白层（2026-11-15 旧定案；2026-11-16 已被 ID 驱动对话定案取代）

> **取代声明（2026-11-16）**：对话泡泡属于 AI，AI 必须自己调用；新定案见
> `docs/NPC对话_ID驱动_BT定案_2026-11-16.md`。旧定案“不往 AI 框架加 `say` 节点”作废：
> 新增且只新增一个 `say` 动作词条（仍是现有“动作”叶子，不是新节点类型），
> `npc_speech` 降为按 ID 取词/显示，不再决定开口。下面保留旧实现记录，作为迁移前现状。

**旧定案（2026-11-15）**：不往 AI 框架加 `say` 节点。行为图只决定 `ai_state` / `ai_kind` / 情绪；
对白由独立表现层读这些状态，从数据挑台词，用头顶文字泡泡显示。执行器/行为节点不写台词，
换台词只改数据，不动图。

- 入口：`Assets/Scripts/Adventure/npc_speech.gd`（RefCounted）。世界视图在
  `_setup_world_markers` 之后 `_setup_npc_speech`，每帧 `_tick_npc_speech`。
- **找谁由 AI 图 + 黑板决定，不是对白层挑最近的人**：`npc_near` 条件支持 `key`（指定 NPC
  表 id）。泼皮的挑衅状态跑 `泼皮选目标_bt`（BT）：先判断贤妻在不在 8 格内 → 用
  `set` 把 `target.npc="npc_ai_wife"` 写进黑板；否则商贩；再否则清空 `target.npc` 找最近。
  动作 `provoke/soothe` 的 `target` 留空时，AIService 从黑板 `target.npc` 注入目标；
  执行器拿到后走到这个人面前。对白层的 `social_partner` 也是这个 target，
  所以“谁和谁说”由 BT 黑板决定，不是对白层按最近距离猜。
- 数据：`Assets/Config/data/npc_speech.json`，按 **NPC 表 id**（如 `npc_ai_rogue`）分
  `states` 和 `emotions` 两段；每段字符串或字符串数组，随机挑一句。另有
  `targets.<对方 npc id>.states/emotions` 目标专属台词：流氓对娘子说“柳家娘子…”、
  对商贩说“王二…”，贤妻回“癞三…”，商贩分别劝；没配目标句才回退通用句。
  台词按性格写，不写“我在挑衅/我在生气”这种状态名。
- 触发：① `ai_state`（再退 `ai_kind`）变化；② 情绪名变化（第一拍初始 calm 不算，
  避免进图时全员同时冒泡）；③ 某情绪值上涨 ≥ 8（连续被挑逗时每次都有反应）。
  每只 NPC 独立冷却 `4.2s`；`ai_paused`（玩家正在和它对话）时不自动说话。
- **先到人身边再开口**：挑衅/安抚动作走到 3.5 格内触发时，给双方挂
  `social_partner` / `social_until`（动作 props `focus`，默认 4.5 秒）；执行器在这段时间
  让双方站住、面向彼此。对白层的 `provoke`/`soothe` 状态句必须等 `social_partner`
  挂上且双方在 4.5 格内才说；没配对成功不说，杜绝“各走各的、各说各话”。
- **行为最短持续时间**：社交动作支持 `hold`（挑衅/安抚 4 秒、破坏 3 秒），期间执行器
  不换状态；加上图里的 `state_time_gt`，一次行为有明确的持续时间，不是每帧闪切。
- 显示：`world_markers.gd` 的 `say(id,text,seconds,tone)` 文字泡泡，跟 NPC token 走、
  到期自动收；有对白泡泡时暂时收起“!”/“...”图标，对话另一方的“...”也暂时收起，
  避免一张脸挂两个泡泡。边框色调按状态/情绪（angry 红、fear 紫、happy 金、moved 粉、
  calm 青），文字本身是对白。
- **靠近堆叠**：两个 NPC 靠近时，`_stack_speech()` 用屏幕矩形检测重叠，后放的泡泡
  往上叠到不遮挡已有泡泡（`tests/_npc_speech_probe` 有断言）。
- **底部聊天框**：每次 NPC 真正说出一句（有 speaker/target 的社交句或独白），
  world_view 同时 `_push_chat("说话人[对目标]：内容", "world")`，进入底栏聊天框；
  头顶泡泡和聊天框是同一句的两种表现，不另造第二份文本。对白层先处理
  `provoke/soothe` 的主动说话方，再处理对方反应，聊天框里的问题句排在回应句前。
- **隐藏/进屋**：NPC `hidden=true` 或 token 不可见时，文字泡泡和“!”/“...”一起收；
  对白层不再开口。贤妻的躲藏状态链是“躲 30 秒 → 探头 `peek` 3 秒（显形，可出一句
  探头台词）→ 回 angry 或 calm”，不再进屋就彻底结束。对话中说话方的另一伴的
  “...”也会暂时收起，避免一张脸上挂两个泡泡。
- 聊天框（玩家对话 UI）不回退、不替代：NPC 之间的对话走世界泡泡，玩家对话仍走聊天框。
- 探针：`_npc_speech_probe` 20 条（状态/情绪/对白按对方选句/冷却/暂停/跟随/到期/
  隐藏收泡/NPC 间 z 校正/无数据静默）、`_npc_speech_live_probe` 10 条（真 AI 挑衅 →
  两个 NPC 同时冒泡、双方配对且 ≤5 格、台词归属各自数据）。
- NPC 之间层序：`_sort_npc_z()` 在每帧 NPC 更新后按下沿 Y/同高 X 交换 NPC 自己的
  z 槽（不整层重排、不动物件层），解决两个人交错时遮挡错误。
- 当前示例数据：泼皮/贤妻/商贩三张表；其他 NPC 没配就静默，不硬编默认台词。

## 十三、用 BT 复现现有 FSM（2026-11-16 定案；2026-11-17 状态机已整套删除）

**目标口径**：把当时全部 FSM 的行为用**纯行为树**重新表达一遍，并**直接把运行时全部切到 BT**
（2026-11-16 用户口径：「现在 NPC 和怪的 AI 全部换成 BT」）。
硬约束：**新图与 FSM 不能有任何关联**——不是 FSM 套 BT，不引用 FSM 状态、不依赖状态机解释器；
七张新图各自是一张独立的行为树，删掉 FSM 分支后它们必须照常跑。
**2026-11-17 用户定案收尾**：FSM 解释器（`_run_fsm` / `_select_fsm_state`）已删，
`bird_flight.json` / `boss_control.json` / `npc_daily.json` 三张旧图已从仓库删除，
`npc_mood` / `npc_wife` / `npc_rogue` / `npc_vendor` 只留 `.bak` 快照。
下文表格里的「原 FSM」一列只为说明对应关系，磁盘上已不再有这些图。

### 13.1 复现清单（7 张，与原图一一对应）

| 原 FSM | BT 版 | 用途 | 对外状态名（与原图一致） |
| --- | --- | --- | --- |
| `monster_guard` | `monster_guard_bt` | 怪物 | guard / patrol / chase / engage / return |
| `bird_flight` | `bird_flight_bt` | 飞鸟 | cruise / land / perch / takeoff / flee / rain_escape（circle 原图无入边，保留在阶段体但不可达） |
| `boss_control` | `boss_control_bt` | 棋战 | probe / control / finish |
| `npc_mood` | `小翠_bt` | 人物 | calm / angry / moved / happy |
| `npc_wife` | `贤妻_bt` | 人物 | calm / angry / hiding / peek |
| `npc_rogue` | `泼皮_bt` | 人物 | idle / provoke / vandalize / night |
| `npc_vendor` | `商贩_bt` | 人物 | idle / soothe / night |

`npc_daily`（旧占位，空过渡、无人消费）不做：没有行为可复现。

### 13.2 写法（每张图同一模板，三层，全用现有节点）

```
selector(root)
├─ sequence(advance_then_body)
│  ├─ force_success(advance)            ← 阶段推进：命中就写黑板，没命中也是正常结果
│  │  └─ selector(transitions)          ← 原图的过渡，顺序与 transition 数组完全一致
│  │     └─ sequence(每条过渡) = [当前阶段?] + [条件] + [set 阶段黑板]
│  └─ selector(bodies)                  ← 阶段体：按当前阶段产出这一拍的动作
│     └─ sequence(每个阶段) = [阶段?] + [动作 / 子树]
└─ sequence(fallback_unknown_mode)      ← 阶段名不在表里：复位，别让单位站死
```

三个要点，缺一条就不等价：

1. **过渡写在阶段体之前**，且整段用 `force_success` 包住——FSM 每拍「先判过渡、再执行目标态动作」，
   而选择器没命中会中断外层序列；`force_success` 让「没命中过渡」变成正常结果。
2. **过渡顺序必须与原图数组一致**：FSM 命中一条就 `break`，等价于选择器取第一条成功分支。
3. **每拍最多推进一次**：一条过渡命中写完黑板就成功返回，本拍不会再看后面的过渡；
   阶段体读到的是推进后的新阶段（= FSM 的「切到目标态并执行其动作」）。

`state_name` 是动作叶子 / 子树的**可选属性**（面板里叫「对外状态名」）：
写了它，执行器看到的状态名就是它，而不是内部叶子 id。七张图在动作叶子上都写了原状态名，
所以对白层（`npc_speech` 按 `ai_state` / `ai_kind` 选台词）、`state_time` 计时、
情绪换图这些消费端的口径与跑 FSM 时完全一致。**（按 2026-11-16 定案，对白改 ID 驱动，
`npc_speech` 将只取词/显示，不再按状态选台词；`state_name` 继续服务 `state_time` /
情绪换图，见 `docs/NPC对话_ID驱动_BT定案_2026-11-16.md`。）** `state_name` 不会透传进执行器动作字典
（`ai_service._action_props` 统一剔除）。

### 13.3 运行时改动

- `ai_service.gd`：`_run_action_node` 后接 `state_name` 收集，沿序列链传递（`_keep_state_name`）；
  `_intent_from_definition` 优先用 `state_name` 当 `state`，没有则回落叶子 id / 图 id；
  `subtree` 也支持 `state_name`（多张图拼一个阶段时由引用处统一命名）。
- `param_schema.json`：`common_action_fields` 按用途加 `state_name`（「对外状态名」），
  `node_fields.subtree` 同名字段。
- 执行器（`monster_brain` / `npc_brain` / `bird_brain`）、棋战计划器、对白层、情绪层
  一直在读 `state` / `state_name`，切 BT 时一行未改。

### 13.3.1 已完成的切换（2026-11-16）

运行时全部改指向行为树版，FSM 图一张未删：

| 入口 | 位置 | 改动 |
| --- | --- | --- |
| 怪物默认图 | `world_view.gd` `MONSTER_AI_DEFAULT` | `monster_guard` → `monster_guard_bt` |
| 怪物组行覆盖 | 物件 `world_ai` 字段 | 无需改（数据里当前没人写） |
| NPC 挂载 | `npcs.json` 的 `ai` | 小翠→`小翠_bt`、泼皮→`泼皮_bt`、贤妻→`贤妻_bt`、商贩→`商贩_bt`（商人/道人原本就是 `城镇日常_bt`，本身即行为树） |
| NPC 默认图 | `ai_settings.json` / `world_view` 缺省 | 保持 `城镇日常_bt`（行为树） |
| NPC 兜底绑定 | `interaction_service.TEST_TALK_BINDINGS` | `npc_daily`（状态机）→ `城镇日常_bt` |
| 敌人 | `enemies.json` 的 `ai` | 妖蛮/妖姬 `boss_control` → `boss_control_bt`（其余三只本来就是行为树） |
| 飞鸟 | `bird_brain.gd` `AI_TREE` | `bird_flight` → `bird_flight_bt` |

切换当时原 7 张 FSM 图只改了 `name` / `desc` 标注、数据表不再挂载；**2026-11-17 已按用户定案
把它们从仓库删掉**（其中 `npc_mood` 等四张留 `.bak` 快照）。要回滚 BT→FSM 需要同时恢复
FSM 解释器，已不是「改一行数据」能回到的状态。

### 13.4 等价性验证（逐拍对照，不是肉眼核图）

**2026-11-17 状态机整套移除后，`tests/_fsm_bt_equivalence_probe.gd` 已删除**（它唯一的作用是
拿已不存在的 FSM 对照；六张 BT 的行为现在由 `_bt_native_probe` 73 条直接锁）。下面是当时的对照口径，保留作记录：
同一单位、同一串输入，FSM 原图与 BT 新图逐拍比
（对外状态名 + 动作类型 + 技能/目标 + radius/speed/dist/hold… 关键参数），6 对全绿
（`小翠_bt` 改成 BT 原生结构后不再逐拍等价，见十六；它的行为由 `_mood_bt_probe` 验）：

- monster_guard 260 拍、bird_flight 170 拍、boss_control 60 拍（走 `choose_action`，比技能+目标）、
  npc_wife 185 拍、npc_rogue 200 拍、npc_vendor 160 拍。
- 输入脚本刻意穿过全部阈值边界（6/2/8 格、60/40 与 80/40 迟滞、30 秒躲藏、3 秒探头、
  夜/昼、雨/晴、落点远近、round 1→10）。

`tests/_bt_independence_probe.gd`（36 条）：七张图 `type` 必须是 `behavior_tree`、**没有 `fsm` 段**；
在不碰 FSM 分支的前提下都能出动作；`state_name` 不泄漏进动作字典；
对外状态名覆盖原图全部可达状态。

### 13.5 与 FSM 的差异（有意保留，不是回归）

- **同一拍只走一条过渡**：与原 FSM 一致；但 FSM 的 `state_time` 记在服务内部按 `uid|图名`
  记账，BT 版的阶段记在单位黑板（`guard.mode` 等），单位销毁即消失——与执行器生命周期同源。
- **`from:"*"` 通配过渡**：原图只有 `bird_flight` 用（威胁 / 下雨）。BT 版按
  「全局优先级最高」实现（放在 root 第一条），语义等价但不叫通配。
- **`circle` 阶段**：原 `bird_flight` 没有任何过渡指向 `circle`（靠执行器/图外逻辑进入）。
  BT 版保留了 circle 阶段体，可达性同样取决于外部写入，不做额外发明。
- **多候选 cast**（`boss_control` 的 9→8→attack）：FSM 是状态动作数组逐条尝试，
  BT 版用 `selector` 表达「按顺序试、第一条成功即用」，等价。

### 13.6 探针

| 探针 | 断言数 | 覆盖 |
| --- | --- | --- |
| `--script res://tests/_bt_native_probe.gd` | 73 | 六张主树行为优先级 + 八张树结构 + 对话分派（替代已删除的逐拍等价探针） |
| `--script res://tests/_mood_bt_probe.gd` | 15 | 小翠_bt 原生结构：优先级/纯阈值/动作内联/状态名 |
| `--script res://tests/_bt_independence_probe.gd` | 36 | 纯 BT 结构（无 fsm 段）、照常出动作、state_name 不泄漏、状态名覆盖 |

切换后的真世界回归（2026-11-17 复跑全绿）：`_npc_daily_probe` 23、`_npc_social_world_probe` 18
（泼皮挑衅 → 贤妻生气 → 躲藏 → 探头整链，挂的是 `*_bt` 图）、`_npc_speech_live_probe` 11
（BT 版挑衅仍能让双方冒泡配对）、`_monster_ai_probe` 31、`_monster_world_probe` 8、
`_ai_world_window_probe` 5、`grid` 135、`_battle_ctx_probe` 41、`_battle_item_probe` 53、
`test_ai_editor` 337。**已知波动**：`_npc_social_world_probe` 偶发「固定组物件 4/5」——
生成器按随机 seed 降级落点，与 AI 图无关（见 10.2 的落点规则）。

**探针同步项**（切图带来的预期变化，不是回归）：`_npc_social_world_probe` /
`_npc_speech_live_probe` 的“挂哪张图”断言改为 `*_bt`；`test_ai_editor` 的“使用此图的人物”
改在 `小翠_bt` 上验收、图名显示改在 `贤妻_bt` 上验收（旧图已无使用者，属正确状态）；
`_npc_group_probe` 的兜底绑定断言随 `TEST_TALK_BINDINGS` 改为 `城镇日常_bt`。

**既有失败（与本次无关，改动前就存在）**：`_npc_group_probe` 3 条——
`groups.json` 里 `grp_63636` 是 0 成员空组（“每个实例成员齐全”按 0 件算不齐）、
`dialogues/npc_1.json` 的 `SpeakerName` 为空（“首节点说话人 = 测试NPC”）、
以及由前者连带的一条。这三条都不涉及 AI 图或本次改动文件。

## 十四、编辑器改为只做行为树 + 节点说明（2026-11-16 用户定案）

**口径**：运行时已全部切 BT（见十三），状态机在编辑器里既看不到也用不上，所以编辑器同步收口；
同时每个节点要能写一句“这个节点在做什么”，画布上看得到、侧栏能改。

### 14.1 状态机从编辑器移除

| 位置 | 变化 |
| --- | --- |
| 顶栏 | 删掉「切换为状态机」按钮与切换确认框；「新建行为树」固定为唯一新建入口 |
| 图列表 | 只列行为树；`_tree_options` 直接过滤 `type == "fsm"`，旧状态机文件不出现（文件仍在磁盘，可回滚） |
| 节点栏 | 删掉「状态机 / 行为树」模式标签与类型下拉里的 state/transition |
| 参数表 | `node_types.fsm` 清空；`node_fields.state / path / transition` 删除 |
| 侧栏 | 删掉「初始状态」下拉与「设为初始状态」按钮 |
| 误开旧图 | 打开 `type: fsm` 的文件时给明确提示「编辑器已改为只做行为树（文件保留，可回滚）」，不再静默导一半 |
| 保存 | 只导出行为树 |
| 代码 | 删掉 `_on_toggle_mode / _switch_mode / _on_new_fsm / _import_fsm / _export_fsm / _apply_fsm_layout / _validate_fsm / _render_state_actions / _open_state_entry_window / _add_link_picker / _transition_* / _fsm_*` 等状态机专属实现（约 900 行） |

### 14.2 轨迹（画飞行路线）迁到行为树

原来是「轨迹预设」状态机节点专属；现在是一个**普通的动作叶子**：动作选「轨迹（画飞行路线）」。

- 参数表：`actions.path` 去掉 `state_only`，补上 `to`（终点，默认 `random_leg`），标签改为「轨迹（画飞行路线）」。
- 面板：动作切到 `path` 会自动弹出轨迹编辑面板；侧栏「轨迹编辑面板…」按钮只在这个动作上出现；
  写回直接落到该动作的 props（`routes / records / record / pick / view / zoom`），不再套一层 `actions[]`。
- 运行时无改动：`bird_brain` 早就在读动作里的 `path`（`bird_flight_bt` 有 7 处），行为逐位不变。

### 14.3 节点说明（新增）

- **数据**：写在节点的 `props.note`（文本）。空 = 不显示，保存时该键直接不写，不留空串。
  兼容早期写进 `props.desc` 的节点（只读回退，不改写）。
- **侧栏**：选中任意节点，参数区顶部固定有「说明」多行输入框（名字 `field_note`），失焦即写回。
- **画布**：节点卡片在摘要下方以小字（11px、淡蓝）显示说明；清空后卡片上不再显示。
  说明区自带「说明 ▾」折叠三角（只收文字，不动子节点），状态随 `editor.collapsed_notes` 存盘。
- **参数表 desc（词表级说明）**：`param_schema.json` 给全部 37 个动作、8 个框架条件、13 种结构节点都补了；业务条件 20 个在 `business_conditions.json`
  `desc`——写的是运行时**实际行为**（阈值口径、边界语义、失败条件），不是泛泛的说明文字。
  新建节点时自动带一条，用户可改成自己的话。

### 14.4 七张 BT 图的说明覆盖

`monster_guard_bt / bird_flight_bt / boss_control_bt / 小翠_bt / 贤妻_bt / 泼皮_bt /
商贩_bt` 共 **313 个节点全部写了说明**（0 缺失；`小翠_bt` 重做后 13 个，见十六），逐节点按它在图里的真实角色写：
阶段推进 / 阶段门 / 过渡 / 阶段体 / 兜底各有明确措辞，不是复制粘贴的模板句。

### 14.5 验收

| 探针 | 结果 |
| --- | --- |
| `test_ai_editor.gd` | 337 全绿（「状态机入口已移除」5 条 + 「节点说明」6 条 + 「折叠子树 / 拖动子树跟随」16 条 + 「结构摘要 / 类型说明」2 条 + 「小地图白边」3 条 + 「说明折叠」6 条；2026-11-16 再加「标题只显示类型」2 条、「整支折叠 / 只收卡片」5 条；原状态机 26 条断言按新契约改写） |
| `_ai_vocab_probe` | 35 全绿（断言参数表已无状态机节点类型分组） |
| `_ai_param_probe` | 558 全绿（`path.to` 登记销端） |
| `_bt_independence_probe` / `_bt_native_probe` / `_mood_bt_probe` | 36 / 73 / 15 全绿（加说明不影响运行时） |
| 真世界 | 社交链 18、对白联动 11、NPC 日常 23、怪物 31、棋战 135+41+53 全绿 |

界面实测：工具栏无「切换为状态机」按钮；图列表全是行为树、无一状态机；
打开 `monster_guard_bt` 画布 55 个节点全部显示说明；侧栏说明框可读可改。

### 14.6 大图看不全（2026-11-16 用户反馈）

**现象**：`monster_guard_bt` 55 个节点横成一排（8600px），`bird_flight_bt` 78 个节点到 12440px，
缩到最小时文字完全糊掉，结构也看不全。

**量过的数**（视口约 845×600；下表是**旧**布局，2026-11-16 稍晚已改成「竖链/分支」布局，见十六）：

| 图 | 节点数 | 包围盒宽 | 一屏看全需要的缩放 |
| --- | --- | --- | --- |
| monster_guard_bt | 55 | 8600px | ≤ 0.081 |
| 小翠_bt | 68 | 11000px | ≤ 0.064 |
| bird_flight_bt | 78 | 12440px | ≤ 0.056 |

**做法**（三件一起给，各管一件事）：

1. **小地图**：`minimap_enabled = true`，200×140，不透明度 0.85。缩到看不清时靠它看全貌与定位，
   点/拖缩略图直接跳转。节点在缩略图里只有几像素宽，改用**白色 1px 描边**（圆角 2px），深色底上能看清（2026-11-16）。
2. **缩放范围放宽**：`zoom_min` 0.25 → **0.05**（`zoom_max` 2.5）。原来手动缩到底仍放不下大图。
3. **「适应窗口」按钮 + Ctrl+0**：按所有节点的包围盒算出刚好装满的缩放与滚动位置（上限 1.0，
   不放大失真）。实测 bird_flight_bt 一键到 0.061、monster_guard_bt 到 0.089，一屏看全。

> 试过但**放弃**的方案：把同层叶子按每行 7 个换行，横向能从 11000px 压到 1640px（缩放提到 0.47），
> 但换行后父节点的居中关系与层级被打乱（`root` 掉到第 3 层、同层节点数 11/13/18 不均），
> 树形可读性反而变差，因此回退。要压宽度应改图的结构（拆子树），不该让布局算法猜。

**未改**：布局算法、节点卡片尺寸、连线绘制。既有的「整理布局」行为与之前完全一致。

## 十五、节点折叠 + 拖动子树跟随（2026-11-16 用户定案）

### 15.1 折叠（2026-11-16 拆成两个按钮，用户定案）

- **入口**：每个节点标题栏右侧都有两个按钮：
  - `-` / `+`：**整支折叠**——隐藏该节点的全部子孙（数据保留），卡片正文不动；
    只有**有子节点**的节点才出现这个按钮，连线增减时自动出现/移除。
  - `▾` / `▸`：**只收卡片正文**——当前节点缩成只剩类型标题，子节点依旧显示；
    每个节点都有（叶子也能只留标题）。
- **行为**：
  - 点 `-`：子孙节点与它们之间的连线隐藏，自己的卡片正文照常显示；再点 `+` 恢复。
  - 点 `▾`：卡片正文（摘要 / 说明）隐藏、标题栏保留（`▸` 可展开）；子节点不受影响。
- **存盘**：两种折叠都是编辑器视图状态，分开存：整支折叠 `editor.collapsed`，
  卡片折叠 `editor.card_collapsed`（都是节点 ID 数组），**不进运行时树数据**，保存后重开仍在。
- **说明折叠**：卡片内「说明 ▾」只收说明文字，不动节点和子节点；状态存 `editor.collapsed_notes`。
- **布局**：整支折叠不重排（隐藏节点仍占原位），展开即原位恢复；
  卡片折叠会把卡片变矮，自动布局在下一帧按实测高度重排（子节点随之上移）。
  「整理布局」照常整理全部节点；折叠状态下新增的子节点仍隐藏（图标保持 `+`），点开即见。

### 15.2 拖动

- 拖动任一节点，其**全部子孙**（含折叠隐藏的）按同一位移跟随；
  只有 `begin_node_move ~ end_node_move` 之间生效，布局/重建这类程序性位移不会带走子树。
- 多选拖动时，被选中的子孙由它自己的拖动事件搬，祖先不再重复搬同一棵子树。
- 连线由 `tree_graph` 按节点实时位置重画，拖动中、折叠后都跟着节点走（端点隐藏的连线不画）。

### 15.3 顺带修的显示问题（自带连线层）

- Godot 4.5 自带连线是内部 `_connection_layer` 里的一组 Line2D，线宽 = `connection_lines_thickness ×
  base_scale + 4`：厚度设 0 也还有 4px；我们的端口颜色又是透明的，只剩描边 → 画布上叠一层黑色乱线。
- 现在把 `_connection_layer` 整层隐藏（连接数据仍保留，拖动连线/保存/校验/小地图照常）。

### 15.4 验收

`test_ai_editor.gd` **337 全绿**（新增 27 条：折叠按钮出现/叶子无按钮、子孙隐藏、模型与存盘字段、
运行时树不带折叠字段、展开恢复、子与孙同位移、折叠状态下拖动、位置写回、摘要写明执行方式、侧栏类型说明、
小地图节点白边；本轮再加「标题只显示类型 / 正文写名称」2 条、「整支折叠 / 只收卡片」5 条）。
窗口截图复核：`-`↔`+` 整支折叠（卡片正文保留、子孙消失）、`▾`↔`▸` 只收卡片（子孙仍显示）；
真实图 `小翠_bt` 上卡片标题只写「条件 / 动作 / 顺序」，正文第一行「名称：…」，侧栏显示类型说明。

### 15.5 结构节点摘要写清「做什么」（2026-11-16 用户反馈）

- 原来除条件/动作外的结构节点都只显示「子节点：N」，会被读成编号、自动递增或层数。
  现在按类型写成动作句：顺序=「按顺序执行下面 N 步：每步成功才继续」、选择=「从上往下试 N 个分支：命中一个就停」，
  并行/随机选择/取反/冷却/强制成功/强制失败各有说法。
- **N 是直接子节点数（从这个节点出发的连线数）**，加/删连线实时变化，不是定义、不是序号、也不是层数。
- 侧栏「节点类型」下面新增一行只读的**类型说明**（取自参数表 `node_types[].desc`），
  与下面「说明」框区分：前者讲这一类节点怎么执行，后者讲这一个节点在图上做什么。

### 15.6 卡片标题只写类型，内容放正文（2026-11-16 用户定案）

- 卡片标题栏只显示**节点类型**：「条件」「动作」「子树」「顺序」「选择」……，
  不再把具体条件/动作拼进标题（旧标题是「条件：黑板大于」，和正文第一行重复）。
- 正文第一行改成**「名称：具体内容」**：条件写「名称：黑板大于」、动作写「名称：闲逛」，
  后面继续列目标 / 数值 / 技能等参数；子树仍写「引用图：…」。
- 侧栏「选择节点」下拉与父节点下拉仍用完整名（「条件：黑板大于」），便于在长列表里区分；
  只有画布卡片的标题改成类型。
- 标题栏的两个折叠按钮见 15.1；标题只写类型后，整支折叠 / 只收卡片时标题仍然自带含义。

### 15.7 侧栏去重：结构编辑收进折叠区（2026-11-17 用户指出「重复、选择毫无意义」）

- **问题**：选中一个子树节点时，侧栏从上到下连着四行说的是同一件事——
  「当前节点」写着「子树：贤妻·平静」、下面「节点类型」又写「子树」、再下面一行类型说明、
  「引用图」再写一遍「贤妻·平静」。而且节点下拉里的结构节点只写类型名（「选择」「选择（2）」），
  一张图里有四个选择器，序号是字典顺序，认不出是哪一个——**这才是「选择毫无意义」的来源**。
- **定案**：
  - 侧栏日常只留「当前节点 / 说明 / 该节点自己的设置（引用图、对外状态名、动作与条件参数）」；
  - 「类型」常驻在「节点属性」最上面（下拉 + 一句类型说明）——2026-11-17 用户要求：类型不该藏起来；
  - 结构节点（选择/顺序/子树…）的下拉项补一句**说明首句**（如「选择 · 贤妻总控」），
    条件/动作不变（名字本来就具体：条件：怒气大于 59）。
- **节点清单改成长列表（2026-11-17 用户要求）**：45～66 个节点的下拉会顶满整屏、看不全。
  现在「当前节点」是一个按钮，点开一个固定高 440 的弹窗：顶上输入框可按字筛选，下面是
  `ItemList`（超出上下滚动，右侧滚动条），点条目即切换节点。清单本身是**当前打开的这张图**
  的节点实时列表（进图/加节点/删节点都会重建），不是写死的；新建一张 BT 表只会进顶栏
  「行为树」下拉，不会出现在这里。
- **「父节点」下拉整个删掉**（2026-11-17 用户否决：父节点是画布上那条连线定的，
  再给一个下拉去选父节点，等于同一件事开两个入口，其中一个还能悄悄把树形改掉）。
  上一版是工程侧自己加的，把「连接器一律用下拉」那条规矩套错了地方——它针对的是
  状态机过渡的来源/目标状态，不是行为树的父子。删掉后：接节点＝在画布上从卡片边缘端口
  拖到父节点，断线＝删连线；侧栏不再出现任何父子控件。

## 十六、小翠_bt 重做为 BT 原生结构（2026-11-16 用户定案；2026-11-17 其余六张已改完）

**背景**：上一轮为了不改行为，把 FSM 逐条翻译成 BT——`小翠_bt` 68 个节点里 12 条
「当X时…→切到Y」并列，每条都重复一遍阶段门和改阶段动作。等价但形状不对：功能重叠、一大排并列，
不是商业 BT 的写法。

### 16.1 新结构（68 → 13 个节点）

```
选择器（从上往下判断）
├─ 顺序：怒气 > 60 → 动作「闲逛」（半径 2，速度 140）
├─ 顺序：感动 > 50 → 动作「跟随」（停 2 格，0.5 秒重算路径）
├─ 顺序：开心 > 50 → 动作「闲逛」（半径 2）
└─ 顺序：总是     → 子树「NPC 日常」（多分支，全 NPC 共用）
```

- **优先级** = 分支顺序：生气 > 感动 > 开心 > 平静；每拍从根重判。
- 每条分支只有两个节点：**守卫条件 + 行为**。条件只读情绪分，**不写任何状态**；
  之前那版「记情绪」的 set 节点和 60/40 迟滞已删除——它们是状态机残留，看起来像把逻辑写死在节点里。
- 三个情绪行为是**普通动作节点**（wander / follow），参数直接在节点上、侧栏可改；
  之前把它们各包一层「子树」是死引用（子树里只有一个动作），已去掉。
  只有「日常」保留子树引用，因为 `城镇日常_bt` 是真正的多分支行为树（对话/夜里/闲逛），
  多个 NPC 共用——这才是子树节点的意义。
- 没有装饰器（decorator）节点时，守卫就是顺序里的第一个 condition 子节点——这是 BehaviorTree.CPP
  一类实现的常规写法。
- 对外状态名 `calm/angry/moved/happy` 挂在行为节点上（`state_name`），对白与 `state_time` 口径不变。
- 若要让**同一棵情绪图**跨 NPC 复用、行为各不相同，需要把引用改成黑板驱动的行为槽（新能力，待定）。
- 旧文件备份：`小翠_bt.json.bak_fsm_shape_2026-11-16`。

### 16.2 布局规则（2026-11-17 定案：同级一律并排，层级只由纵深表示）

**同一个父节点下的孩子都是平级兄弟，一律铺成一行——不管父节点是选择还是顺序、有几个孩子。**

- 父节点在上一行、居中于首尾两个孩子之间；孩子横着摊开，各挂一根竖线到父节点下方的水平总线；
- 层级只有一种表达法：**往下走一层**。同一行 = 同一级，绝不再出现“一个孩子压在另一个孩子头上”的竖链；
- 卡片高度按实际渲染测量（宽约 206；高 131~252，随说明文字换行变化），层距 30、同层间隔 40；
  自动布局先按基准排一版，下一帧量到真实卡片高度后再排一版，同层与上下层都不重叠。

判据是“是不是同一个父节点的孩子”，不看节点类型、不看子树多大。前几版被否掉的排法：

① 选择器子节点竖排成表——把并列分支画成一条竖链，看起来像先后顺序；
② 守卫分支并排、顺序链竖排——同一张图两套方向，读不出统一规律；
③ **条件与执行体竖着叠**（顺序的两个孩子）——用户 2026-11-17 指出：它们明摆着同级，
   叠起来看就像选择是条件的下级，而连线又不是那么连的。

代价是图变宽：节点越多的树越像一条横带，`bird_flight_bt` 66 节点已经 9062 宽。
这是“同级必须并排”的直接结果——宽度由叶子数决定，压宽度只能改图结构（拆子树 / 减分支），
不能再让布局算法猜。《适应窗口》看整体轮廓，要看细节按 0.5 以上缩放平移。

2026-11-17 实测（状态线结构 + 本布局规则，全部 0 重叠）：

| 图 | 节点 | 包围盒 | 比例 |
| --- | --- | --- | --- |
| 贤妻_bt | 45 | 6602×943 | 7.00:1 |
| 泼皮_bt | 54 | 7586×948 | 8.00:1 |
| 商贩_bt | 40 | 5618×962 | 5.84:1 |
| monster_guard_bt | 44 | 5618×936 | 6.00:1 |
| bird_flight_bt | 66 | 9062×974 | 9.30:1 |
| 小翠_bt | 19 | 2912×690 | 4.22:1 |
| 城镇日常_bt | 14 | 2174×550 | 3.95:1 |
| boss_control_bt | 11 | 1682×794 | 2.12:1 |

### 16.2.1 结构：一个状态一条线（2026-11-17 用户定案）

**问题**：旧写法把「每条过渡」提到顶层，四种情绪被摊成 13 个并列分支，看起来像十几种情绪。

**定案**：顶层只放**状态**，情绪阈值/时长判断全部收进各自状态内部。

```
selector(root)
├─ 对话事件支线（按 event.id）
├─ 状态线：平静   = [当前是平静?] → 选择器[ 怒气>59 → 切生气 ; 否则 平静行为 ]
├─ 状态线：生气   = [当前是生气?] → 选择器[ 怒气>79 → 切躲藏 ; 怒气<40 → 切平静 ; 否则 生气行为 ]
├─ 状态线：躲藏   = [当前是躲藏?] → 选择器[ 怒气<40 → 切平静 ; 满30秒 → 探头 ; 否则 继续躲 ]
├─ 状态线：探头   = [当前是探头?] → 选择器[ 怒气<40 → 切平静 ; 满3秒 → 切生气 ; 否则 站着看 ]
└─ 兜底：状态名不认识 → 按平静处理
```

适用范围：贤妻（4 线）、泼皮（4 线）、商贩（3 线）、地面怪物（5 线 + 1 条跨状态规则“看到主角就追”）、
飞鸟（2 条跨状态规则 + 6 线）。跨状态规则（任何状态都成立的，如“下雨就避雨”）留在顶层，其余全部进线。

### 16.3 验收

- `_mood_bt_probe` 15 全绿：13 个节点、四支优先级、纯阈值条件、动作类型（wander/follow）直接内联、状态名。
- `_bt_independence_probe` 36、`test_ai_editor` 323、`_emotion_event_probe` 43 全绿；
  `_npc_daily_probe` 21 全绿（本次进图未刷出小翠，mood 换图段照旧 SKIP）。
- 窗口截图复核：根选择器在上，四条状态线并排在第一行，线内的「条件 ∥ 选择」同处第二行，
  规则里的「条件 ∥ 行为」同处第三行；0.55× 能看清结构与文字；
  层与层之间按真实卡片高度留空，不再出现卡片压住下一层、连线被迫画成斜线。

### 16.4 其余六张（2026-11-17 已完成，行为逐拍等价）

用户拍板“纯守卫树，允许行为微调”后先试过砍行为，被用户否决（“是没能力复现吗”）。
最终方案：执行器每拍把**当前对外状态名**镜像成只读黑板键 `self.state`（与 `emotion.*` 同口径，
图里禁止写入），守卫分支用 `self.state` + `state_time` 复现原 FSM 的**全部过渡与迟滞**，
不引入阶段变量、不新增节点类型。六张图与旧 FSM **逐拍等价**——当时由
`tests/_fsm_bt_equivalence_probe.gd` 7/7 对照；该探针随状态机删除后，
同等行为改由 `tests/_bt_native_probe.gd` 73 条直接锁住：

- 怪：38 节点；待机 2 秒→闲逛、6 格进追踪、2 格进交战、8 格放弃回家、到家回闲逛，全部保留。
- 鸟：62 节点；惊飞/避雨/降落/栖息/起飞/盘旋/巡飞与出雨降落路径全部保留。
- 首领：11 节点；round 单调递增，收尾(>6)>控场(>1)>试探 即与状态机等价，无需状态镜像。
- 贤妻：45 节点；探头/躲藏/生气/平静与 30 秒/3 秒计时、40/60/80 迟滞全部保留。
- 泼皮：52 节点；挑衅 8 秒、破坏 6 秒、昼夜回家全部保留。
- 货郎：37 节点；安抚 6 秒、昼夜回家全部保留。

`self.state` 来源：`npc_brain`/`bird_brain` 每拍在 ctx 里放 `self_state`（= 当前 ai_state），
`AIService._context_with_bb` 镜像进黑板；`_write_blackboard` 拒绝一切 `self.*` 写入。
原生结构行为断言见 `tests/_bt_native_probe.gd`（73 项）。
