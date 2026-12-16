# 场景路由 , 统一切场景与带参跳转 .
class_name SceneRouter
extends Node

# 场景切换完成 .
signal SceneChanged(path: String)
# 场景切换失败 .
signal SceneChangeFailed(path: String, error: String)

# 当前场景路径 .
var CurrentPath := ""
# 下一次切场景要带的参数 .
var NextPayload: Dictionary = {}


# 切换场景并带上跳转参数 .
func ChangeScene(path: String, payload: Dictionary = {}) -> bool:
	if not ResourceLoader.exists(path):
		push_error("场景不存在: " + path)
		SceneChangeFailed.emit(path, "missing")
		return false
	NextPayload = payload
	# 切场景返回码 .
	var _err := get_tree().change_scene_to_file(path)
	if _err != OK:
		push_error("切换场景失败: %s (%d)" % [path, _err])
		SceneChangeFailed.emit(path, str(_err))
		return false
	CurrentPath = path
	await get_tree().process_frame
	SceneChanged.emit(path)
	return true


# 用已打包场景切换 .
func ChangeScenePacked(packed: PackedScene, path: String = "", payload: Dictionary = {}) -> bool:
	NextPayload = payload
	# 切场景返回码 .
	var _err := get_tree().change_scene_to_packed(packed)
	if _err != OK:
		SceneChangeFailed.emit(path, str(_err))
		return false
	CurrentPath = path
	await get_tree().process_frame
	SceneChanged.emit(path)
	return true


# 取走跳转参数 , 取出后清空 .
func ConsumePayload() -> Dictionary:
	# 要交给下一个场景的数据。
	var _payload := NextPayload
	NextPayload = {}
	return _payload


# 重载当前场景 .
func Reload() -> bool:
	if CurrentPath.is_empty():
		return false
	return await ChangeScene(CurrentPath)
