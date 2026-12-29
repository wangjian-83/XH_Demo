---
name: rigorous-feature-dev
description: >-
  《循环》（XunHuanGD）日常功能开发、Bug 修复与模块重构的防漂移五步标准作业程序（SOP）。
  在修改 Assets/Scripts、Addons 或 XunHuanServer 业务代码时使用，确保先侦察定界、最小化修改并跑通对应无头探针实证。
---

# 严谨功能施工与探针实证 SOP

执行任何代码新增、Bug 修复或重构任务时，严格按以下 5 步推进，禁止跳步。

---

## 第 1 步：侦察定界（动工前）

1. **查模块与定案**：核对 `Assets/Scripts/Core/module/ModuleCatalog.gd`（12 注册模块边界）、`Assets/Scripts/Core/define/ConstDefine.gd`、`Assets/Scripts/Core/events/Topics.gd` 及 `docs/` 下关联设计文档。
2. **锁改动清单**：明确列出本轮允许触碰的文件；凡不在任务范围内的既有小瑕疵只记录汇报，**严禁顺手跨模块扩写**。
3. **跨层影响排查**：若修改方法名、信号名、JSON 键或常量，全文检索所有引用点（包括 `has_method()`、`call()`、`Callable` 字符串门、`Addons/` 编辑器 Schema、`Assets/Config/` 数据表与受影响 `tests/*Probe.gd`），同批同步。

---

## 第 2 步：架构与编码红线核查（写代码时）

- **格式与命名**：全文 **Tab（`\t`）缩进**；类名/方法名/文件名 `PascalCase`（无下划线，仅 Godot 原生回调豁免）；公有字段 `PascalCase`、私有字段 `camelCase`（无前导 `_`）；局部变量 `_camelCase`；被使用形参无 `_`；常量 `UPPER_SNAKE_CASE`。
- **模块解耦**：业务模块零 `Kernel` 直调、零新增全局 `class_name`、零 `_process` 跨模块状态轮询、UI 面板一律走 `.tscn`。
- **异步与生命周期**：所有 `*Async(` 必带 `await`；`await` 恢复后操作节点前必查 `is_instance_valid(self)` / `is_inside_tree()`；动态信号、SDK 回调数组、对象池借出节点在 `Teardown` / `_exit_tree` / 超时分支对称清理（退出零 ObjectDB 泄漏）。
- **涉及网络/权威/存档/多端时**：同步阅读并执行 [architecture-anti-drift](../architecture-anti-drift/SKILL.md) 七大清单。

---

## 第 3 步：静态门禁自检

运行全仓架构与防伪插座扫描脚本，确认零违规：

```powershell
python "e:\GodotProject\WebGameGD\XunHuanGD\tools\CheckArchitectureGates.py"
```

---

## 第 4 步：无头编译与对口探针实证（必跑）

使用本机 Godot 4.5.2 无头控制台运行增量编译校验及对应模块的功能探针：

### 1. 增量脚本与场景编译校验
```powershell
& "C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe" --headless --path "e:\GodotProject\WebGameGD\XunHuanGD" --script tools/VerifyChangedAssets.gd -- res://Assets/Scripts/<修改路径>.gd
```

### 2. 模块对口探针速查表（按改动模块选择必跑项）

| 改动领域 | 必跑无头探针命令（`--headless --path "e:\GodotProject\WebGameGD\XunHuanGD"`） |
|---|---|
| **通用底座 / 冒烟** | `res://tests/Smoke.tscn`、`res://tests/AsyncAwaitLintProbe.tscn` |
| **存档 / 角色名册 (Save / Roster)** | `res://tests/SaveUploadD4Probe.tscn`、`res://tests/NetBSaveRemoteProbe.tscn`、`res://tests/characterIsolationProbe.tscn` |
| **经济权威 / 商城 / 背包 (Data)** | `res://tests/DataAuthorityProbe.tscn`、`res://tests/NpcShopTransactionProbe.tscn`、`res://tests/EquipmentWearProbe.tscn` |
| **副业 / 合成 / 附魔 (Craft)** | `res://tests/CraftFailureRefundProbe.tscn`、`res://tests/EnchantProbe.tscn` |
| **战棋战斗 / 结算确定性 (Battle)** | `res://tests/NetReplayProbe.tscn`、`res://tests/NetEBattleAuthorityProbe.tscn`、`res://tests/BattleSettlementProbe.tscn` |
| **大世界 / 会话 / 交互 (Adventure)** | `res://tests/WorldSessionSeamProbe.tscn` |
| **网络 / WSS / 聊天 / 平台合规 (Net)** | `res://tests/WsTransportProbe.tscn`、`res://tests/NetASocialProbe.tscn`、`res://tests/RegionComplianceProbe.tscn`、`res://tests/LoginPlatformEntryProbe.tscn` |
| **AI / 行为树 / 关系知识库 (AI)** | `res://tests/AiGraphsProbe.tscn`、`res://tests/EmotionProbe.tscn`、`res://tests/KnowledgeProbe.tscn` |
| **独立服务端 (`XunHuanServer`)** | 在 `E:\GodotProject\WebGameGD\XunHuanServer` 下运行 `npm test` 与 `npm run test:zone` |

---

## 第 5 步：实证汇报

向用户汇报时，必须附上实际跑过的探针名与通过计数（例如 `SaveUploadD4Probe 28/0`、`npm test 81/0`），明确区分“本轮修复结果”与“未触碰的既有基线问题”。
