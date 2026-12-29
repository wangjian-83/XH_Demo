# 《循环》（XunHuanGD）AI 工程约束与商业化红线

> 本文件为全项目最高优先级常驻边界规则（Always-On Rules）。任何代码阅读、设计、修改、重构与验收均须严格遵守本文件。详细背景与阶段定案以 `docs/` 下对应唯一设计文档为准。

---

## 一、工程基线与环境定界

1. **项目与引擎**：2D 战棋 + 大世界探索商业游戏《循环》，引擎固定为 **Godot 4.5.2**（渲染器 `GL Compatibility`，基准分辨率 `1280×720`，`canvas_items` 拉伸）。
2. **本机无头引擎**：`C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe`（严禁用 4.7 Mono 版跑本项目脚本或改写配置版本）。
3. **仓界隔离**：
   - 客户端主仓：`e:\GodotProject\WebGameGD\XunHuanGD`
   - 独立服务端仓：`E:\GodotProject\WebGameGD\XunHuanServer`（Node 24 唯一账房，严禁混入客户端仓库或导出包）。
4. **多端范围**：抖音小游戏（`tt-minigame`）、微信小游戏、TapTap（Android / iOS）、TikTok（海外）及 PC。

---

## 二、防漂移工作流纪律（施工前必检）

1. **先侦察后动手**：
   - 动工前必须先检索现有模块（`Assets/Scripts/Core/module/ModuleCatalog.gd` 登记的 12 个业务模块 + `Autoload/Boot/Core/Net` 底座）以及 `docs/` 下最新定案（特别是 `docs/网络模块设计.md`、`docs/网络架构改良工作清单.md`、`docs/命名重置工作约束_2026-12-08.md`、`docs/项目模块拆分_2026-12-04.md`）。
   - 需求存在关键未决分支（数值口径、跨阶段边界、UI 归属）时，**先向用户提问对齐，禁止凭空脑补数据结构或自行拍板业务规则**。
2. **严锁改动半径**：
   - 只修改当前任务明确指定的模块/文件及因签名变更必须同步的引用点（含 `has_method()` / `call()` / `Callable` 字符串门、配置 Schema、受影响探针）。
   - **禁止顺手重构**无关代码、禁止跨阶段提前过度开发（例如前期只走已定权威插座，不私自提前铺设中期拍卖行/房间服重业务）。
3. **保护工作区与编辑器缓存**：
   - **严禁**未经用户明确指令执行 `git reset --hard`、`git checkout --`、`git restore`、`git clean`、`git push --force` 或递归删除源码目录。
   - **严禁**在工程内创建 `.bak`、`.bak_*`、`*_backup*` 等备份副本文件；临时实验统一放 `Temp/`（不进包）。
   - 执行文件重命名、移动目录或批量改 `class_name` / `.tscn` 引用前，必须先检查是否有非无头的 Godot 编辑器进程正在运行，避免编辑器回写冲掉 `.uid` 与场景引用。
4. **实证验收闭环（零空头汇报）**：
   - 任何 `.gd`、`.tscn`、`.json` 修改完成后，必须通过 Godot 4.5.2 无头模式完成脚本/场景编译加载校验，并运行对应功能的 `tests/*Probe.tscn`（或 `res://tests/Smoke.tscn`）。
   - **未实际运行并看到退出码 `0` 与 `PASS` 结果前，严禁向用户汇报“已修复/已完成/测试通过”**。

---

## 三、架构与模块边界红线

1. **模块与 Autoload 冻结**：
   - 全局 Autoload 仅允许 `Kernel` 与 `tt`，**严禁新增 Autoload**。
   - 注册业务模块固定为 `ModuleCatalog.gd` 中的 12 个（`input / data / pool / util / clock / ui / ai / meta / battle / adventure / quest / audio`，外加底座直装的 `Net` 及子块 `Craft`、`Locomotion`）。未经用户明确批准，**严禁新增第 13 个注册模块**。
2. **解耦与通信纪律**：
   - **禁业务直连 `Kernel`**：`Assets/Scripts/` 下除底座目录（`Core`、`Autoload`、`Boot`、`Net`）外的业务脚本，严禁新增对 `Kernel` 的直接代码调用。
   - **事件驱动、禁每帧轮询**：跨模块联动统一走 `EventBus` + `Topics` 事件或 `XxxMgr.Instance`（配合 `IsLive()` 判活）；**严禁在 `_process` / `_physics_process` 中每帧轮询跨模块或玩家格子状态**，消息必须在状态真正生效后派发。
   - **禁业务模块新增 `class_name`**：业务模块脚本不新增全局 `class_name` 污染全局命名空间（底座 `Core/Autoload` 与编辑器插件 `Addons` 按现行规范除外）。
   - **表驱动替代分支链**：交互类型、协议路由、AI 节点、平台后端一律走注册表/字典表驱动，禁止堆砌长 `if-elif` 类型分发链。
   - **UI 场景纪律**：游戏界面面板一律用 `.tscn` 承载，禁止用纯 GDScript 代码硬搭业务面板；按约定由用户制作的 `.tscn` 未交付前，只编写逻辑服务与 `Topics` 事件接线。
3. **单源常量与文件体量**：
   - 跨模块共享常量只准在 `Assets/Scripts/Core/define/ConstDefine.gd` 单源定义，严禁在 `AdventureModelDefine.gd` 等模块词表重复定义同名常量。
   - 单个 `.gd` 文件硬上限 **3,000 行**：新文件严禁超限；存量超 3,000 行的历史大文件（`MapGenJob.gd`、`MapGenerator.gd`、`WorldSim.gd`）只准拆减、严禁继续堆大。

---

## 四、编码、命名与格式硬口径

1. **强制 Tab 缩进**：
   - `Assets/Scripts/` 下所有 `.gd` 文件**全文强制使用制表符（`\t`）缩进**，行首连续空白中出现任何空格（含空格混 Tab）一律拦截。
2. **五类命名硬口径**（详见 `docs/命名重置工作约束_2026-12-08.md`）：
   - 除引擎原生虚拟回调（`_ready`、`_process`、`_physics_process`、`_init`、`_static_init`、`_enter_tree`、`_exit_tree`、`_input`、`_gui_input`、`_draw`、`_notification` 等）与明确豁免项外，**任何新增标识符严禁出现下划线**：
     1. **类 / 方法 / 脚本文件名**：大写开头驼峰 `PascalCase`（如 `SaveStore.gd`、`LoadGame()`）。
     2. **公共字段（含 `@export`、公共 `static var`）**：`PascalCase`；**私有成员变量**：小写开头驼峰 `camelCase`（**不带前导下划线**）。
     3. **方法体内局部变量（含 `for` 循环变量）**：`_` + 小写驼峰（如 `var _gameConfig`、`for _id in _list:`）；**被使用的函数参数不带 `_`**，仅未使用的形参保留 `_` 前缀。
     4. **常量与枚举成员**：全大写 + 下划线 `UPPER_SNAKE_CASE`；**枚举名与信号名**：`PascalCase`。
     5. **JSON 键 / 错误码 / 动作码 / 存档键 / 内容 ID**：统一 `camelCase`（仅引擎主题属性、Shader uniform、抖音 SDK 原生字段、一期存档 HTTP 协议既定字段、`WorldHosts` 的 `get__/set__` 豁免）。
3. **注释与 JSON 落盘纪律**：
   - 主体运行时代码（模块 0~16）新增或修改类/方法/关键字段时，同步维护清晰规范的中文注释；`tests/` 与 `Temp/` 探针不作软著注释要求。
   - 任何 `.json` 配置文件写入后必须确保 UTF-8 编码合法且通过标准 JSON 解析校验，严禁坏 JSON 或带注释伪 JSON 落盘。

---

## 五、商业化稳定性与多端上架红线

1. **云厂商无关 & 零硬编码（发布门禁必查）**：
   - `Assets/Scripts/` 源码内**严禁硬编码**任何带主机名的 `http://`、`https://`、`ws://`、`wss://` URL，严禁出现 `localhost`、`127.0.0.1`、`0.0.0.0`、`trycloudflare.com`、`ngrok` 或特定云厂商域名/SDK 字样（`myqcloud.com`、`aliyuncs.com`、`volces.com` 等）。
   - 所有服务端地址、CDN 地址、平台开关与合规参数必须统一经 `Assets/Config/game.json` 及 `Assets/Config/platform/<backend>.json` 注入。
2. **权威插座、幂等与确定性**：
   - **经济写入唯一出口**：货币与物品变更必须走 `DataMgr` / `DataService` 的 `*Async` 权威事务接口（携带域前缀 `requestId` 保证幂等，物品 `uid` 全程为 `String`），**所有 `*Async(` 调用点必须显式写 `await`**（严禁悬空丢失协程）。
   - **战棋内核 100% 确定性**：`Assets/Scripts/Battle/core/*.gd` 内严禁裸调全局 `randf()`、`randi()`、`randomize()`、`Time.*`、`OS.*`，随机数只准走带种子的 `rng` 实例，确保 5 键战斗结算包摘要可复现。
   - **大世界多人接缝**：世界状态写入优先走 `WorldSession` / `LocalWorldAuthority.ApplyCommand`，主角与单位表现保持 `actors[actorId]` 兼容，不写死单主角全局耦合。
   - **广告与网络防重入**：激励视频发奖、支付/商城购买、存档上传与登录请求必须有飞行锁（in-flight guard）、超时兜底与幂等 `requestId`，禁止连点双发或静默 `pass` 吞错。
3. **存档安全与启动时序（D1 / D4 / D8）**：
   - 严格遵守启动时序：`HotUpdate → Kernel.Boot() → 登录/实名 → Saves.LoadRemote() → Topics.PLAYER_LOADED → 进场景`。**任何模块的 `Setup()` 严禁写存档**，档数据修复与初始化统一订阅 `Topics.PLAYER_LOADED`。
   - 云存档上传严格锁定 **9 键白名单**（`profile / inventory / board / cube / meta / flags / statistics / settings / version`）与 `ConstDefine.SAVE_BODY_LIMIT`（≤256KB），背包溢出须有上限护栏，严禁把地图或跑局 `battlefield` 塞进云存档。
4. **生命周期防崩与零内存泄漏**：
   - 凡跨 `await`（HTTP、WSS、Timer、Tween、分帧任务）后的回调逻辑，访问节点或视图前必须判活（`is_instance_valid(self)` / `is_inside_tree()`）。
   - 动态信号连接、平台 SDK 回调数组（如微信/抖音登录、广告、Socket 回调）、对象池借出节点，在 `Teardown()` / `_exit_tree()` 及超时失败分支中必须对称释放，退出时不得产生 ObjectDB 泄漏。
   - 一切调试按钮、测试种子、离线跳关、作弊热键必须用 `OS.is_debug_build()` 或正式版强制为 `false` 的配置项严格隔离。
5. **多端导出与提审防雷（`export_presets.cfg`）**：
   - **抖音真机/提审只准用 `preset.0`（`tt-minigame-web`）**；**严禁**把 `preset.1`（`web_2d_trim`，会裁掉字体渲染导致手机真机文字全乱码）用于真机或发布。
   - 所有导出预设的 `include_filter` 必须包含 `*.json`；`exclude_filter` 必须排除 `tests/*, docs/*, tools/*, Temp/*, 循环/*, EditorPreview/*, Addons/ttsdk.editor/*, *.log, *.md, *.bak, *.bak_*`，守住小游戏 20MB 包体上限。
   - 正式发包前必须跑通 `python tools/CheckReleaseConfig.py`（确保关闭全部 Mock 登录/广告/调试开关、关闭 `douyin_debug/remote_debugger_on`、启用正式 HTTPS/WSS 域名且无占位广告位 ID），并按 `region`（`cn` / `global`）核对实名与内容安全审核策略。

---

## 六、架构自省：七大高频缺陷与防伪铁律（提炼自《网络模块独立审查》）

> 以下 7 类问题是 AI 在本项目中曾实际犯过的典型架构与实现缺陷，任何新设计与编码必须逐条对表自查：

1. **杜绝“伪插座 / 表面改名”（True Seams Only）**：
   - **真异步**：凡命名为 `*Async` 的接口必须是真协程（本地实现也须经 `await YieldAsync()` 同帧挂起），调用方必须显式 `await`；**严禁**用 `call_deferred("*Async")` 逃避协程传递而吞掉失败与回滚。
   - **意图事务优于客户端编排**：涉及“扣款 + 发货 + 失败回滚”的业务（商城购买、合成、附魔、任务领奖、战斗结算），必须封装为 `DataAuthority` 的**单一意图事务**（如 `PurchaseAsync`、`ClaimRewardAsync`、`CraftAsync`、`SettleBattleAsync`），严禁在 UI 或业务层分多次独立请求自己拼补偿。
   - **因果序不可倒置**：接入 `BattleAuthority` / `DataAuthority` / `WorldSession` 时，数据流必须是 `输入请求 → Authority 裁定并产出结果/奖励计划 → 落账与表现`，严禁“业务先发奖改状态，事后调 Authority 补记日志”。
   - **基类不漏底、不留空镜像**：抽象基类（如 `WorldSession`）严禁暴露本地实现句柄（如 `Sim()` 只准留在 `LocalWorldSession`）；新增代码不准直接调 `sim.` 写状态；新增渲染/状态映射表（如 `actors[actorId]`）必须让主路径真正从其中读取，严禁建“只写不读”的死字典。
2. **杜绝“只改表层常量、漏查嵌套旁路与副作用”（Deep Data-Flow & Pure Serializers）**：
   - **单源白名单**：如 `SaveStore.UPLOAD_KEYS` 等协议字段集全仓只许一个定义源，名册/快照/子模块必须通过函数衍生引用，严禁手抄第二份键列表导致绕过（如 `battlefield` 借 `meta.characters[i].characterState` 偷渡上传并使存档翻倍）。
   - **纯序列化函数**：`UploadBody()`、`ToDict()`、`Serialize*()`、`CanonicalJson()` 等序列化方法必须是**无副作用纯函数**，严禁在序列化过程中偷偷改写内存存档或触发 `MarkDirty` / `storeActiveCharacter`。
   - **深层载荷实测**：探针校验上传体/协议包时，必须**递归扫描完整 JSON 树并统计各顶层键 UTF-8 字节数**，绝不只测顶层 `keys()`。
3. **杜绝“信任边界倒置”（Zero-Trust Server & Fail-Closed Compliance）**：
   - **身份只信服务端令牌绑定**：服务端（`XunHuanServer`）的 `uid`、`platform`、`openid`、`nickname`、`realnameVerified` 必须且只能从服务端身份表/档案表按验证通过的 `token` 反查；**绝对忽略**客户端 URL 参数、自定义 Header（如 `x-client-platform`）或消息体里自报的平台与昵称。
   - **合规闸门服务端兜底且 Fail-Closed**：国内实名闸门必须在服务端 `/save` 与 WSS 入口兜底执行（返回 `realnameRequired`）；全区敏感词与平台内容安全审核（抖音 `antidirt` / 微信 `msgSecCheck` v2 必传真 `openid` / 通用 HTTP 审核适配器）必须在 WSS 入口及玩家可见文本写入入口（如昵称设置接口）兜底执行（一期 `/save` 为不透明整包，不逐次扫描全文）；缺少审核提供方或调用异常时默认拒绝（`fail-closed`），海外区同样不得无审核裸奔。
   - **令牌不进 URL**：Web/H5 原生 `WebSocket` 不支持自定义握手 Header，且 URL `?token=` 会泄漏进反向代理访问日志；长连接鉴权优先走建连首帧 `auth` 信封或服务端受控关闭码（如 `4401`），不在日志留明文凭证。
4. **杜绝“只写正常流、漏掉分布式五态异常矩阵”（5-State Fault Matrix）**：
   - 任何登录、存档、WSS 长连接、购买与房间/位面逻辑，落盘前必须覆盖以下 5 种异常态：
     1. **顶号与单会话互斥**（WSS `4001 replaced` / HTTP `409 sessionReplaced`：立即停重连、回登录屏提示，严禁双设备自动重连互踢，严禁在活体游戏场景中途静默重放 `PLAYER_LOADED`）；
     2. **令牌过期恢复**（`401` / `4401 authExpired`：仅触发一次刷新重登，失败即停机通知，严禁拿旧 token 无限死循环重连）；
     3. **换号防串档**（`SaveStore` 必须校验 `boundUid`；检测到 `uid` 变更时严禁用新账号 token 刷旧账号脏档，必须先清本地态、断旧连接与聊天缓存）；
     4. **退避防雪崩**（断线重连必须采用 **Full Jitter 随机抖动**，且仅在非被踢/非鉴权终止态下响应 `Topics.APP_RESUMED` 前台立即重连）；
     5. **防重入与查询限流**（客户端异步操作必须有 `inFlight` 锁+禁用按钮；服务端对 `history/channels/subscribe` 等读操作同样加每连接令牌桶与每 IP 连接上限，防流量放大攻击）。
5. **杜绝“桌面思维掩盖小游戏真机与跨语言差异”（Target Runtime & Cross-Language Parity）**：
   - **主力平台实效核查**：抖音/微信小游戏（WebGL/WASM + `tt/wx` 桥接）与桌面原生网络栈不同；涉及 gzip 压缩、Socket 关闭码、文件缓存的优化，必须确认在小游戏分支未被 `false` 开关短路，且回调（如 `send` 的 `success/fail`）真实接线。
   - **禁进程时钟拼持久化 ID**：`Time.get_ticks_msec()` / `get_ticks_usec()` 每次重启归零，**严禁**用于生成 `requestId`、物品 `uid` 或幂等单号；必须使用 `uid + Crypto 随机会话 nonce + 自增序号` 或带来源命名空间（`c:<sessionNonce>:<seq>`，每次启动生成新随机会话 nonce / `s:<serverId>`）。
   - **跨语言摘要禁裸浮点**：GDScript `JSON.stringify(1.0)` 为 `"1.0"` 而 Node.js 为 `"1"`；凡需双端对拍哈希/签名的结构（如战斗结算包）**只准用整数**，并建立 GDScript ↔ Node 双端同向量对拍测试；协议信封必须带版本号 `v` 且单字段禁止混用双重语义（如连接 `seq` 与频道 `cseq` 必须分离）。
   - **平台名称单源读取**：统一调 `Platform.PlatformName()`，严禁在业务代码里散读 `gameConfig.get("platformId")`。
6. **杜绝“违背带宽第一约束”（Bandwidth-First Discipline）**：
   - 铭记全机第一瓶颈是**公网出带宽与流量成本**：聊天等高频频道必须“打开面板才订阅、关闭即退订”（严禁握手自动进线空耗扇出）；存档演进坚持按顶层键哈希增量上传；心跳与下行数据合并抑制冗余 ping；废除旧方案（如 `hash(uid)%64` 或旧反射兼容桩）时同步删净死代码。
7. **如实汇报边界与遗留问题（Honest Engineering Reporting）**：
   - 交付报告必须明确列出：**① 改动文件与关键取舍 ② 改前 vs 改后真实探针通过数 ③ 未完成/妥协点及原因（如因上游同步接口暂留的 TODO） ④ 需主审/用户拍板的设计决策**，严禁掩盖失败探针或假装全链已通。

