# B2 报告：网络状态玩家提示逻辑

## 状态

完成（代码+探针已写好，未运行——按任务书约束，探针由主会话统一跑）。

## 交付文件（全部新建，未触碰任何其它文件）

| 文件 | 内容 |
|---|---|
| `Assets/Scripts/Net/network_notifier.gd` | `class_name NetworkNotifier extends Node`，与任务书给的代码逐字一致，Tab 缩进 |
| `tests/_netA_notifier_probe.gd` | 真 EventBus 实例 + FakeKernel + ToastSink 收集 UI_TOAST 的验收探针 |
| `tests/_netA_notifier_probe.tscn` | 仿 `_netC_account_probe.tscn` / `_hotupdate_probe.tscn` 格式，Node 根挂脚本 |

## 实现口径（与规格逐条对应）

- `setup(kernel)` 订阅 `Topics.NETWORK_STATE` / `Topics.NETWORK_ERROR`（priority 0、非 once、owner=self，节点释放后由 EventBus 自动清理）。
- 状态去重：`_last_state`，同状态不重复提示。
- 文案与 kind：`offline` → `{"text":"网络断开，正在重连","kind":"warn"}`；`online` → `{"text":"网络已恢复","kind":"info"}`；`authed` → 静默。
- 错误：`too_large` / `no_save` / `rev_conflict` 三类跳过；其余统一 `{"text":"网络异常，正在重试","kind":"warn"}`，不把原始 `error` 码透给玩家。
- 非 Dictionary payload 直接 return（防御外部乱派发）。
- 仅 `dispatch(Topics.UI_TOAST, ...)`，不做任何 UI/tscn；未改 kernel.gd / topics.gd / const_define.gd / boot.gd / modules.json / module_catalog.gd；未做任何 git 操作；未运行 Godot；未派子 agent。

## 探针断言清单（`tests/_netA_notifier_probe.gd`，共 15 条）

状态流（单个 notifier 实例，顺序依赖去重语义）：
1. dispatch `NETWORK_STATE {state:"offline"}` → UI_TOAST 恰好 1 条，text=`网络断开，正在重连`，kind=`warn`（2 断言 + 1 计数断言）。
2. 再 dispatch 同 `offline` → 仍只有 1 条（去重）。
3. dispatch `{state:"online"}` → 第 2 条，text=`网络已恢复`，kind=`info`。
4. dispatch `{state:"authed"}` → 不新增 toast（仍 2 条）。

错误流（另起 notifier 实例）：
5. dispatch `NETWORK_ERROR {op:"get_save", error:"timeout", code:0}` → 1 条 warn，text=`网络异常，正在重试`，且 text 不含 `timeout`（不暴露原始码）。
6. dispatch `{error:"too_large"}` → 仍 1 条（跳过）。
7. dispatch `{error:"no_save"}` → 仍 1 条（跳过；规格点名跳过，补断言）。
8. dispatch `{error:"rev_conflict"}` → 仍 1 条（跳过）。

结尾 `print("[NETA_NOTIFIER] RESULT pass=%d fail=%d")` + `get_tree().quit(0 if _fail == 0 else 1)`。
运行命令：`Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netA_notifier_probe.tscn`

## 装配接口（留给主会话）

kernel.gd 里按现有底座服务样板接即可（本 agent 未改 kernel.gd）：

```gdscript
var notifier := NetworkNotifier.new()
notifier.name = "NetworkNotifier"
add_child(notifier)
notifier.setup(self)
```

`NetworkNotifier` 是全局 class_name，kernel 可直接 new；订阅的 owner 传的是 notifier 自身，kernel teardown 清 EventBus 时或 notifier 释放后订阅自动失效。

## 自检说明与疑虑

- 未运行 Godot，语法为人工审查：探针参照 `_netC_account_probe.gd` 的可编译写法（`Object`/Variant 动态调用、inner class FakeKernel extends Node、`_check` 计数、RESULT+quit）。EventBus 用真实类 `EventBus.new()`（全局 class_name），未用桩。
- 探针只覆盖规格点名的断言（逐条命中），未额外扩测（如 NETWORK_ERROR 非 Dictionary、setup 前派发等），避免超出任务书。
- `.uid` 文件未生成（没跑 Godot），首次打开/导入时引擎会自建，对 preload/tscn 加载无影响。
- 依赖现状已核对：`topics.gd` 三个常量都存在；`net_service.gd` 的派发形状正是 `{"state":...}` / `{"op","error","code"}`，与本消费者匹配。
- 已知边界（非本任务范围）：`authed` 转回 `offline` 会再提示一次"网络断开"（符合"状态变化才提示"口径）；重连成功若直接回 `authed`（如已登录）不会出"网络已恢复"（因为 authed 静默）——如果用户希望"恢复"在 authed 也提示，需要改任务书口径，我未擅自加。
