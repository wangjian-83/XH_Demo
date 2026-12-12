class_name AdventureService
extends RefCounted

# 冒险模块服务,跑局快照与下一张地图的中转收在这里，调用点只认 AdventureMgr.Instance .
# 常量: runsnapshotscript .
const RUN_SNAPSHOT_SCRIPT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

# 待处理地图路径 .
var pendingMapPath := ""
# runsnapshot .
var runSnapshot = RUN_SNAPSHOT_SCRIPT.new()
# 世界模拟 .
var worldSim = null


# 绑定世界模拟 .
func BindWorldSim(sim) -> void:
	worldSim = sim


# 解绑世界模拟 .
func UnbindWorldSim() -> void:
	worldSim = null


# 制造能力 .
func CraftCapabilities() -> Array:
	if worldSim == null or not worldSim.has_method("CraftCapabilities"):
		return []
	return worldSim.CraftCapabilities()


# has制造能力 .
func HasCraftCapability(capability: String) -> bool:
	return CraftCapabilities().has(capability.strip_edges())


# add制造能力 .
func AddCraftCapability(capability: String) -> bool:
	if worldSim == null or not worldSim.has_method("AddCraftCapability"):
		return false
	return worldSim.AddCraftCapability(capability)


# remove制造能力 .
func RemoveCraftCapability(capability: String) -> bool:
	if worldSim == null or not worldSim.has_method("RemoveCraftCapability"):
		return false
	return worldSim.RemoveCraftCapability(capability)


# clear制造能力 .
func ClearCraftCapabilities() -> bool:
	if worldSim == null or not worldSim.has_method("ClearCraftCapabilities"):
		return false
	return worldSim.ClearCraftCapabilities()


# 是否存在可恢复的跑局快照,有则登录后直接回上次场景，不进选择页 .
func HasRunSnapshot() -> bool:
	if not runSnapshot.Exists():
		return false
	var _uid: int = Kernel.Account.AuthUid() if Kernel.Account != null else 0
	var _snap: Dictionary = runSnapshot.Load()
	return not _snap.is_empty() and int(_snap.get("uid", 0)) == _uid


# 进世界前把这张图写进来 .
func SetPendingMapPath(path: String) -> void:
	pendingMapPath = path


# 取待处理地图路径 .
func TakePendingMapPath() -> String:
	var _path := pendingMapPath
	pendingMapPath = ""
	return _path
