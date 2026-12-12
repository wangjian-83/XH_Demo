extends Node

# 世界音乐区域,地图 JSON 的 music_regions 段决定"英雄走到哪片地放哪首 BGM" .

# 离开当前区域额外宽限的格数,站在边界上来回半步不会反复切歌 .
const EXIT_MARGIN_CELLS := 2.0
# 换曲交叉淡入时长（秒） .
const TRACK_FADE_IN := 0.8

# defaulttrack .
var defaultTrack := ""
# regions .
var regions: Array = []
# 当前锁定的区域下标 .
var currentIndex := -1
# 当前track .
var currentTrack := ""
# started .
var started := false


# 默认曲,没有区域配置或区域曲子缺失时放这首 .
func Setup(defaultTrack: String) -> void:
	self.defaultTrack = defaultTrack


# 地图装载,灌区域表并清掉上一张图的状态（start 之前不会播） .
func ConfigureRegions(regions: Array) -> void:
	self.regions.clear()
	currentIndex = -1
	currentTrack = ""
	started = false
	for _raw in regions:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _track := str(_entry.get("music", "")).strip_edges()
		var _radius := float(_entry.get("radius", 0.0))
		if _track.is_empty() or _radius <= 0.0:
			continue
		self.regions.append({
			"name": str(_entry.get("name", "")),
			"x": float(_entry.get("x", 0.0)),
			"y": float(_entry.get("y", 0.0)),
			"radius": _radius,
			"music": _track,
			"priority": int(_entry.get("priority", 0)),
		})


# 世界开跑（BGM 起播点）,按英雄当前格选初始区域并播曲 .
func Start(heroCell: Vector2i) -> void:
	started = true
	currentIndex = PickRegion(heroCell)
	SwitchTo(TrackOf(CurrentRegionImpl()))


# 世界逻辑每秒一拍,英雄换区才换曲 .
func Tick(heroCell: Vector2i) -> void:
	if not started:
		return
	var _index := PickRegion(heroCell)
	if _index == currentIndex:
		return
	currentIndex = _index
	SwitchTo(TrackOf(CurrentRegionImpl()))


# 当前曲目 id（探针/诊断用） .
func CurrentTrack() -> String:
	return currentTrack


# 当前区域（空字典 = 默认曲） .
func CurrentRegion() -> Dictionary:
	return CurrentRegionImpl()


# region数量 .
func RegionCount() -> int:
	return regions.size()


# ---------------------------------------------------------------- 内部

# 当前regionimpl .
func CurrentRegionImpl() -> Dictionary:
	if currentIndex < 0 or currentIndex >= regions.size():
		return {}
	return regions[currentIndex]


# track的 .
func TrackOf(region: Dictionary) -> String:
	var _track := str(region.get("music", ""))
	return _track if not _track.is_empty() else defaultTrack


# 换曲,先试区域曲，曲子缺失就退回默认曲 .
func SwitchTo(track: String) -> void:
	var _target := track if not track.is_empty() else defaultTrack
	if _target.is_empty() or _target == currentTrack:
		return
	if Play(_target):
		currentTrack = _target
		return
	if _target != defaultTrack and Play(defaultTrack):
		currentTrack = defaultTrack


# play .
func Play(track: String) -> bool:
	return AudioMgr.PlayMusic(track, {
		"fadeIn": TRACK_FADE_IN,
		"zone": ConstDefine.AUDIO_ZONE_WORLD,
	})


# 选区域,当前区域还在（带 2 格迟滞）就留着 .
func PickRegion(cell: Vector2i) -> int:
	if currentIndex >= 0:
		var _current: Dictionary = regions[currentIndex]
		if Distance(cell, _current) <= float(_current["radius"]) + EXIT_MARGIN_CELLS:
			var _challenger := BestRegion(cell, int(_current["priority"]) + 1)
			return _challenger if _challenger >= 0 else currentIndex
	return BestRegion(cell, -2147483648)


# 命中英雄格的区域里挑优先级最高（同优先级取半径最小）的那片，返回下标 .
func BestRegion(cell: Vector2i, minPriority: int) -> int:
	var _best := -1
	for _i in range(regions.size()):
		var _region: Dictionary = regions[_i]
		if int(_region["priority"]) < minPriority:
			continue
		if Distance(cell, _region) > float(_region["radius"]):
			continue
		if _best < 0:
			_best = _i
			continue
		var _bestRegion: Dictionary = regions[_best]
		var _priority := int(_region["priority"])
		var _bestPriority := int(_bestRegion["priority"])
		if _priority > _bestPriority \
				or (_priority == _bestPriority and float(_region["radius"]) < float(_bestRegion["radius"])):
			_best = _i
	return _best


# distance .
func Distance(cell: Vector2i, region: Dictionary) -> float:
	return Vector2(float(cell.x), float(cell.y)).distance_to(
		Vector2(float(region["x"]), float(region["y"])))