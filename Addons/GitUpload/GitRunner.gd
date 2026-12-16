@tool
extends RefCounted

# git 可执行文件的常见安装路径, 依次探测
const GIT_CANDIDATES := [
	"C:/Program Files/Git/cmd/git.exe",
	"C:/Program Files/Git/bin/git.exe",
	"C:/Program Files (x86)/Git/cmd/git.exe",
]

# 缓存找到的 git 路径, 空字符串表示尚未找到
var gitPath := ""


# 依次执行暂存, 检查, 提交和推送, 返回每步的执行结果
func Run(projectRoot: String, message: String) -> Dictionary:
	# 收集 git 命令的输出, 失败时展示给用户
	var _lines: Array[String] = []
	# 先解析本机可用的 git 可执行文件
	var _git := ResolveGit()
	if _git.is_empty():
		return {"ok": false, "step": "git", "output": "找不到 git 可执行文件，请确认 Git 已安装并加入 PATH。", "committed": false}
	# 暂存项目的全部改动
	var _code := Exec(_git, BuildAddArgs(projectRoot), _lines)
	if _code != 0:
		return Failure("add", _lines)
	_code = Exec(_git, BuildStagedCheckArgs(projectRoot), _lines)
	# 记录本次是否产生了新的提交
	var _committed := false
	if _code == 1:
		_code = Exec(_git, BuildCommitArgs(projectRoot, message), _lines)
		if _code != 0:
			return Failure("commit", _lines)
		_committed = true
	# 检查暂存区出错时直接返回失败
	elif _code != 0:
		return Failure("check", _lines)
	_code = Exec(_git, BuildPushArgs(projectRoot), _lines)
	if _code != 0:
		return Failure("push", _lines)
	return {"ok": true, "step": "push", "output": Join(_lines), "committed": _committed}


# 构造 git add 的参数, 暂存全部改动
static func BuildAddArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "add", "-A"])


# 构造检查暂存区是否有改动的参数
static func BuildStagedCheckArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "diff", "--cached", "--quiet"])


# 构造带提交说明的 git commit 参数
static func BuildCommitArgs(projectRoot: String, message: String) -> PackedStringArray:
	return PackedStringArray(["-C", projectRoot, "commit", "-m", message])


# 构造 git push 参数, 并限制低速连接的超时时间
static func BuildPushArgs(projectRoot: String) -> PackedStringArray:
	return PackedStringArray([
		"-C", projectRoot,
		"-c", "http.lowSpeedLimit=1000",
		"-c", "http.lowSpeedTime=60",
		"push",
	])


# 查找可用的 git, 先查 PATH, 再查常见安装路径
func ResolveGit() -> String:
	if not gitPath.is_empty():
		return gitPath
	if Probe("git"):
		gitPath = "git"
		return gitPath
	# 逐个检查候选的 git 安装路径
	for _candidate in GIT_CANDIDATES:
		# 读取候选路径并确认文件存在且能正常执行
		var _path := str(_candidate)
		if FileAccess.file_exists(_path) and Probe(_path):
			gitPath = _path
			return gitPath
	return ""


# 执行 git --version 验证该程序是否可用
func Probe(git: String) -> bool:
	# 接收命令的标准输出
	var _out: Array = []
	return OS.execute(git, PackedStringArray(["--version"]), _out, true) == 0


# 执行 git 命令并收集输出, 返回退出码
func Exec(git: String, args: PackedStringArray, lines: Array[String]) -> int:
	# 接收命令的标准输出
	var _out: Array = []
	# 执行命令并记录退出码
	var _code := OS.execute(git, args, _out, true)
	lines.append("$ git " + " ".join(args))
	# 把命令输出逐行加入结果
	for _line in _out:
		lines.append(str(_line))
	return _code


# 构造带失败步骤和输出的结果字典
func Failure(step: String, lines: Array[String]) -> Dictionary:
	return {"ok": false, "step": step, "output": Join(lines), "committed": false}


# 用换行符拼接输出行
func Join(lines: Array[String]) -> String:
	return "\n".join(PackedStringArray(lines))
