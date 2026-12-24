extends "res://Assets/Scripts/Adventure/GridBrain.gd"

# NPC 侧世界适配：继承统一网格执行器, 世界门面是 NpcWorld, 单位状态存各自的单位字典.
# NPC 独有的感知/对话/社交/进屋/遮挡等能力都在统一执行器里按门面回调是否注入自然启用.
