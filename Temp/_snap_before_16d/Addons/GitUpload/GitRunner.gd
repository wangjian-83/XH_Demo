@tool
extends RefCounted

const GIT_CANDIDATES := [
	"C:/Program Files/Git/cmd/git.exe",
	"C:/Program Files/Git/bin/git.exe",
	"C:/Program Files (x86)/Git/cmd/git.exe",
]

var gitPath := ""


func Run(projectRoot: String, message: String) -> Dictionary:
	var _lines: Array[String] = []
	var _git := ResolveGit()
	if _git.is_empty():
		return {"ok": false, "step": "git", "output": "找不到 git 可执行文件，请确认 Git 已安装并加入 PATH。", "committed": false}
	var _code := Exec(_git, BuildAddArgs(projectRoot), _lines)
	if _code != 0:
		return Failure("add", _lines)
	_code = Exec(_git, BuildStagedCheckArgs(projectRoot), _lines)
	var _committed := false
	if _code == 1:
		_code = Exec(_git, BuildCommitArgs(projectRoot, message), _lines)
		if _code != 0:
			return Failure("commit", _lines)
		_committed = true
	elif _code != 0:
		return Failure("check", _lines)
	_code = Exec(_git, BuildPushArgs(projectRoot), _lines)
	if _code != 0:
		return Failure("push", _lines)
	return {"ok": true, "step": "push", "output": Join(_lines), "committed": _committed}


static func BuildAddArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "add", "-A"])


static func BuildStagedCheckArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "diff", "--cached", "--quiet"])


static func BuildCommitArgs(projectRoot: String, message: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "commit", "-m", message])


static func BuildPushArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray([
		"-C", projectRoot,
		"-c", "http.lowSpeedLimit=1000",
		"-c", "http.lowSpeedTime=60",
		"push",
	])


func ResolveGit() -> String:
	if not gitPath.is_empty():
		return gitPath
	if Probe("git"):
		gitPath = "git"
		return gitPath
	for _candidate in GIT_CANDIDATES:
		var _path := str(_candidate)
		if FileAccess.file_exists(_path) and Probe(_path):
			gitPath = _path
			return gitPath
	return ""


func Probe(git: String) -> bool:
	var _out: Array = []
	return OS.execute(git, PackedStringArray(["--version"]), _out, true) == 0


func Exec(git: String, args: PackedStringArray, lines: Array[String]) -> int:
	var _out: Array = []
	var _code := OS.execute(git, args, _out, true)
	lines.append("$ git " + " ".join(args))
	for _line in _out:
		lines.append(str(_line))
	return _code


func Failure(step: String, lines: Array[String]) -> Dictionary:
	return {"ok": false, "step": step, "output": Join(lines), "committed": false}


func Join(lines: Array[String]) -> String:
	return "\n".join(PackedStringArray(lines))
