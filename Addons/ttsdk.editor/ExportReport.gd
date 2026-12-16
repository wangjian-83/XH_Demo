extends Node
class_name ExportReport

# 导出的 wasm 文件完整路径
var wasmFile: String
# 导出的主包文件完整路径
var packFile: String
# 本次导出的项目根目录
var projectDir: String

# 属性 返回主包相对项目根目录的路径
var packFileRelative: String:
	get:
		if packFile.begins_with(projectDir + "/"):
			return packFile.substr(projectDir.length() + 1)
		return packFile
# 属性 返回 wasm 相对项目根目录的路径
var wasmFileRelative: String:
	get:
		if wasmFile.begins_with(projectDir + "/"):
			return wasmFile.substr(projectDir.length() + 1)
		return wasmFile
