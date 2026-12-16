extends RefCounted
class_name ExportConfig

# Godot 插件在抖音开发者后台的提供方 ID
const GODOT_PLUGIN_ID = "tte22494997d29862c12"
# Godot 插件版本号 写入 game.json 的 GodotPlugin 段
const GODOT_PLUGIN_VERSION = "1.0.0"

# 抖音小游戏 appId 来自导出预设的 douyin app id 选项
var appId: String = ""

# 是否开启 brotli 压缩主包
var brotliOn: bool = false
# brotli 压缩策略 0 自动 1 快速 2 最小体积
var brotliPolicy: ExportHelper.BrotliPolicy = 0 # 0: Auto, 1: Fast, 2: Size
# 画布尺寸适配策略 0 不调整 1 跟随项目 2 自适应
var canvasResizePolicy: int = 0
# 是否把主包放进分包 对应 game.json 的 subpackages
var subpackageOn: bool = false
# 分包名称与根目录配置 默认 name 和 root 都是 godot
var subpackageInfo := {
	"name": "godot",
	"root": "godot"
}
# 抖音开发者工具可执行文件路径 当前仅保留字段
var ideExe: String = ""
# 是否保留导出目录里已有的自定义 game.js
var customGameJs: bool = false
# 是否下载并内嵌 godot.launcher.js 启动器
var embedGodotPlugin: bool = false
# 是否开启 iOS 高性能模式 Plus 写入 game.json
var enableIosHpp: bool = false
# 导出模板名称 为空时使用默认 web 模板
var exportTemplate : String = ""

# 远程配置接口使用的 debugId 用于灰度调试
var settingsDebugId = "0"
# 屏幕方向 0 竖屏 1 横屏
var deviceOrientation = 0 # 0: portrait, 1: landscape
# 是否导出调试版本 决定 urlCheck 等开关
var debugOn: bool = true
# 调试版本是否开启远程调试器
var remoteDebuggerOn: bool = false
# 远程调试器地址 默认取编辑器设置的 ws 地址
var remoteDebuggerUrl: String = ""

# 是否强制使用抖音音频上下文 传给 godot.config.js
var forceTtAudioContext: bool = true

# 传给 game.json 的 Godot 插件信息 包含 provider 与 version
var godotPluginInfo: GodotPluginInfo = GodotPluginInfo.new(GODOT_PLUGIN_ID, GODOT_PLUGIN_VERSION)

# 写入 game.json 的抖音 Godot 插件信息 .
class GodotPluginInfo:
	# 插件提供方 ID 对应 game.json 的 plugins.GodotPlugin.provider
	var providerId: String
	# 插件版本号 对应 game.json 的 plugins.GodotPlugin.version
	var version: String
	# 用 ID 与版本号构造插件信息对象
	func _init(id: String, ver: String) -> void:
		providerId = id;
		version = ver
