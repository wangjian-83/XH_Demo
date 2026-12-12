# 你是 XunHuanGD（Godot 4.5.2，GDScript，中文注释）的实现子会话

- 会话 ID: `5f052c2d-9f67-55d9-a927-9ce5fa29f208`
- 工作区: XunHuanGD (E:\GodotProject\WebGameGD\XunHuanGD)
- 创建: 2026-11-14 19:30:07 | 最后活动: 2026-11-14 19:39:55
- 模型: `byok:qoder-custom-b7017de6-e2b5-4c76-a97b-e409a654392a/zcode%2FGLM-5.3-Flash`（国际版原值，未改动）
- 消息数: 1 | 状态: 已归档

---

## [1] 🧑 用户 · 2026-11-14 19:30:07

你是 XunHuanGD（Godot 4.5.2，GDScript，中文注释）的实现子会话。直接开工，不建新会话，不 git 提交。只允许改这些文件，其它一律不碰：
- Assets/Scripts/Adventure/monster_brain.gd
- Assets/Scripts/Adventure/monster_world.gd
- Assets/Scripts/Adventure/world_view.gd
- tests/_monster_brain_probe.gd
- tests/_npc_daily_probe.gd
（ai_service 的动作白名单已由主管加好，不要改 ai_service/ai_logic/panel/grid_battle。）

先读 docs/AI节点总表.md、monster_brain.gd 的 goto/flee/follow/迈步模型、world_view 的 NPC 执行器与 _on_dialogue_started。

任务：地面执行器补齐这些生活动作（怪与 NPC 共用同一套逻辑；每个动作至少一条探针）：
1) patrol_route 多点巡逻：props {points: [[x,y],...], wait:[min,max], speed}。按点列循环走，每到一个点按 wait 歇一下；路不通重试不崩。
2) guard_point 驻点：props {x,y, alert: number, speed}。走到点位站住；主角进 alert 半径时转向主角（只转向，不自动开战）。
3) face：props {target:"actor"| "point", x,y}。转向主角或指定点，站住。
4) sit / sleep / work / eat / use_object：props {x?,y?, duration:[min,max], speed}。给了坐标就走到位，然后站住计时；时间到后继续下一个周期（同一状态重复）。没有动画表现，只做逻辑占位。
5) talk：props {dist: number=2}。主角在 dist 内时发 Topics.NPC_TALK_REQUESTED，payload 形状照 interaction_service 现有用法（先 grep 确认）；否则转向主角。仅对 NPC 执行器生效；怪没有对话对象就站住。
6) random ctx：每次进入新状态在 brain 里摇一次 ctx.roll（0–1），同一状态内不变；random_chance 条件由另一个会话加进 AILogic，你只负责喂值。

约束：复用现有 _npc_walk_to/_valid_path/迈步/落账；中文注释；无死代码；不破坏现有 goto/flee/follow/wander/chase。

验证（真跑，报数字）：
Godot_v4.5.2 console --headless --path . --script res://tests/_monster_brain_probe.gd
Godot_v4.5.2 console --headless --path . res://tests/_npc_daily_probe.tscn

完成后报告 file:line、每个动作实现、探针 pass/fail、未完成项。不要编造。

