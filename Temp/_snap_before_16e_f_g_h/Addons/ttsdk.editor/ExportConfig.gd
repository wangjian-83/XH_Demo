extends RefCounted
class_name ExportConfig

const GODOT_PLUGIN_ID = "tte22494997d29862c12"
const GODOT_PLUGIN_VERSION = "1.0.0"

var appId: String = ""

var brotliOn: bool = false
var brotliPolicy: ExportHelper.BrotliPolicy = 0 # 0: Auto, 1: Fast, 2: Size
var canvasResizePolicy: int = 0
var subpackageOn: bool = false
var subpackageInfo := {
	"name": "godot",
	"root": "godot"
}
var ideExe: String = ""
var customGameJs: bool = false
var embedGodotPlugin: bool = false
var enableIosHpp: bool = false
var exportTemplate : String = ""

var settingsDebugId = "0"
var deviceOrientation = 0 # 0: portrait, 1: landscape
var debugOn: bool = true
var remoteDebuggerOn: bool = false
var remoteDebuggerUrl: String = ""

var forceTtAudioContext: bool = true

var godotPluginInfo: GodotPluginInfo = GodotPluginInfo.new(GODOT_PLUGIN_ID, GODOT_PLUGIN_VERSION)

class GodotPluginInfo:
	var providerId: String
	var version: String
	func _init(id: String, ver: String) -> void:
		providerId = id;
		version = ver
