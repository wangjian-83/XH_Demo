class_name AdventureService
extends RefCounted

# 冒险模块服务 , 负责管理跑局快照和下一张待加载地图的路径 , 外部统一通过 AdventureMgr.Instance 调用 .
# 跑局快照脚本 .
const RUN_SNAPSHOT_SCRIPT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

# 待处理地图路径 .
var pendingMapPath := ""
# 跑局快照工具实例 .
var runSnapshot = RUN_SNAPSHOT_SCRIPT.new()
# 当前绑定的世界模拟对象 .
var worldSim = null


# 绑定世界模拟 .
func BindWorldSim(sim) -> void:
	worldSim = sim


# 解绑世界模拟 .
func UnbindWorldSim() -> void:
	worldSim = null


# 取当前世界已开启的制作能力列表 .
func CraftCapabilities() -> Array:
	if worldSim == null or not worldSim.has_method("CraftCapabilities"):
		return []
	return worldSim.CraftCapabilities()


# 判断某个制作能力是否已开启 .
func HasCraftCapability(capability: String) -> bool:
	return CraftCapabilities().has(capability.strip_edges())


# 向当前世界添加制作能力 .
func AddCraftCapability(capability: String) -> bool:
	if worldSim == null or not worldSim.has_method("AddCraftCapability"):
		return false
	return worldSim.AddCraftCapability(capability)


# 从当前世界移除制作能力 .
func RemoveCraftCapability(capability: String) -> bool:
	if worldSim == null or not worldSim.has_method("RemoveCraftCapability"):
		return false
	return worldSim.RemoveCraftCapability(capability)


# 清空当前世界的全部制作能力 .
func ClearCraftCapabilities() -> bool:
	if worldSim == null or not worldSim.has_method("ClearCraftCapabilities"):
		return false
	return worldSim.ClearCraftCapabilities()


# 是否存在属于当前账号的跑局快照 , 有则登录后直接回到上次场景 , 不进入角色选择页 .
func HasRunSnapshot() -> bool:
	if not runSnapshot.Exists():
		return false
	# 当前登录账号编号 .
	var _uid: int = Kernel.Account.AuthUid() if Kernel.Account != null else 0
	# 读取到的跑局快照 .
	var _snap: Dictionary = runSnapshot.Load()
	return not _snap.is_empty() and int(_snap.get("uid", 0)) == _uid


# 进世界前把这张图写进来 .
func SetPendingMapPath(path: String) -> void:
	pendingMapPath = path


# 取待处理地图路径 .
func TakePendingMapPath() -> String:
	# 取出的地图路径 .
	var _path := pendingMapPath
	pendingMapPath = ""
	return _path
