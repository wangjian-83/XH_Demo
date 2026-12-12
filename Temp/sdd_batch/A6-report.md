# A6 报告：热更开关挪位 + 一期带能力不执行

状态：DONE（探针已写好，未运行 —— 按任务书由主会话统一跑）

## 改动文件

1. `Assets/Scripts/Net/social_service.gd`
   - `setup` 四个开关从 `_flag(...)` 改为 `_resolve_flag(game_config, key)`（:22-25）。
   - 新增 `_gateway_flag(key)`（:99-108）：`_kernel.get("assets")` → 校验 `has_method("load_json")` → `load_json("data/feature_flags.json", {})`；键存在则返回值（含 false），否则返回 null。逐字采用任务书代码块。
   - 新增 `_resolve_flag(game_config, key)`（:111-115）：gateway 有值优先（`bool(gw)`），否则退回 `_flag(game_config, key)`。
   - `_flag` 原样保留（:118-126）作 fallback；`is_enabled` / `channel_id_for` / 八接口均未改动。

2. 新建 `Assets/Config/data/feature_flags.json`
   ```json
   {
     "chat_enabled": false,
     "rank_enabled": false,
     "mail_enabled": false,
     "achievement_online": false
   }
   ```
   与任务书逐字一致，2 空格缩进，LF。

3. `Assets/Config/game.json`
   - 顶层 `cdn_base_url`: `"http://127.0.0.1:8792"` → `""`。
   - `update.enabled`: `true` → `false`；`update.manifest_url`: localhost URL → `""`；`update.required` 保持 `false`，`update.channel` 保持 `"dev"`。
   - `network` 节点删除 `chat_enabled` / `rank_enabled` / `mail_enabled` / `achievement_online` 四键。
   - `network.base_url`（现 `http://192.168.0.4:8791`）**未动**；`platform` / `boot` / `debug` 节点未动。

4. 新探针 `tests/_netA_flags_probe.gd`
   - 仿 `_netC_account_probe.gd`：真 `Kernel`（autoload，带真 config/assets）验产品配置；`FakeKernel extends Node` + `FakeAssets extends RefCounted`（`load_json` 返回预设 data）验 gateway 优先级与回退。
   - 结尾 `print("[NETA_FLAGS] RESULT pass=%d fail=%d")` + `get_tree().quit(...)`。

5. 新探针 `tests/_netA_flags_probe.tscn`
   - 仿 `_netC_account_probe.tscn`：root `Node` + `ext_resource` 指向探针脚本（`load_steps=2`）。

## 探针断言清单（全部通过时共 28 条）

### 用例 1：game.json 热更一期关闭（6 条）
1. game.json 有 update 节点（Dictionary）
2. `update.enabled == false`
3. `update.manifest_url == ""`
4. 顶层 `cdn_base_url == ""`
5. `update.required` 保持 false
6. `update.channel` 保持 "dev"

### 用例 2：network 节点四键已删（6 条）
1. game.json 有 network 节点（Dictionary）
2-5. `network` 不含 `chat_enabled` / `rank_enabled` / `mail_enabled` / `achievement_online`
6. `network.base_url` 非空（本批未改动）

### 用例 3：feature_flags.json 经 gateway 可读（9 条）
1. `Kernel.assets.load_json("data/feature_flags.json", {})` 返回 Dictionary
2-9. 四个键均存在且为 false

### 用例 4：真 Kernel + 空 game_config 读 gateway（4 条）
`setup(Kernel, {})` 后 `is_enabled` 的 chat / rank / mail / achievement_online 全 false（game_config 故意为空，值只能来自 gateway）。

### 用例 5：gateway 优先于 game_config（1 条）
FakeAssets 返回 `{"chat_enabled": false}`、game_config 带 `{"chat_enabled": true}` → `is_enabled("chat") == false`（gateway 值压过 game_config）。

### 用例 6：回退 game_config（2 条）
FakeAssets 返回 `{}`（无键）、game_config 带 `{"chat_enabled": true}` → `is_enabled("chat") == true`（退回 `_flag`）；`mail` 两边都没有 → false。

## 自验思路（未运行，仅静态核对）

- JSON 有效性：用 node `JSON.parse` 解析 game.json 与 feature_flags.json 均 OK，结构/键值与任务书一致（已执行，非 Godot）。
- 缩进：新探针 `grep -P "^ +"` 无命中，全部 Tab；两个 JSON 2 空格。
- 兼容旧探针 `tests/_netA_social_probe.gd`：其 `StubKernel` 无 `assets` 成员 → `_kernel.get("assets")` 返回 null → gateway 返回 null → 走 `_flag` 原逻辑；开关全开用例（`network.*_enabled: true`）与顶层开关用例均不受影响，应照常通过。
- 兼容启动链：`HotUpdateService.check_and_download()` 在 `is_enabled()==false` 时直接返回 `{ok:true, skipped:true, reason:"disabled"}`（hot_update_service.gd:42-43），boot.gd:49-55 视为可用并继续登录；`cdn_base_url` 仅热更下载路径引用（grep 确认唯一消费方），清空无副作用。
- 环境核对：`user://content` 目录不存在（已查 `%APPDATA%/Godot/app_userdata/循环`），用例 3 必读主包 `res://Assets/Config/data/feature_flags.json`；导出 `include_filter="*.json"` 已覆盖新 JSON。
- 未运行验证：按硬约束没有启动 Godot/headless/编辑器，探针实际通过与否以主会话运行为准。
- 运行命令：`Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netA_flags_probe.tscn`

## 疑虑

1. **`tests/_hotupdate_probe.gd` 会因本批改动失败前置断言**（`:46 switch_on`、`:47 manifest_url_set`、`:55 service_enabled`）——它直接读真 game.json 并要求 `update.enabled=true` + `manifest_url` 非空。这是"一期带能力不执行"的预期结果；该探针不在 A6 独占清单内，我没有改它。若主会话要复跑热更 E2E，需临时改配置或改造该探针（例如自造测试 config 而不依赖产品 game.json）。
2. **二期热更翻开开关的时序**：`Kernel._ready()` 里 `social.setup` 先读 gateway 开关，`boot.gd` 里的 `check_and_download` 在其后；即热更安装新 `feature_flags.json` 后，**本次启动的开关不会刷新**（gateway.refresh() 会清 JSON 缓存，但 social 不会重新 setup）⇒ 热更的开关最早下次启动生效，除非二期在更新成功后重跑 `social.setup`。不影响 A6 验收（一期热更关闭），但二期启用前需定夺。
3. 探针用例 2 断言 `network.base_url` 非空是对"本批未动"的验收；若后续 B5 把 base_url 清空，该断言会失败（属 A6 时点断言，非长期回归）。
4. 新探针目录下尚无 `tests/_netA_flags_probe.gd.uid`，Godot 首次导入会自行生成（既有 .uid 均由引擎生成）。
5. 开关读取依赖 `AssetGateway.load_json` 的进程内缓存；若将来有代码在 install 热更后不清缓存就复用同一 gateway 对象，读到旧 flags——当前 `_assets.refresh()` 已清 `_json_cache`，风险仅存在于自造路径。
