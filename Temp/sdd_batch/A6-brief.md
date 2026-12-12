# 任务书 A6：热更开关挪位 + 一期带能力不执行

## 定位
项目 Godot 4.5 客户端。两件事：
1. 二期功能开关（chat/rank/mail/achievement_online）现在写在 game.json 的 network 节点，而 game.json 走 ConfigDB 直读 res://、**不能热更**。要把开关挪进 AssetGateway 覆盖的 data JSON，将来二期启用热更后能热更翻开。
2. 热更定案：一期包里带热更能力，但**开关关着、不实际下载**，且清掉测试用 localhost 地址。

## 你独占的文件
- `Assets/Scripts/Net/social_service.gd`
- 新建 `Assets/Config/data/feature_flags.json`
- `Assets/Config/game.json`
- 新探针 `tests/_netA_flags_probe.gd` + `.tscn`

## 先读懂现状
- social_service.gd：setup(kernel,game_config) 用 `_flag(game_config,key)` 读 4 个开关（顶层或 network 节点）。`_kernel` 已存。
- AssetGateway 公开方法 `load_json(rel: String, fallback: Variant=null) -> Variant`，BUNDLED_ROOTS 把 `data/` 映射到 `res://Assets/Config/data/`，远程 user://content 优先。所以 `Kernel.assets.load_json("data/feature_flags.json", {})` 读到的是可热更的开关。
- game.json 现状：顶层 cdn_base_url="http://127.0.0.1:8792"；update{enabled:true, manifest_url:"http://127.0.0.1:8792/manifest.json", channel:"dev"}；network 节点含 4 个 *_enabled:false。

## 精确规格
1. 新建 `Assets/Config/data/feature_flags.json`：
```json
{
  "chat_enabled": false,
  "rank_enabled": false,
  "mail_enabled": false,
  "achievement_online": false
}
```
2. social_service.gd setup：开关优先读 gateway，读不到再退回 game_config（向后兼容）。加helper：
```gdscript
func _gateway_flag(key: String) -> Variant:
	if _kernel == null:
		return null
	var assets: Variant = _kernel.get("assets")
	if assets == null or not (assets as Object).has_method("load_json"):
		return null
	var flags: Variant = (assets as Object).call("load_json", "data/feature_flags.json", {})
	if flags is Dictionary and (flags as Dictionary).has(key):
		return (flags as Dictionary)[key]
	return null
```
setup 里每个开关改成：
```gdscript
_chat_enabled = _resolve_flag(game_config, "chat_enabled")
```
加：
```gdscript
func _resolve_flag(game_config: Dictionary, key: String) -> bool:
	var gw: Variant = _gateway_flag(key)
	if gw != null:
		return bool(gw)
	return _flag(game_config, key)
```
保留现有 `_flag` 不动（作 fallback）。is_enabled/channel_id_for/8 接口都不改。
3. game.json：
   - 从 network 节点**删除** chat_enabled/rank_enabled/mail_enabled/achievement_online 四行（已挪到 feature_flags.json）。
   - update.enabled 改 **false**；update.manifest_url 改 **""**；顶层 cdn_base_url 改 **""**。update.required 保持 false，channel 保持 "dev"。
   - **不要动** network.base_url（上线正式地址由主会话/用户后续定，B5 范围）。platform/boot/debug 节点不动。

## 验收探针（写好不跑）
仿 `tests/_netC_account_probe.gd`。用真 Kernel（有 assets/config）。
断言至少：
1. game.json 的 update.enabled==false、manifest_url==""、顶层 cdn_base_url==""（Kernel.config.config() 读）。
2. network 节点不再含 4 个 *_enabled 键。
3. feature_flags.json 经 Kernel.assets.load_json("data/feature_flags.json",{}) 读到，4 键全 false。
4. social_service.setup(Kernel, {})（game_config 故意空）→ is_enabled("chat")==false（来自 gateway）。
5. fallback：构造一个 fake kernel.assets.load_json 返回 {}（无键），game_config 带 chat_enabled:true → setup 后 is_enabled("chat")==true（退回 game_config）。可用 FakeKernel/FakeAssets 桩。
探针 .tscn 仿现有。结尾 print RESULT，quit。

## 硬约束（违反即返工）
- 禁 git；禁跑 Godot/headless/编辑器；探针写好不跑。
- 只改你独占文件。禁碰 kernel/const_define/topics/boot/modules/catalog/asset_gateway 及其它路文件。
- 不擅自加功能。GDScript Tab 缩进，JSON 用 2 空格与现有一致。不再派子 agent。

## 报告契约
完整报告写 `Temp/sdd_batch/A6-report.md`。最终消息只回：状态 + 一句话摘要 + 疑虑。