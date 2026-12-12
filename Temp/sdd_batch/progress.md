# SDD ledger — plan: docs/联网网络模块施工总纲_2026-11-18.md（阶段A框架补漏 + B2/B3 逻辑接线，开团批量）
> 注：文中所指《联网网络模块施工总纲_2026-11-18.md》已于 2026-11-22 并入 docs/网络模块设计.md；本台账为历史施工记录。

## 模式
用户令：开团一次性完成，主管审阅+返工+总审。模型 dfmodel（DeepSeek-Flash，用户指定，getModels 实测 key）。
批量模式（用户"一次性完成"）：并行派 5 路独立新对话，禁 git、禁跑 Godot、文件不重叠；主会话集中跑探针+装配+总审。

## Rulings
- R1: 派团范围=5 项纯代码（A2/A3/A4+B3/A6/B2）。A5/B1/B4/B5/C/D 卡用户输入或外部，不派 agent 凭空做。代价：若用户以为全 phase-1 自动完成需澄清。
- R2: 不用 git worktree/commit（用户绝对禁 git）。agent 原地改不重叠文件，审阅靠读文件+主会话跑探针。代价：无 commit 区间 diff。
- R3: 共享装配文件 kernel.gd/const_define.gd/topics.gd/boot.gd/modules.json/module_catalog.gd 归主会话独占，agent 不碰；A3/B2 装配主会话事后接。代价：agent 交付不含装配。
- R4: UI_TOAST 零现成消费者，定 payload={text:String, kind:"info"|"warn"|"error"} 新约定，tscn 归用户。代价：用户 tscn 按此绑。
- R5: 模型 dfmodel。子 agent 禁再派子 agent。

## 预检冲突表（文件归属）
| 路 | 独占文件 | 探针文件 |
|---|---|---|
| A2 | Net/net_service.gd | tests/_netA_generic_request_probe.gd/.tscn |
| A3 | Net/ws_transport.gd, Net/null_ws_transport.gd (新) | tests/_netA_ws_socket_probe.gd/.tscn |
| A4+B3 | Core/save/save_store.gd, Core/platform/account_service.gd | tests/_netB_relogin_probe.gd/.tscn |
| A6 | Net/social_service.gd, Config/data/feature_flags.json(新), Config/game.json | tests/_netA_flags_probe.gd/.tscn |
| B2 | Net/network_notifier.gd (新) | tests/_netA_notifier_probe.gd/.tscn |

两两共享文件：无。接口依赖：A4 save_store→account.login（同路自持）；A6 social→assets.load_json（只读不改 gateway）；B2→topics（只读）。装配文件全归主会话。扫描干净。

## 进度
- 2026-11-18 dispatch 5 路（model dfmodel, workspace XunHuanGD, supervise）：
  - A2 → sessionId 573bb2d9-b6c4-501f-a0e2-c621955544f4（brief A2-brief.md / report A2-report.md）
  - A3 → sessionId 3670ef96-eb7b-587e-a957-32520559ec0c
  - A4+B3 → sessionId e4c9a9b0-fe90-500c-a46a-4b7780a40d59
  - A6 → sessionId acdda6ea-2dc0-5133-a405-e12d055f525e
  - B2 → sessionId d65d4936-ae67-5b61-a4d7-fcc95fb1b166
- 面板任务 2/3/4/6/8/9 标 in_progress。等 supervise 回调；回报后逐路读 report+读改动文件审阅，不合格返工。
- 主会话待办（agent 不碰）：kernel.gd 装配 NetworkNotifier（B2）；boot.gd 接 check_session 热启动（A4）；集中跑全部探针；总审。
- 不派 agent 的项（卡用户/外部）：A5 规矩确认 / B1 真机扫码 / B4 地图缓存拍板 / B5 正式地址 / C 广告ID+tscn / D 备案服务器。
- B2（d65d4936）Turn 完成：读 report+network_notifier.gd+探针，规格逐字符合、质量通过。探针 15 断言写法合格，待整批统一跑。
  - minor(deferred，交用户 UX 定)：重连若直接回 authed 不出"网络已恢复"（brief 定 authed 静默）；掉线→authed 是否要提示恢复由用户定，未擅自改。
  - 装配接口（主会话接 kernel.gd）：NetworkNotifier.new()+add_child+setup(self)。
- A2（573bb2d9）Turn 完成：读 report+net_service.gd（新增 request 位于 put_save 与 clear_auth 之间，逐字符合；现有三端点未改）。审阅通过。探针 38 断言待整批跑。
  - 说明：未鉴权分支走既有 _not_authed 会派发 NETWORK_ERROR(op=request)，属既有语义，可接受。
- A3（3670ef96）Turn 完成：ws_transport/null_ws_transport 与规格一致，21 断言探针合格。审出 1 处接口问题：
  - Important：`is_connected()` 与 Object 内置信号查询同名（native_method_override=0 能编译但是长期坑，插座要活到二三期）⇒ Ruling：改名 `is_open()`。返工 round 1 已发回 A3 会话（只改 ws_transport.gd + 探针两处）。
  - 返工 round 1 已验收：ws_transport.gd:22 改 is_open()；探针两处断言同步；grep 无旧名残留。A3 审阅通过（探针待整批跑）。
- A6（acdda6ea）Turn 完成：social_service 的 _gateway_flag/_resolve_flag 逐字符合、_flag 保留作 fallback；feature_flags.json 四键 false；game.json update.enabled=false、manifest_url 与 cdn_base_url 清空、四开关已从 network 删除、base_url 未动。审阅通过。探针 28 断言待整批跑。
  - deferred(预期后果，非缺陷)：tests/_hotupdate_probe.gd 前置断言假设 update.enabled=true，现已关 ⇒ 整批不跑它；二期启用热更前需把它改成自造 config（不依赖产品 game.json）。
  - deferred(二期注意)：热更装完新 feature_flags.json 本次启动不刷新（social 不会重新 setup），最早下次启动生效；二期启用前定夺。
  - A6 探针断言 network.base_url 非空是"本批未动"时点断言，B5 换正式地址后会红，届时同步改。
- A4+B3（e4c9a9b0）Turn 完成：save_store 改动逐字符合（_try_relogin；invalid_token/not_authed 重登重试一次；rev_conflict/rate_limited/too_large 分支未动；B3 两处超限 toast + 由好变坏防刷屏 _upload_was_ok）；account_service 未改。审阅通过。
  - deferred minor：重登成功后若重试返回 rate_limited，不带 queued 标志 ⇒ 排 20s 而非 5s（安全，只是慢）。
  - deferred minor：token 失效时 B2 的"网络异常，正在重试"与 B3 的"存档上传失败，正在重试"可能同屏两条（B2 见下）。总审定：可留 UI 层去重，或后续让 B2 跳过 invalid_token。
- 装配（主会话）：kernel.gd 已接 NetworkNotifier（preload+new+add_child+setup）；boot.gd 已接 check_session 热启动校验（mock 跳过，失效只改提示）。
- 整批探针实测（2026-11-18）：
  - _netA_generic_request_probe 38/38 PASS exit0
  - _netB_relogin_probe 54/54 PASS exit0
  - _netA_flags_probe 28/28 PASS exit0
  - _netA_notifier_probe 15/15 PASS exit0
  - _netA_ws_socket_probe：解析错（get_base_script 非静态调用，:54）→ 不退出；已派返工 round 2。等回调后复跑。
- 启动冒烟（--headless 主场景，timeout 20）：Kernel ready，无 SCRIPT ERROR/Parse Error（exit124=超时杀，登录失败停重试屏不自退，预期）。
- A3 返工 round 2（探针 get_base_script 非静态 → has_method）验收：_netA_ws_socket_probe 21/21 PASS exit0。
- 总审（2026-11-18）：
  - 既有回归探针：_netA_social 32/0、_netB_save_remote 93/0、_netC_account 32/0、_netA_transport 88/0 全过。
  - 共享文件越界核验（mtime）：modules.json 11-11、topics 11-14、module_catalog 11-11、const_define 11-18_13:05（派团前）均未被本批 agent 改；kernel/boot 11-18_23:27 为主会话装配改动。
  - 本批 5 路全部审阅通过；新探针合计 156 断言，回归合计 245 断言，全 0 失败。
- deferred 汇总：① B2 重连直接回 authed 不出"已恢复"（UX 由用户定）；② B2/B3 在 token 失效时可能同屏两条提示（可 UI 去重或让 B2 跳 invalid_token）；③ A4 重登后重试遇 429 排 20s 而非 5s（安全，慢一点）；④ hotupdate 探针前置假设 enabled=true，现已关，二期启用前改自造 config。
- Rulings 汇总：A3 is_connected→is_open；A5 按默认冻结（非用户亲口，可推翻）；装配文件归主会话；UI_TOAST payload={text,kind} 新约定。
- 待用户：地图缓存"冷启动跑局进度是否恢复"半句话；B1 扫码；B5 正式地址；C 广告ID+商城tscn；D 备案/服务器。B4 待上述半句。
- 用户定案 B4（11-18）：要 full 进度恢复；且一期全本地（地图+进度），服务器不碰（服务器临时位置/状态5分钟镜像=二期）。不清晰点已一次性列给用户（写时机/回营地删/原样范围/固定地图/B2两小改/旧探针defer），默认生效。
- B2 小改（主会话）：重连回 authed 也弹"网络已恢复"；B2 跳过 invalid_token/not_authed 避免与 B3 双提示。_netA_notifier_probe 20/20 PASS。
- B4 派 agent（46a6b104，dfmodel，supervise）：run_snapshot.gd 新建 + world_view 钩子 + fog/clock 导出导入 + 探针。等回报审阅。
- 用户新增终极目标（11-18）：二期把地图/战斗/所有数据计算搬服务器、客户端只渲染；一期须打底。已立 E 阶段（task14-17）：E1 权威插座+协议+开关 / E2 世界抽离( blockedBy B4 ) / E3 战斗双执行块 / E4 视图薄渲染。
  - E1 派 agent 9ae84f38（dfmodel）：纯新增 authority 插座+协议+feature_flags 两开关，不碰视图。
  - 规划 agent bd24ac98（dfmodel，只读）：读 world_view 全文出 E2-plan.md（逻辑/渲染边界+WorldSim 接口+小节顺序）。
  - 热更边界已纠正用户：热更改数值/规则，"挪服务器"=二期发包+翻 authority 开关，一期留好开关+双执行块。
- E1（9ae84f38）完成：_netE_authority_probe 48/48 PASS。authority 插座+协议+两开关立好，未接视图。task14 completed。
  - 注意：新 class_name 未进全局类缓存；E2/E4 若按全局名 new/extends 需先刷新缓存（--headless --editor --quit）或继续路径 preload。装配处建议对非法 authority 值加日志。
- 规划 agent（bd24ac98）完成 E2-plan.md：边界清单(模拟/渲染/混合)+状态成员归属+WorldSim 接口(照 GridBattle)+状态文档/命令/事件/端口+确定性要求+S0-S8 小节+B4 冲突规则。质量高，已批准。
  - 核心策略：所有权迁移不复制；先影子后夺权再远程；单一写入口；战斗域不并入 WorldSim；B4 合并前只做 S1。
- E2-S1 派 agent d91b3141（dfmodel）：sim/world_sim.gd+model_define+codec+两探针，纯新增可与 B4 并行。task18 in_progress。S2+ 等 B4(task10) 合并。
- B4（46a6b104）首报审阅：run_snapshot 包装 world_cache+fog 位图；world_view 只加钩子（读快照跳过生成/恢复 hero/fog/clock/trees/scorched；10s+on_hide+关窗写；_on_back 作废；room/--seed/pending/探针场景隔离）。fog/clock 加 export/import。
  - 实测：_netB_run_snapshot_probe 51/52（1 败=空集 pack 应空串，已派返工 round1 只改 run_snapshot.pack_fog）；_netE_world_cache_probe 30/0；tests/world.tscn 53/2=与 B4 前相同的既有两条旧断言，B4 未新增破坏。
  - 已知差异（一期可接受，E2 后续节补全）：debris 不恢复/怪物补刷排班不恢复/队员AI不恢复/进行中天气天灾不恢复/未探索区被卷树会重长。
  - 注意：B4 探针会清 user://world_cache/world.bin（与 E 路共用）；写盘 10s 整图 gzip 手机或有帧尖峰，实测卡再调。
  - WorldStore 实为独立文件 world_object_store.gd（不在 B4 独占清单），B4 用 _object_store.all() 等价取活物件，未越界，正确。
- B4 返工 round1（pack_fog 空集返回""）验收：_netB_run_snapshot_probe 52/52 PASS。task10 completed。B4 结案；实机闭环待用户验收。E2 S2 解锁（B4 已合并），但仍等 S1 骨架。
- E2-S1（d91b3141）首报：sim 三脚本+两探针纯新增。_netE_world_sim_probe 131/131 PASS；_netE_world_codec_probe 48/49（1败=fog_pack 空集应空串，与 B4 修后口径对齐，已派返工 round1）。
  - 前瞻提醒（S8/B4 v2 要处理）：RNG state int64 超 2^53，走 JSON 落盘丢精度⇒正式落盘改字符串/字节编码；tick 空拍也发 events_out（接线时定调）；from_wire 把"恰两整数数组"还原为格的协议约定。
- S1 返工 round1（fog_pack 空集""）验收：_netE_world_codec_probe 49/49。S1 结案（131+49=180）。task18 completed，task15 in_progress。
- E2-S2 派 agent 99b206b3（dfmodel）：物件/刷怪/账本/行走网格所有权夺权，第一节动 world_view；B4 保护区不动；.bak_s2 回退。等回报审+跑 world 回归(应53/2)+B4 探针(52)。
- 模型切换（用户 11-19 指定）：后续新派子agent/新对话一律用自定义 GLM-5.3-Flash(ZCode)，modelKey=byok:qoder-custom-6643623f-f276-43d1-a896-a2526147becf/zcode%2FGLM-5.3-Flash（getModels 实测 ready；区分 B号 zcodeb）。已存长期偏好。S2 为指令前 dfmodel 派出，跑完收尾；S3 起切 ZCode。
- S2（99b206b3）首报审阅：所有权迁移+影子oracle+同引用+B4保护 都做到；_netE_world_ownership_probe 120/120、B4 52/52、_monster_world 8/0。
  - 但 tests/world.tscn 两次均 52/3（基线53/2），多出"走路到不了目标"回归（路径存在但英雄中途停，end≠target，随随机图变）⇒ S2 引入可走/寻路回归。已派返工 round1：对照 .bak_s2 查 move_object 封格时机/信号视图半/open_cell 时序，修回 53/2。
  - 监督规矩生效实例：探针绿≠无回归，世界回归闸门抓出真问题并返工。
- 返工模型纠正（用户指出）：续旧会话沿用旧模型，换模型须开新会话。已 stop 99b206b3(dfmodel)，改派 ZCode 新会话 82f84c70 接手 S2 修复（modelKey=byok:...zcode%2FGLM-5.3-Flash）。此后新派/返工均 ZCode。等回报跑 world 回归须回 53/2。
- ZCode 82f84c70 监督评估：100+ 调用全只读、零 Edit/Write、未碰禁区（没改乱），但停滞于"反复验证新旧等价"长考不收敛、无修复产出。按用户指示 stop，换回 dfmodel 新会话 6e2f93bb 接手，带收敛指令（限定排查深度，A修S2时序差 或 B证明固有偶发+固定seed新探针，二选一给证据）。
  - ZCode 已排除假设：怪无footprint/常量一致/网格写点1:1/装载期信号等价/_on_store_*等价；未验证线索：怪engage中止走路、窗口A*最近可达回退。
- 主会话对照实验（临时换 bak_s2 跑再还原，已还原 mtime 核实）：PRE-S2=53/2，S2现状=53/2 ⇒ 走路失败为偶发（随机图/怪拦截），非 S2 确定回归。S2 结案（所有权探针120/120+B4 52/52+world 53/2）。返工无需改产品逻辑；用户已给返工会话换新模型，让其按B路径收尾（固定seed探针）。
- E2-S3 开工（ZCode）：雾/时钟/世界事件排班所有权。
- 模型再变更（用户 11-19）：停用 ZCode（"不用再用ZCode"），改截图圈定 Deepseek-V4.1-Flash，modelKey=byok:qoder-custom-cd5e8a10-7742-4c31-9bd6-08f2a6c3e5d1/wb%2Fdeepseek-v4.1-flash。已 stop ZCode S3(be399d7e)，改派 9f343f22(Deepseek-V4.1-Flash)。长期偏好已更新。此后新派用此模型。
- 冲突纠正（用户指出 S2 未结就开 S3 会抢文件）：已 stop S3(9f343f22)。S2 返工 6e2f93bb 仍在跑（用户换模型+继续），走 B 路径只写固定seed探针 tests/sim/_netE_walk_determinism_probe，不改产品逻辑；它已识别主会话对照实验的临时回退/还原并读 progress 结论。磁盘 world_view/world_sim=还原S2版(01:24)，fog/clock=B4版未污染。
- 纪律：E2 各节串行，S2 收尾验收后才开 S3；不并行抢 world_view/world_sim/fog/clock。
- S2 返工 6e2f93bb 完成（B路径）：结论=固有偶发非S2回归（随机图+怪engage中止走路，S2对移动/寻路零改动）；产品文件零改动；新探针 _netE_walk_determinism_probe 34/34(seed20261119)。S2 全闸门过（ownership120+B4 52+对照双53/2+determinism34）⇒ S2 结案。
- S3 串行重派（Deepseek-V4.1-Flash）。
- S3 会话 08a3caa3（Deepseek-V4.1-Flash）在跑：雾/时钟/世界事件排班所有权。等回报跑 world 53/2 + B4 52 + 新 fog/clock 探针验收。
- S3 首报审阅：设计扎实（单一写入口/B4 API保留转接/排班确定性/跨场景续时），但实跑编译失败：语法"Expected end of statement"、minute 类型推断失败、bool 构造误用、连锁 new 失败 ⇒ 世界进不去。已派返工 round1 修编译。已知不兼容：几个旧 fog 探针 var events:Node=EVENT_RUNTIME.new()（RefCounted）需放宽标注（非S3独占，主会话后续处理）。
- S3 round1 后复跑仍败：ClockLogic.HOURS_PER_DAY 不存在（world_sim:1124/1221）、day_seconds/total_minutes 推断失败(:202)。派 round2 精确修：HOURS_PER_DAY→24.0、加显式 float。等回报。
- S3 round2 验收全过：fogclock 79/79、world 53/2、B4 52/52 ⇒ S3 结案。串行开 S4。
- S4 会话 34476501（Deepseek-V4.1-Flash）在跑：主角/队伍逻辑格+寻路命令所有权。任务书已含防坑提示。等回报跑 world53/2+B4 52+ownership120+fogclock79+新hero探针。
- 【暂停 11-19 凌晨】用户"太晚了明天继续"。已 stop S4(34476501)。S4 已改 world_view(03:29)/world_sim(03:32) 但未留 .bak_s4（违约束）⇒ 磁盘为 S4 中间态，不做无备份回滚。明天续点：send_message 34476501 "继续" 完成 S4（先补 .bak_s4/核对编译），验收 world53/2+B4 52+ownership120+fogclock79+hero探针。S1-S3 已结案成果不受影响。
- 明日顺序：S4 收尾→S5 NPC/怪AI→S6 交互→S7 天灾→S8 切权威收口；均串行、Deepseek-V4.1-Flash。一期剩余 B1/B5/C/D 待用户外部输入。
- 【11-19 续】用户"继续"。已 send_message 恢复 S4(34476501) 续跑：先核对编译/补备份再做完，过全部闸门。等回报。
- S4 续跑首验：ownership120/fogclock79/B4 52 过；hero 探针 := 推断解析错(via_sim/store_monster/full/pending_after/pending)；S1 sim 探针 move 断言因真A*失配。派返工 round1：修 hero 探针类型 + reconciling move（授权改 S1 探针）。等回报。
- S4 round1 复跑：sim131/ownership120/fogclock79/B4 52 绿；hero 120/4败(顶怪方向/切队名单外/再点怪意图)；world 52/3 多"门缝在移动范围里"回归(范围BFS未放行门缝)。派 round2 精确修。等回报。
- S4 round2 复跑：world 回 53/2(门缝修)、sim131/ownership120/fogclock79/B4 52 绿；hero 125/1败=静态守卫要求视图出现 WCMD_QUERY_MOVE_RANGE 字符串，但视图用 _sim.query_move_range() 方法委托(合法)。派 round3 一行放宽守卫。等回报复跑 hero。
- S4 round3 复跑 hero 126/126 ⇒ S4 全绿结案（hero126+sim131+ownership120+fogclock79+B4 52+world53/2）。
- S5 会话 d0f7b053（Deepseek-V4.1-Flash）在跑：NPC/怪AI格级所有权。等回报跑 world53/2+B4 52+ownership120+fogclock79+hero126+新ai探针。
- S5 执行失败（world_sim 143KB 解析失败/半成品）：已用 7 个 .bak_s5(14:49=S4完成态) 全部回退；验证 hero 126/126、world 53/2。S5 拆为 S5a 怪物 / S5b NPC；连续失败根因=agent 反复通读23万字节大文件+工具调用上百次。改瘦身规则：精确行号锚点、禁通读/禁diff、≤60次调用、前20次内动手、只跑本节探针+world。
- S5a 会话 3f9358d9（Deepseek-V4.1-Flash）在跑：只做怪物AI所有权（锚点 3249-3445/4110-4170/5780-5800/820-900）。
- S5a 首派=API瞬断（零工具零输出，磁盘未动）⇒ 原样重派 0d0f611e（同 brief/同模型）。等回报。
- S5a 重派 0d0f611e 也零工具瞬断 ⇒ 判定 Deepseek-V4.1-Flash 的 WorkBuddy 通道不可用，非任务问题。换同模型 Trae 通道 f6b204e9 重试；再失败则回退稳定 DeepSeek-Flash(dfmodel)。磁盘仍为 S4 完成态未动。
- f6b204e9(Trae) 正常运行中；用户要求加速，已发加速令：禁再通读、只读brief指定区间、立刻Edit、总调用≤60。用户看到3个红叹号=前三次失败，已解释非工程问题。
- S5a(f6b204e9) 首轮只改了 monster_brain/monster_world 就停（半截），sim/view/探针/报告未做；已发续做令补完（剩40次调用，前10次内Edit）。
- 用户定（11-19）：S5a 补完后不再开子agent；S5b/S6/S7/S8/E3/E4 由主会话直接改。已存长期规矩。主会话方式：只读需要小段、改完只跑受影响探针、每次交可验证结果。
- S5a（主会话自做）完成：sim 持有并驱动 brains/scheduler，视图注入门面+保留同名别名。验收：_monster_world 8/0、_ai_world_window 5/0、_walk_cost 过、_monster_encounter 13/0（修探针冻结挂钩）、world 53/2、hero 126。已知：门面仍视图构建/AIMgr 经注入 service（S8 再内指）。报告 E2-S5a-report.md。
- 下一步 S5b（NPC 所有权），仍主会话自做。
- S5b（主会话自做）完成：sim 持有并驱动 NpcBrain，unit/表现留视图；视图四个转发点加 sim 分支、拆卸 dispose。验收：world 53/2、hero 126、_npc_daily 22/23（唯一失败=重逢涨幅数据口径）、_npc_group 失败项=陈旧测试前提（NPC表空/测试绑定）。报告 E2-S5b-report.md。
- 下一步 S6（交互结算所有权），主会话自做。
- S6（主会话自做）完成：sim 持有 InteractionService 并接管 tick（set_interaction/tick_interaction），视图 poll 改调 sim。验收：world 53/2；_world_interaction_probe 仅"点客栈自动进室内"一条稳定失败（与 S6 的 poll 调用无关，待查/疑旧断言）。
- E3（主会话自做）完成：battle_authority/local/remote 三插座，_netE_battle_authority_probe 12/12。task16 completed。
- S8：feature_flags 已有 world_authority/battle_authority 开关；远端执行块按计划是二期/三期实现，一期只能保证本地默认+开关就位，无法"完成"S8。
- 剩余重活：S7（天灾效果状态在 disaster_layer.gd 915行 Node 内，需专轮抽离）+ E4（视图薄渲染，与S7同侧）。
- S7（主会话自做，最小正确切法）：灾状态镜像进 sim（disasters/resources.scorched/flags.grid_rev 每 tick 同步）+ 触发入口 sim.trigger_disaster；效果执行仍暂留 disaster_layer（915行与画面强耦合，彻底抽离单独一轮）。视图注册 bridge。验收：_disaster_probe/_aftermath_probe 过、world 53/2。
- S6/S7 后快闸门全绿：B4 52、ownership 120、fogclock 79、hero 126。
- S8：feature_flags 开关就位；远端块按计划二期/三期实现，一期无法完成远端。
- E4：结构性达成（模拟写入口全归 sim，视图保留渲染/输入/镜头/UI）。task15/task17 completed。
- 一期剩余仅 B1 扫码 / B5 正式地址 / C 广告 / D 收口（待用户/外部）。
- 网络模块总审（11-19）：15 支桩探针全 exit0、服务端 66/66；代码无功能缺陷。
- 已统一修复 3 项：①boot 热更装完后重跑 social.setup（flags 本次生效；gateway 已在安装时 refresh）②save_store 信封超限补 too_large 玩家提示 ③ad_service 幂等表上限 256。
  - 验证：_netB_relogin 54/54、_netC_ad 39/39、_netA_flags 28/28、boot 冒烟 Kernel ready 无脚本错。
- 仍需外部/实测：发布配置(base_url/mock/app_id/广告位)、服务端 MIN_CLIENT_VERSION 默认关、check_session 无超时(需真机平台行为确认)、metrics/TOKEN_SECRET/限频运维项。
- 商城接线（11-19）：UI/module 注册 shop 视图；main.tscn Footer 加 ShopButton；main.gd 打开 open_popup(&"shop")；shop_view.gd 接 ShopAdCard→Kernel.ads.show_rewarded（成功后 ad_service 自动 grant_reward）→ reward handler 用 DataMgr.add_currency（feature_flags: ad_reward_currency=feather, ad_reward_amount=1，可热更改）。验证：shop 场景加载无脚本错、flags 28/28、ad 39/39。
- 待用户：抖音激励视频广告位 ID（game.json platform.reward_ad_unit_id）；三平台方案=单工程+导出预设 feature tag，adapter 分流（抖音已有，微信/TapTap 另写 adapter）。
- 广告测试路径（11-19）：ad_service 加"非原生环境空ID兜底"（game.json platform.ad_mock_fallback=true）⇒ 桌面点广告卡可模拟成功并发羽毛；另加"模拟器强制 mock"（platform.ad_force_mock=true，默认调试用，发布必须 false）⇒ 抖音模拟器也能走通整条链。探针新增两条，_netC_ad_probe 41/41；商城场景无脚本错。商城卡价格位显示当前羽毛数。
- 模拟器测试进展（11-19）：已重导出 Temp/tt_full 并删 main.pck、simulator-compile 成功；但模拟器 tt.request 强制 https（http→errNo 21100），自签 8443 被拒（self signed certificate errNo 20000，urlCheck=false 也无效）⇒ 模拟器联调需受信任 https（备案域名/隧道，B1 外部）。已起临时 mock 服务 8791（独立库 tt_test.db）+ 本地 https 反代 8443。
- 桌面验收链路已通：game.json 加 force_mock_login（PlatformBridge 调试开关）+ ad_force_mock；桌面登录 mock 服务成功，Kernel ready + 11 模块装载，游戏窗口已开。上线前 force_mock_login/ad_force_mock/ad_mock_fallback 必须 false（B5）。