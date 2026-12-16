class_name ClockModelDefine
extends RefCounted

# 世界时钟模型常量：一圈 24 个游戏小时，白天从 05:00 起。
# 白天/夜晚各多少现实分钟由随机地图面板设定，存进地图 JSON，面板没给值时用这里的默认值。
# 一个游戏小时 = (白天+夜晚) ÷ 24 现实秒；入夜的钟点按昼夜比例落在刻度上，
# 默认 4 分 / 2 分 → 每小时 15 秒，05:00–21:00 白天，21:00–05:00 夜晚。

const DEFAULT_DAY_MINUTES := 4.0
# 夜晚默认现实分钟 .
const DEFAULT_NIGHT_MINUTES := 2.0
# 一天的游戏小时数 .
const HOURS_PER_DAY := 24.0
# 白天起点固定在这个钟点，昼夜比例只挪动入夜的那个点。
const DAY_HOUR := 5.0
# 入夜前，天亮前各过渡这么多个游戏小时；白天或夜晚本身不足 1 小时就跟着缩，保证不重叠。
const TRANSITION_HOURS := 1.0
