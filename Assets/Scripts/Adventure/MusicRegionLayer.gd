extends Node

# 世界音乐区域,地图 JSON 的 music regions 段决定英雄走到哪片地放哪首 BGM .

# 离开当前区域额外宽限的格数,站在边界上来回半步不会反复切歌 .
const EXIT_MARGIN_CELLS := 2.0
# 换曲交叉淡入时长,单位秒 .
const TRACK_FADE_IN := 0.8

# 默认曲目 id,没有可用区域曲时放这首 .
var defaultTrack := ""
# 区域表,每项含名称,坐标,半径,曲目和优先级 .
var regions: Array = []
# 当前锁定的区域下标 .
var currentIndex := -1
# 当前正在播放的曲目 id .
var currentTrack := ""
# 世界是否已开跑,未开跑前不切歌 .
var started := false


# 默认曲,没有区域配置或区域曲子缺失时放这首 .
func Setup(defaultTrack: String) -> void:
	self.defaultTrack = defaultTrack


# 地图装载,灌区域表并清掉上一张图的状态,start 之前不会播 .
func ConfigureRegions(regions: Array) -> void:
	self.regions.clear()
	currentIndex = -1
	currentTrack = ""
	started = false
	# 遍历原始区域配置,只收格式有效的条目 .
	for _raw in regions:
		if not (_raw is Dictionary):
			continue
		# 当前原始条目,不是字典就跳过 .
		var _entry: Dictionary = _raw
		# 取曲目 id 并去掉首尾空白 .
		var _track := str(_entry.get("music", "")).strip_edges()
		# 取区域半径,缺省为 0 .
		var _radius := float(_entry.get("radius", 0.0))
		# 曲目为空或半径无效的条目直接跳过 .
		if _track.is_empty() or _radius <= 0.0:
			continue
		# 收下有效区域,补齐默认字段 .
		self.regions.append({
			"name": str(_entry.get("name", "")),
			"x": float(_entry.get("x", 0.0)),
			"y": float(_entry.get("y", 0.0)),
			"radius": _radius,
			"music": _track,
			"priority": int(_entry.get("priority", 0)),
		})


# 世界开跑时的 BGM 起播点,按英雄当前格选初始区域并播曲 .
func Start(heroCell: Vector2i) -> void:
	started = true
	currentIndex = PickRegion(heroCell)
	SwitchTo(TrackOf(CurrentRegionImpl()))


# 世界逻辑每秒一拍,英雄换区才换曲 .
func Tick(heroCell: Vector2i) -> void:
	if not started:
		return
	# 按英雄当前格重新选区域 .
	var _index := PickRegion(heroCell)
	if _index == currentIndex:
		return
	currentIndex = _index
	SwitchTo(TrackOf(CurrentRegionImpl()))


# 当前曲目 id，测试和调试用。
func CurrentTrack() -> String:
	return currentTrack


# 当前区域,空字典表示使用默认曲 .
func CurrentRegion() -> Dictionary:
	return CurrentRegionImpl()


# 已登记的区域数量 .
func RegionCount() -> int:
	return regions.size()


# 内部实现 .

# 取当前区域字典,下标无效时返回空字典 .
func CurrentRegionImpl() -> Dictionary:
	if currentIndex < 0 or currentIndex >= regions.size():
		return {}
	return regions[currentIndex]


# 取区域曲目,没有配置就退回默认曲 .
func TrackOf(region: Dictionary) -> String:
	# 取区域曲目 id,可能为空 .
	var _track := str(region.get("music", ""))
	return _track if not _track.is_empty() else defaultTrack


# 换曲,先试区域曲,曲子缺失就退回默认曲 .
func SwitchTo(track: String) -> void:
	# 目标曲目为空时退回默认曲 .
	var _target := track if not track.is_empty() else defaultTrack
	if _target.is_empty() or _target == currentTrack:
		return
	if Play(_target):
		currentTrack = _target
		return
	if _target != defaultTrack and Play(defaultTrack):
		currentTrack = defaultTrack


# 播放指定曲目,返回是否成功 .
func Play(track: String) -> bool:
	return AudioMgr.PlayMusic(track, {
		"fadeIn": TRACK_FADE_IN,
		"zone": ConstDefine.AUDIO_ZONE_WORLD,
	})


# 选区域,当前区域还在且带 2 格迟滞就留着 .
func PickRegion(cell: Vector2i) -> int:
	if currentIndex >= 0:
		# 当前区域字典,用于算距离和优先级 .
		var _current: Dictionary = regions[currentIndex]
		if Distance(cell, _current) <= float(_current["radius"]) + EXIT_MARGIN_CELLS:
			# 只找优先级更高的区域来挑战当前区域 .
			var _challenger := BestRegion(cell, int(_current["priority"]) + 1)
			return _challenger if _challenger >= 0 else currentIndex
	return BestRegion(cell, -2147483648)


# 命中英雄格的区域里挑优先级最高且同优先级半径最小的那片,返回下标 .
func BestRegion(cell: Vector2i, minPriority: int) -> int:
	# 当前最优区域下标,负一表示还没有 .
	var _best := -1
	# 逐个检查区域 .
	for _i in range(regions.size()):
		# 当前检查的区域字典 .
		var _region: Dictionary = regions[_i]
		if int(_region["priority"]) < minPriority:
			continue
		if Distance(cell, _region) > float(_region["radius"]):
			continue
		if _best < 0:
			_best = _i
			continue
		# 已选最优区域字典 .
		var _bestRegion: Dictionary = regions[_best]
		# 当前区域优先级 .
		var _priority := int(_region["priority"])
		# 最优区域优先级 .
		var _bestPriority := int(_bestRegion["priority"])
		if _priority > _bestPriority \
				or (_priority == _bestPriority and float(_region["radius"]) < float(_bestRegion["radius"])):
			_best = _i
	return _best


# 计算格心到区域中心的世界像素距离 .
func Distance(cell: Vector2i, region: Dictionary) -> float:
	return Vector2(float(cell.x), float(cell.y)).distance_to(
		Vector2(float(region["x"]), float(region["y"])))