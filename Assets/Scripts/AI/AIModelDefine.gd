class_name AIModelDefine
extends RefCounted

# AI 图定义协议常量：配置根目录与默认行为树 ID。

const ROOT_REL := "ai"
# 缺省行为树 id .
const DEFAULT_TREE := "enemyMelee"

# 生活动作缺省时长单源（秒，[min,max] 区间，动作没写 duration 时用到即抽值）：
# 怪执行器（monster_brain）与 NPC 执行器（npc_brain）都从这张表取，别处不许再写字面量。
const LIFE_DURATIONS := {
	"sit": Vector2(3.0, 8.0),
	"sleep": Vector2(30.0, 60.0),
	"work": Vector2(4.0, 10.0),
	"eat": Vector2(3.0, 6.0),
	"useObject": Vector2(3.0, 6.0),
}
