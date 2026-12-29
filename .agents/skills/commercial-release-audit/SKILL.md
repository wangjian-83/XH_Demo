---
name: commercial-release-audit
description: >-
  《循环》（XunHuanGD + XunHuanServer）商业化提审、导出打包与上线前全链路门禁审计 SOP。
  当用户要求准备发版、导出抖音/微信小游戏包、构建 TapTap Android/iOS 包、核查包体与上架合规风险或部署上线环境时必须激活本技能。
---

# 商业化发布与多端上架门禁审计 SOP

在执行任何提审构建、真机量包或正式服上线前，必须按顺序逐关核验以下 **5 道上架门禁**。任一门禁红灯，严禁产出提审包。

---

## 门禁 1：配置去开发态与去硬编码自动扫描

在仓库根目录执行只读发布门禁与架构扫描：

```powershell
python "e:\GodotProject\WebGameGD\XunHuanGD\tools\CheckReleaseConfig.py"
python "e:\GodotProject\WebGameGD\XunHuanGD\tools\CheckArchitectureGates.py"
```

**必须全部满足（0 问题）**：
- `Assets/Config/game.json` 与 `Assets/Config/platform/<backend>.json` 中：
  - `platform.forceMockLogin == false`、`platform.mockLogin == false`
  - `platform.adForceMock == false`、`platform.adMockFallback == false`、`platform.adDebug == false`
  - `debug.offlineTest == false`、`debug.craftTestSeed == false`
  - `network.baseUrl` 为正式备案 `https://` 域名，`network.wsUrl` 为正式 `wss://` 域名（无 `localhost`、`127.0.0.1`、内网 IP、`trycloudflare.com`、`ngrok`）
  - `update.enabled == true` 时 `update.manifestUrl` 为正式 `https://` 地址且 `update.channel` 不为 `dev/local/test`
  - 广告位 ID（`rewardAdUnitId` / `interstitialAdUnitId` / `bannerAdUnitId`）无 `xxxx` 占位符
- `Assets/Scripts/` 全树零硬编码域名/IP、零单一云厂商专有 SDK 依赖。

---

## 门禁 2：核心回归探针矩阵全绿

使用 Godot 4.5.2 无头模式跑完商业化底线探针组：

```powershell
$godot = "C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe"
$proj  = "e:\GodotProject\WebGameGD\XunHuanGD"
foreach ($scene in @(
  "res://tests/Smoke.tscn",
  "res://tests/AsyncAwaitLintProbe.tscn",
  "res://tests/SaveUploadD4Probe.tscn",
  "res://tests/DataAuthorityProbe.tscn",
  "res://tests/NetReplayProbe.tscn",
  "res://tests/WsTransportProbe.tscn",
  "res://tests/NetASocialProbe.tscn",
  "res://tests/RegionComplianceProbe.tscn"
)) {
  Write-Output ">>> Running $scene"
  & $godot --headless --path $proj $scene
  if ($LASTEXITCODE -ne 0) { throw "Probe failed: $scene" }
}
```

---

## 门禁 3：平台专属打包与提审防雷清单

### A. 抖音 / 微信小游戏端
1. **严禁使用裁剪字体模板**：抖音真机与提审**只准使用 `preset.0`（`tt-minigame-web`）**；**绝不可用 `preset.1`（`web_2d_trim`）**（会剥离 `TextServerAdvanced` 导致手机端所有文字乱码）。
2. **过滤器与 20MB 包体生死线**：
   - `include_filter` 必须含 `*.json`（27+ 份运行时 `FileAccess` 直读 JSON 无 `.import`）。
   - `exclude_filter` 必须排除 `tests/*, docs/*, tools/*, Temp/*, 循环/*, EditorPreview/*, Addons/ttsdk.editor/*, *.log, *.md, *.bak, *.bak_*`（仅 `tests/` 就超 30MB，漏排必炸包）。
   - 抖音导出后上传前：按 `docs/网络模块设计.md §1.4` 核查并删除冗余 `godot/main.pck`（开启 `subpackage_on=true` + `brotli_on=true`），确认总包体 < 20MB。
   - `douyin_debug/remote_debugger_on` 必须为 `false`，`remote_debugger_url` 为空。
3. **后台域名白名单**：确认正式 `https://` 与 `wss://` 域名及 CDN 域名已全部录入抖音/微信公众后台的 `request`、`socket`、`downloadFile` 合法域名列表。
4. **广告与 UI 规范**：激励视频发奖带幂等 `requestId`，Banner 避开底部手势安全区与核心操作区，切后台正确暂停/恢复音频与重连。

### B. TapTap（Android / iOS）与海外（TikTok / Global）
1. **区域合规隔离**：
   - 国内包（`region: "cn"`）：服务端 `REGION=cn`、`REQUIRE_CONTENT_AUDIT=true`，强制启用实名认证闸门、敏感词与平台内容安全审核、适龄提示与防沉迷接口预留。
   - 海外包（`region: "global"`）：服务端独立海外节点，不弹中国身份证实名框，但**必须保留**基础敏感词 + 第三方/HTTP UGC 审核及玩家举报/屏蔽能力（满足 TikTok / Google Play / App Store UGC 审核条款）。
2. **版本号与签名**：核对 `export_presets.cfg` 中 `version/code` 递增、`version/name` 与服务端 `MIN_CLIENT_VERSION` 对齐、正式 Release Keystore / Provisioning Profile 签名有效、权限最小化（仅保留必要网络权限）。
3. **调试入口清零**：全局检索确认无裸露的作弊按钮、跳关入口或未受 `OS.is_debug_build()` 保护的测试面板。

---

## 门禁 4：独立服务端（`XunHuanServer`）上线环境变量核查（O6 清单）

正式服启动前逐项核对环境变量（**不设等于没做**）：
- [ ] `MOCK_LOGIN=0`、`SMS_DEV_ECHO=0`（严禁生产服开启开发免登或短信回显）
- [ ] `TOKEN_SECRET` 已设为高强度固定随机密钥（避免重启踢掉全服登录态）
- [ ] `REALNAME_PEPPER` 已设为独立高熵密钥
- [ ] `METRICS_TOKEN` 已设值（保护 `/metrics` 监控接口）
- [ ] `MIN_CLIENT_VERSION` / `MIN_API_VERSION` 已按首发包版本设定（激活 426 版本闸门）
- [ ] `REGION` 与 `REQUIRE_CONTENT_AUDIT` 已显式设定，且内容审核凭证/HTTP 审核源连通（默认 fail-closed）
- [ ] 平台 `AppSecret` 上线前已在开放平台后台重置并仅通过环境变量注入
- [ ] Nginx 反代已开启 TLS（HTTPS + `/ws` Upgrade WSS）、登录/短信接口 `limit_req` 429 限流，以及数据库定时异地对象存储备份与磁盘告警。

---

## 门禁 5：真机闭环终验

提审前必须在手机真机（非桌面模拟器）走通以下 4 步：
1. **首进登录链**：平台一键登录 → 实名认证闸门 → 拉取初始云存档 → 建角进入游戏。
2. **存档与换机恢复**：获得物品/货币 → 切后台触发 `on_hide` 上传 → 换设备/清本地缓存同号重登 → 角色与资产 100% 一致且存档体积远低于 256KB。
3. **公屏聊天与审核**：打开聊天面板才进线收发消息 → 发送测试敏感词被服务端拦截并收到明确提示 → 关闭面板退订。
4. **双端顶号保护**：设备 B 登录同账号 → 设备 A 收到 `4001` / `409` 后立即退回登录屏提示，不发生双机无限重连互踢或串档。
