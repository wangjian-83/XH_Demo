# 任务书 B2：网络状态玩家提示逻辑

## 定位
项目 Godot 4.5 客户端。NETWORK_STATE/NETWORK_ERROR 两个事件现在只有派发、零订阅，掉线只表现为存档静默重试，玩家看不到。本任务加一个订阅者，把网络状态/错误翻译成玩家提示，走 UI_TOAST 事件。**提示界面 tscn 由用户做（D3），你只发事件，不做任何 UI。**

## 你独占的文件（全是新建）
- `Assets/Scripts/Net/network_notifier.gd`
- 新探针 `tests/_netA_notifier_probe.gd` + `.tscn`

## 精确规格
network_notifier.gd：
```gdscript
class_name NetworkNotifier
extends Node

## 网络状态玩家提示（总纲 B2）：订阅 NETWORK_STATE/NETWORK_ERROR → UI_TOAST。
## 提示界面 tscn 由用户做（D3），本服务只发事件。装配由主会话在 kernel.gd 接。
## UI_TOAST payload 约定：{text:String, kind:"info"|"warn"|"error"}。
var _kernel: Node = null
var _last_state := ""


func setup(kernel: Node) -> void:
	_kernel = kernel
	kernel.events.subscribe(Topics.NETWORK_STATE, _on_state, 0, false, self)
	kernel.events.subscribe(Topics.NETWORK_ERROR, _on_error, 0, false, self)


func _on_state(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var state := str((payload as Dictionary).get("state", ""))
	if state == _last_state:
		return
	_last_state = state
	match state:
		"offline":
			_toast("网络断开，正在重连", "warn")
		"online":
			_toast("网络已恢复", "info")
		"authed":
			pass


func _on_error(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var error := str((payload as Dictionary).get("error", ""))
	if error == "too_large" or error == "no_save" or error == "rev_conflict":
		return  # too_large 由存档侧专管；no_save/rev_conflict 是协议正常分支
	_toast("网络异常，正在重试", "warn")


func _toast(text: String, kind: String) -> void:
	if _kernel == null or _kernel.events == null:
		return
	_kernel.events.dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})
```
要点：
- 状态去重（_last_state），同一状态不重复提示。
- 错误提示文案不暴露原始 error 码给玩家（统一"网络异常，正在重试"），但 too_large/no_save/rev_conflict 跳过。
- 不改 kernel.gd（装配主会话做）。不改 topics.gd（UI_TOAST/NETWORK_STATE/NETWORK_ERROR 都已存在）。

## 验收探针（写好不跑）
仿 `tests/_netC_account_probe.gd`。FakeKernel extends Node，events 用一个真 EventBus 实例（preload EventBusScript.new()）或带 subscribe/dispatch 的桩。订阅 UI_TOAST 收集 payload。
断言至少：
1. setup 后 dispatch NETWORK_STATE {state:"offline"} → 收到 UI_TOAST {text:"网络断开，正在重连",kind:"warn"}。
2. 再 dispatch 同 offline → 不重复（去重）。
3. dispatch {state:"online"} → 收到"网络已恢复" info。
4. dispatch {state:"authed"} → 无 toast。
5. dispatch NETWORK_ERROR {error:"timeout"} → 收到 warn"网络异常，正在重试"。
6. dispatch NETWORK_ERROR {error:"too_large"} → 无 toast（跳过）。
7. dispatch NETWORK_ERROR {error:"rev_conflict"} → 无 toast。
探针 .tscn 仿现有。结尾 print RESULT，quit。

## 硬约束（违反即返工）
- 禁 git；禁跑 Godot/headless/编辑器；探针写好不跑。
- 只改你独占文件。禁碰 kernel/const_define/topics/boot/modules/catalog 及其它路文件。
- 不擅自加功能、不做任何 tscn/UI。GDScript Tab 缩进。不再派子 agent。

## 报告契约
完整报告写 `Temp/sdd_batch/B2-report.md`。最终消息只回：状态 + 一句话摘要 + 疑虑。