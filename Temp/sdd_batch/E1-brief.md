# 任务书 E1：权威插座 + 状态命令协议 + 本地/远程开关（纯新增，零行为改动）

## 目标
为"二期把计算搬服务器、本地只渲染"打底座：定义统一"状态+命令+事件"协议与权威插座，本地/远程两个可换执行块，数据驱动开关（默认 local，可热更翻）。本轮只立形状，不接视图、不搬逻辑（视图接线=E2/E4）。

## 你独占的文件（全新建 + 一个 data 开关）
- `Assets/Scripts/Core/authority/authority_model_define.gd`
- `Assets/Scripts/Core/authority/world_authority.gd`（接口基类）
- `Assets/Scripts/Core/authority/local_world_authority.gd`
- `Assets/Scripts/Core/authority/remote_world_authority.gd`
- `Assets/Config/data/feature_flags.json`（追加两个键，保留现有四键）
- 新探针 `tests/_netE_authority_probe.gd` + `.tscn`
禁碰：world_view/battle_service/kernel/const_define/topics/boot/modules/catalog/save_store/net/social/fog/clock（B4 正在改 world_view/fog/clock，绝不碰）。

## 规格
authority_model_define.gd：
```
const AUTH_LOCAL := "local"
const AUTH_REMOTE := "remote"
## 命令 kinds（视图→权威）：move/interact/use_skill/tick/...
const CMD_MOVE := "move" ...（列基础几个）
## 事件 kinds（权威→视图）：state_changed/object_added/object_removed/...
## 状态键：hero/objects/clock/fog/...
```
world_authority.gd（RefCounted，scene-free）：
```
signal events_out(events: Array)
signal state_changed(state: Dictionary)
func apply_command(cmd: Dictionary) -> Dictionary: return {"ok":false,"error":"not_implemented"}
func get_state() -> Dictionary: return {}
func tick(dt: float) -> Array: return []
func authority_mode() -> String: return AuthorityModel.AUTH_LOCAL
```
local_world_authority.gd / remote_world_authority.gd：extends 基类；本轮均继承 not_implemented（形状），remote 注释标明将来走 net.request/A2 与 WsTransport/A3。保留同名信号。
开关：feature_flags.json 追加 `"world_authority":"local","battle_authority":"local"`。加一个读取 helper（可放 authority_model_define 静态 func `mode_from_flags(flags:Dictionary,key:String)->String`，缺省 local）。

## 验收探针（写好不跑）
- 基类/两执行块 apply_command/get_state/tick 返回 not_implemented/空；authority_mode 正确。
- mode_from_flags：有键读键、无键默认 local、非法值回 local。
- feature_flags.json 经 gateway 或直接 JSON 读含两新键且为 local，旧四键仍在。
- 信号形状可用（FakeAuthority override 发 events_out/state_changed，订阅收到）。
结尾 RESULT+quit。

## 硬约束
禁 git；禁跑 Godot/headless/编辑器；只改独占文件；不接视图不搬逻辑；Tab 缩进；不派子 agent。

## 报告
写 `Temp/sdd_batch/E1-report.md`。最终消息只回状态+一句话+疑虑。