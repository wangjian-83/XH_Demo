class_name ClockModelDefine
extends RefCounted

# 世界时钟模型常量：一圈 24 个游戏小时，白天从 dayStartHour 起（默认 05:00）。
# 白天/夜晚各多少现实分钟、天亮/天黑各从几点开始渐变，都由随机地图面板设定，
# 存进地图 JSON 的 clock 段，面板没给值时用这里的默认值。
# 一个游戏小时 = (白天+夜晚) ÷ 24 现实秒；入夜的钟点按昼夜比例落在刻度上，
# 默认 4 分 / 2 分 → 每小时 15 秒，05:00–21:00 白天，21:00–05:00 夜晚。
# 画面变暗从 duskStartHour（默认 18:00）起渐变到入夜点，变亮从 dawnStartHour（默认 03:30）起渐变到白天起点。

const DEFAULT_DAY_MINUTES := 4.0
# 夜晚默认现实分钟 .
const DEFAULT_NIGHT_MINUTES := 2.0
# 一天的游戏小时数 .
const HOURS_PER_DAY := 24.0
# 白天起点默认钟点，昼夜比例只挪动入夜的那个点。
const DAY_HOUR := 5.0
# 黄昏渐暗起点默认钟点：从这里起逐渐变暗，到入夜点全暗。
const DUSK_START_HOUR := 18.0
# 黎明渐亮起点默认钟点：从这里起逐渐变亮，到白天起点全亮。
const DAWN_START_HOUR := 3.5
# 昼夜比例极端、两个渐变起点落错相位时退回用的过渡小时数；不足 1 小时就跟着缩。
const FALLBACK_TRANSITION_HOURS := 1.0
