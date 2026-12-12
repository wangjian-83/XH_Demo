extends Node
class_name ExportReport

var wasmFile: String
var packFile: String
var projectDir: String

var packFileRelative: String:
	get:
		if packFile.begins_with(projectDir + "/"):
			return packFile.substr(projectDir.length() + 1)
		return packFile
var wasmFileRelative: String:
	get:
		if wasmFile.begins_with(projectDir + "/"):
			return wasmFile.substr(projectDir.length() + 1)
		return wasmFile
