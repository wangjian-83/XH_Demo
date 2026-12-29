---
name: architecture-anti-drift
description: >-
  《循环》（XunHuanGD + XunHuanServer）架构设计、插座改造、网络协议、存档同步、多平台接入与跨阶段扩展的防漂移自审 SOP。
  当涉及 DataAuthority/BattleAuthority/WorldSession 权威插座、WebSocket/HTTP 协议、存档序列化、账号/实名/内容审核合规或多端适配时必须激活本技能。
---

# 架构防漂移与“真插座”自审 SOP（提炼自《网络模块独立审查》）

本技能针对 AI 在架构设计与跨模块施工中最容易犯的 **7 类系统性缺陷**，规定了动工前与收工前的逐项核对清单。凡触及架构边界、权威层、网络、存档或平台适配，**必须逐项过关**。

---

## 一、七大架构陷阱与强制反制准则

### 1. 真插座检验（防“改名式伪异步 / 事后记账 / 漏底基类” —— 对应 P0-4, P2-1, P2-3, P2-4）
- [ ] **真协程挂起**：所有 `*Async` 方法在本地实现（`Local*Authority`）内部也必须真挂起（如 `await YieldAsync()`），所有调用点必须显式 `await`。**严禁**用 `call_deferred("*Async")` 切断协程链（会导致失败无法回传、UI 无法回滚）。
- [ ] **意图事务粒度**：凡涉及“扣钱 → 给物 → 失败回滚”的组合动作，必须在 `DataAuthority` 定义**单一意图事务**（如 `PurchaseAsync`、`CraftAsync`、`ClaimRewardAsync`、`SettleBattleAsync`），严禁由客户端 UI/服务发多笔独立请求拼装补偿。
- [ ] **权威因果序**：必须是 `请求 → Authority.Start/Execute/Settle 裁定并产出 grants/state → 落账与表现`；严禁业务先发奖改背包、事后再调 `Authority.Settle()` 补日志；同一份动作序列只留唯一归属方，不双份冗余记录。
- [ ] **基类不漏底、不建死镜像**：抽象基类（如 `WorldSession`）不得暴露 `Sim()` 等本地实现句柄；新增状态写操作必须走 `Authority().ApplyCommand(...)`；若引入渲染表/映射表（如 `actors[actorId]`），主读取/渲染路径必须真实消费该表，否则宁可不建，绝不留“只写不读”的空接缝。
- [ ] **双写互斥联动**：整包存档白名单必须与 `DataAuthority.AuthorityMode()` 归属表联动——一旦某域（如 `inventory` / `currencies`）切换为服务端逐笔权威，自动退出整包 `UploadBody`，严防 last-writer-wins 覆盖服务端账本。

### 2. 全链路数据流与纯序列化（防“表层改常量、深层偷渡翻倍” —— 对应 P0-1, P3-5）
- [ ] **单源派生**：字段白名单（如 `SaveStore.UPLOAD_KEYS`）、状态键表全仓只能有 **1 处真理源**；角色名册（`CharacterRoster`）、迁移器、快照必须通过函数衍生引用，严禁手抄第二份数组。
- [ ] **避免激活态双份冗余**：序列化云存档时，当前激活角色以顶层字段为唯一真相，不重复往 `meta.characters[i].characterState` 深拷贝同一份数据；历史迁移字段（如 `legacyCharacterData`）迁移完成后即清理。
- [ ] **纯序列化铁律**：`UploadBody()`、`ToDict()`、`CanonicalJson()`、`BuildEnvelope()` 必须是**零副作用纯函数**，严禁在读取/序列化时偷偷改写内存状态或触发 `storeActiveCharacter` / `MarkDirty`。
- [ ] **递归载荷验证**：编写存档/网络探针时，必须**递归扫描完整序列化树**确认禁传键（如 `battlefield`）在任意嵌套深度均为 0 命中，并打印各顶层键 UTF-8 字节数断言体积预算。

### 3. 零信任与合规服务端兜底（防“客户端自报身份绕过审核/实名” —— 对应 P0-2, P1-5, P1-7）
- [ ] **身份字段只信服务端库**：`uid`、`platform`、`openid`、`nickname`、`realnameVerified` 必须由服务端根据已验签 `token` 从身份表/档案表反查；**完全忽略**客户端 Query、Header（`x-client-platform`）或消息体上传的平台与昵称。
- [ ] **合规与审核 Fail-Closed**：
  - 国内实名拦截必须在服务端 `/save` 与 WSS 业务入口兜底（返回 `realnameRequired`），客户端 `region` 配置仅作界面展示。
  - 内容安全审核必须覆盖全账号类型：抖音走 `antidirt`、微信走 `msgSecCheck` v2（必传真实 `openid`）、手机号/账密及海外区走通用可插拔 HTTP 审核适配器 + 本地归一化敏感词库；缺少审核提供方或超时默认 **fail-closed**，严禁 `region != cn` 直接裸奔跳过。
  - 玩家昵称仅在改名写入时审核落库，聊天广播只取服务端已审昵称（异常回退 `玩家<uid末4位>`）。
- [ ] **跨端统一且不泄密的 WS 鉴权**：浏览器 H5 `WebSocket` 不支持自定义握手 Header，小游戏握手失败拿不到 HTTP 401 状态码，URL `?token=` 又会泄露到 Nginx 日志。长连接统一采用 **“建连后首帧发送 `auth` 信封（超时未鉴权即带明确自定义码如 `4401` 关闭）”**，三端（原生 / Web / 小游戏）一套逻辑跑通。

### 4. 分布式五态异常矩阵（防“只跑单机正常流” —— 对应 P0-3, P1-3, P1-4, P1-8, P3-1）
写任何网络、存档、长连接、商城逻辑时，必须逐一核对以下 5 个非正常态：
1. **顶号与单会话互斥**：WSS 收到 `4001 replaced` 或 HTTP 收到 `409 sessionReplaced`（登录签发 `sessionId`），立即进入终止态并退回登录屏提示“已在其他设备登录”；**严禁**自动重连造成双机互踢死循环，**严禁**在活体世界/战斗场景中途静默重放 `Topics.PLAYER_LOADED`。
2. **令牌过期单次刷新**：收到 `401 / 4401 authExpired` 时暂停退避，通知 `AccountService` 刷新一次 token；刷新成功则重连，失败则停机提示，**严禁**拿旧 token 无限重试。
3. **换号防串档**：`SaveStore` 必须记录 `boundUid`；`LoadRemote` 或重登发现 `uid` 变化时，**严禁用新账号 token 去 Flush 旧账号的 Dirty 数据**，必须先重置本地存档态、断开旧 `SocialService` 连接并清空聊天缓存。
4. **Full Jitter 退避与前台唤醒**：断线重连延迟必须带完全随机抖动 `rand(0, min(maxDelay, base * factor^n))` 防服务端重启重连风暴；切回前台（`Topics.APP_RESUMED` / `tt.onShow` / `wx.onShow`）仅在非手动关闭、非被踢、非待刷鉴权态下重置退避立即重连。
5. **双端防重入与查询限流**：客户端异步入口加 `inFlight` 布尔锁并禁用按钮；小游戏 Socket 发送必须挂齐 `success/fail` 回调并限制入站包大小；服务端对 `history / channels / subscribe` 等**读请求同样纳入每连接令牌桶与每 IP 并发连接上限**，防止流量放大攻击。

### 5. 目标平台运行时与跨语言语义一致性（防“桌面能跑、抖音/服务端对不上” —— 对应 P1-2, P1-6, P2-2, P2-5, P2-6）
- [ ] **抖音/微信真机链路核查**：上行压缩（请求体 gzip / 业务层压缩）与下行 `accept_gzip` 必须解耦判定，确认主力平台没有被 `false` 默认值顺带关掉压缩。
- [ ] **跨会话安全 ID**：`Time.get_ticks_msec()` / `get_ticks_usec()` 每次启动归零，**严禁**拼装 `requestId` 或物品 `uid`；请求幂等键用 `<prefix>_<uid>_<cryptoSessionNonce>_<seq>`，物品 `uid` 用带来源命名空间的不透明串（客户端 `c:<installNonce>:<seq>` / 服务端 `s:<id>`）。
- [ ] **跨语言哈希零浮点**：GDScript `JSON.stringify(1.0)` 输出 `"1.0"` 而 Node.js 输出 `"1"`；凡需双端复算摘要/签名的结构（如战斗结算包）**只允许整数**（浮点统一乘固定倍率转整数，`ValidateSettlementPacket` 遇到 float 直接拒绝），并配 GDScript ↔ Node 同输入对拍断言。
- [ ] **协议信封语义单一**：冻结信封 `{v, type, seq, reqId, payload}`，`seq` 只代表单连接下行序号，频道序号单列 `cseq`，回执统一 `payload.ok / error`，非信封格式消息直接丢弃计数。
- [ ] **平台名唯一入口**：只准用 `Kernel.Platform.PlatformName()`（或注入的 `Platform` 服务），严禁读 `gameConfig.platformId`。

### 6. 带宽第一约束与零死代码残留（对应 P1-1, P1-2, P3-2, P3-3）
- [ ] **按需订阅**：公屏聊天握手 `ws.welcome` 只下发频道概况，**打开聊天面板才发 `subscribe`、关闭面板立即 `unsubscribe`**（仅低频全服公告常驻）；服务端支持空线回收与低人数线合并引导。
- [ ] **增量存档**：按顶层键哈希对比，只上传发生变化的键，减少 80%+ 日常防抖流量；服务端有下行数据时可顺延心跳抑制冗余 ping。
- [ ] **删旧不留桩**：废弃旧分线公式（如 `ChannelIdFor`）或旧测试桩签名时，直接同步更新测试替身并删除旧代码，**严禁**用 `get_method_list()` 反射参数个数留永久兼容垃圾。

### 7. 诚实交付四段式汇报（防“报喜不报忧”）
每次架构或核心模块修改汇报，必须按以下 4 项如实输出：
1. **改动文件与核心取舍**（说明为什么这样设计，是否有内存/带宽权衡）；
2. **改前 vs 改后实测结果**（列出具体探针与服务端测试的 `PASS / FAIL` 数字）；
3. **未完成 / 暂留妥协点**（若因上游同步签名限制暂留 `TODO`，必须明牌写出文件行号与风险，绝不隐瞒）；
4. **需用户 / 主审拍板项**（产品规则或跨期边界由用户定夺）。
