extends Node

# 物件视图（WorldView 模块化第 4 块）,流式取放,层序排序,遮挡半隐,揭雾挂 token .

@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 常量: occludealpha .
const OCCLUDE_ALPHA := 0.40
# 前后关系判定容差,立绘在角色脚下再往下超过这么多像素还画着实体，才算"人在建筑后面" .
const OCCLUDE_BELOW_TOLERANCE := 26.0
# 常量: alpha网格 .
const ALPHA_GRID := 96
# 移动揭雾,脚下格一变就记一格，攒够 reveal_every 格推一次 .
const DEFAULT_REVEAL_STEP := 3

# 物件流式 .
var ObjectStream = null

# host .
var host: Dictionary = {}
# 揭示every .
var revealEvery := DEFAULT_REVEAL_STEP
# 揭示steps .
var revealSteps := 0
# 揭示格seen .
var revealCellSeen := Vector2i(-1, -1)
# alphaimages .
var alphaImages: Dictionary = {}
# occluders .
var occluders: Dictionary = {}


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host


# 收尾,物件层节点随场景树走，这里只放掉本模块的透明采样/遮挡缓存（组合根按序调用） .
func Teardown() -> void:
	alphaImages.clear()
	occluders.clear()
	pendingRevealCells.clear()
	pendingRevealAnimate.clear()


# attach流式 .
func AttachStream(stream) -> void:
	ObjectStream = stream


# attach迷雾 .
func AttachFog(fog) -> void:
	if fog != null and fog.has_signal("CellsRevealed"):
		fog.CellsRevealed.connect(OnFogCellsRevealed)


# 设置揭示every .
func SetRevealEvery(value: int) -> void:
	revealEvery = value


# 重置揭示 .
func ResetReveal(cell: Vector2i) -> void:
	revealCellSeen = cell
	revealSteps = 0


# 揭雾挂载的当帧预算（微秒）与未消化完的揭雾格 .
const REVEAL_SLICE_US := 4000
var pendingRevealCells: Array[Vector2i] = []
var pendingRevealAnimate: Array[bool] = []


# 更新streaming .
func UpdateStreaming(force := false) -> void:
	if not is_instance_valid(ObjectStream):
		return
	if not pendingRevealCells.is_empty():
		var _deadline := Time.get_ticks_usec() + REVEAL_SLICE_US
		var _mounted := false
		while not pendingRevealCells.is_empty() and Time.get_ticks_usec() < _deadline:
			var _cell: Vector2i = pendingRevealCells.pop_back()
			var _animate: bool = bool(pendingRevealAnimate.pop_back())
			if RevealTokens(_cell, _animate):
				_mounted = true
		if pendingRevealCells.is_empty() and _mounted:
			ObjectStream.FlushOrder()
	ObjectStream.UpdateStreaming(force)


# acquire格 .
func AcquireCell(cell: Vector2i) -> void:
	if is_instance_valid(ObjectStream):
		ObjectStream.AcquireCell(cell)


# collect地图物件 .
func CollectMapObject(obj: Dictionary) -> void:
	if ObjectStream != null:
		ObjectStream.CollectMapObject(obj)


# 层序参与节点的拍平枚举,类型组下的 token 与直挂零散节点一起返回 .
func ObjectChildrenFlat() -> Array:
	if ObjectStream != null and is_instance_valid(ObjectStream):
		return ObjectStream.OrderChildren()
	var _layer = Call("objectsLayer", null)
	return _layer.get_children() if _layer != null else []


# resort精灵 .
func ResortSprites() -> void:
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	var _entries: Array = []
	for _child in ObjectChildrenFlat():
		if _child is Control:
			var _token := _child as Control
			_entries.append({
				"node": _token,
				"y": _token.position.y + _token.size.y,
				"x": _token.position.x + _token.size.x * 0.5,
			})
		elif _child is Node2D and _child.has_meta("fishFx"):
			var _fx := _child as Node2D
			_entries.append({
				"node": _fx,
				"y": _fx.position.y,
				"x": _fx.position.x,
			})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _ay := float(a["y"])
		var _by := float(b["y"])
		if not is_equal_approx(_ay, _by):
			return _ay < _by
		return float(a["x"]) > float(b["x"])
	)
	for _i in range(_entries.size()):
		(_entries[_i]["node"] as CanvasItem).z_index = mini(_i + 2, 4096)
	if _perf != null:
		_perf.call("NoteSpan", "物件重排", Time.get_ticks_usec() - _started)
	UpdateOcclusion()


# 画在英雄之后（z 更大）且立绘真的盖住英雄身上那些采样点 -> 该立绘半隐，英雄描边亮起 .
func UpdateOcclusion() -> void:
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	var _heroToken = Call("heroToken", null)
	var _heroPoints: PackedVector2Array = Call("heroPoints", PackedVector2Array())
	if _heroToken == null or _heroPoints.is_empty():
		return
	var _heroLocalRect: Rect2 = Call("heroLocalRect", Rect2())
	var _heroZ: int = _heroToken.z_index
	var _heroRect := Rect2(_heroToken.position + _heroLocalRect.position, _heroLocalRect.size)
	var _fresh: Dictionary = {}
	var _covered := false
	for _child in ObjectChildrenFlat():
		if _child == _heroToken or not (_child is Control):
			continue
		var _token := _child as Control
		if _token.has_meta("tornado"):
			continue
		if not _token.visible or _token.z_index <= _heroZ:
			continue
		if not _token.has_meta("tex"):
			continue
		var _texture: Texture2D = _token.get_meta("tex")
		if _texture == null:
			continue
		var _drawn: Rect2 = _token.get_meta("drawnRect")
		if not Rect2(_token.position + _drawn.position, _drawn.size).intersects(_heroRect):
			continue
		if not TokenCoversHero(_token, _texture, _drawn, _heroToken, _heroPoints):
			continue
		_covered = true
		if not ArtBelowFeet(_token, _texture, _drawn):
			continue
		_fresh[_token] = true
	for _raw in occluders.keys():
		var _old := _raw as Control
		if not _fresh.has(_old) and is_instance_valid(_old):
			SetTokenOccluded(_old, false)
	for _raw in _fresh.keys():
		SetTokenOccluded(_raw as Control, true)
	occluders = _fresh
	CallArg("setHeroGlow", not _fresh.is_empty())
	# 描边口径 = 有没有被立绘盖住：在建筑后面（半隐）和前面被屋檐挡（不半隐）都要描。
	CallArg("setHeroXray", _covered)
	if _perf != null:
		_perf.call("NoteSpan", "遮挡", Time.get_ticks_usec() - _started)


# 立绘在角色这一列,脚下再往下还画着不透明实体 = 人站在画的体块后面/里面 .
func ArtBelowFeet(token: Control, texture: Texture2D, drawn: Rect2) -> bool:
	var _feetLocal: Vector2 = Call("heroGroundPoint", Vector2.ZERO) - token.position
	var _x := _feetLocal.x
	if _x < drawn.position.x + 2.0 or _x > drawn.position.x + drawn.size.x - 2.0:
		return false
	var _y := _feetLocal.y + OCCLUDE_BELOW_TOLERANCE
	var _yEnd := drawn.position.y + drawn.size.y
	while _y < _yEnd:
		if AlphaAt(texture, drawn, Vector2(_x, _y)) > 0.35:
			return true
		_y += 6.0
	return false


# 棋子covers英雄 .
func TokenCoversHero(token: Control, texture: Texture2D, drawn: Rect2,
		heroToken: Control, heroPoints: PackedVector2Array) -> bool:
	var _covered := 0
	for _point in heroPoints:
		if AlphaAt(texture, drawn, heroToken.position + _point - token.position) > 0.35:
			_covered += 1
			if _covered >= 3:
				return true
	return false


# 树/山体/碎石/矿洞不参与半隐,它们是地形件，压透明度看起来像消失/山塌 .
func TokenOccludeAlpha(token: Control) -> float:
	var _poolKey := str(token.get_meta("poolKey", ""))
	if _poolKey.begins_with("tree:") or _poolKey.begins_with("prop:tree_"):
		return 1.0
	if _poolKey.begins_with("mountain:") or _poolKey.begins_with("rock:") \
			or _poolKey.begins_with("mine"):
		return 1.0
	return OCCLUDE_ALPHA


# 设置棋子occluded .
func SetTokenOccluded(token: Control, occluded: bool) -> void:
	token.set_meta("occAlpha", TokenOccludeAlpha(token) if occluded else 1.0)
	ApplyTokenAlpha(token)


# 迷雾淡入和遮挡半隐各占一个系数，相乘后写进 modulate，互不覆盖 .
func ApplyTokenAlpha(token: Control) -> void:
	token.modulate.a = float(token.get_meta("fadeAlpha", 1.0)) * float(token.get_meta("occAlpha", 1.0))


# 设置棋子fade .
func SetTokenFade(token: Control, value: float) -> void:
	token.set_meta("fadeAlpha", value)
	ApplyTokenAlpha(token)


# 只留 96×96 的缩略图当 alpha 遮罩,判定遮挡够用，也不把整张大图常驻内存 .
func AlphaImage(texture: Texture2D) -> Image:
	var _key := texture.get_instance_id()
	if alphaImages.has(_key):
		return alphaImages[_key]
	var _source := texture.get_image()
	var _image: Image = null
	if _source != null and not _source.is_empty():
		_image = _source.duplicate()
		if _image.is_compressed():
			_image.decompress()
		_image.resize(ALPHA_GRID, ALPHA_GRID, Image.INTERPOLATE_BILINEAR)
	alphaImages[_key] = _image
	return _image


# alphaat .
func AlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if texture == null or drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return 1.0
	if not drawn.has_point(local):
		return 0.0
	var _image := AlphaImage(texture)
	if _image == null or _image.is_empty():
		return 1.0
	var _uv := (local - drawn.position) / drawn.size
	var _px := clampi(int(_uv.x * float(_image.get_width())), 0, _image.get_width() - 1)
	var _py := clampi(int(_uv.y * float(_image.get_height())), 0, _image.get_height() - 1)
	return _image.get_pixel(_px, _py).a


# 己方城镇揭雾,转发给迷雾件（阵营与 cluster/gate 解析规则随件走） .
func RevealBuildings() -> void:
	var _map: Dictionary = Call("map", {})
	var _fog = Call("fogLayer", null)
	if _fog != null:
		_fog.RevealBuildings(_map.get("objects", []), _map.get("starts", []))


# 外部探针（tests/_disaster_probe,tests/_typhoon_shot）按原名调用,转发给迷雾件 .
func RevealAround(center: Vector2i, animate := true) -> void:
	var _fog = Call("fogLayer", null)
	if _fog != null:
		_fog.RevealAround(center, animate)


# 移动中按脚下格推雾,格一变就记一格，攒够 reveal_every 格推一次 .
func RevealFollowingHero() -> void:
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	var _heroToken = Call("heroToken", null)
	if _heroToken == null:
		return
	var _cell := WORLD_LOGIC.CellAt(Call("heroGroundPoint", Vector2.ZERO),
		MapW(), MapH(), Call("tile", Vector2.ZERO))
	if _cell.x < 0 or _cell == revealCellSeen:
		return
	revealCellSeen = _cell
	revealSteps += 1
	if revealSteps < revealEvery:
		return
	revealSteps = 0
	RevealAround(_cell)
	if _perf != null:
		_perf.call("NoteSpan", "英雄揭雾", Time.get_ticks_usec() - _started)


# 迷雾件上抛的揭雾格子,按原口径逐格揭立绘（物件池归视图）; 当帧挂不完的排队，留给 UpdateStreaming 按预算消化 .
func OnFogCellsRevealed(cells: Array, animate: bool) -> void:
	if not is_instance_valid(ObjectStream):
		return
	var _deadline := Time.get_ticks_usec() + REVEAL_SLICE_US
	var _mounted := false
	for _rawCell in cells:
		var _cell: Vector2i = _rawCell
		if Time.get_ticks_usec() >= _deadline:
			pendingRevealCells.append(_cell)
			pendingRevealAnimate.append(animate)
			continue
		if RevealTokens(_cell, animate):
			_mounted = true
	if _mounted:
		ObjectStream.FlushOrder()


# 揭这一格的立绘 .
func RevealTokens(cell: Vector2i, animate: bool) -> bool:
	var _mounted := false
	if ObjectStream.StreamCells().has(cell) and not ObjectStream.CellTokens().has(cell):
		AcquireCell(cell)
		_mounted = ObjectStream.CellTokens().has(cell)
	var _fresh: Array = ObjectStream.RevealCoverTokens(cell)
	for _raw in _fresh:
		if not (_raw is Control):
			continue
		var _coverToken := _raw as Control
		if not is_instance_valid(_coverToken):
			continue
		_mounted = true
		_coverToken.visible = true
		FadeTokenIn(_coverToken, animate)
	var _tokens: Array = ObjectStream.CellTokens().get(cell, [])
	for _raw in _tokens:
		if not (_raw is Control):
			continue
		var _token := _raw as Control
		if not is_instance_valid(_token):
			continue
		_token.visible = true
		FadeTokenIn(_token, animate)
	return _mounted


# token 揭出时的淡入,animate 为真从 0 淡到 1，否则直接满亮度 .
func FadeTokenIn(token: Control, animate: bool) -> void:
	if animate:
		SetTokenFade(token, 0.0)
		var _tween := token.create_tween()
		_tween.tween_method(
			func(value: float) -> void: SetTokenFade(token, value), 0.0, 1.0, 0.22
		)
	else:
		SetTokenFade(token, 1.0)


# 英雄格 .
func HeroCell() -> Vector2i:
	var _raw: Variant = Call("heroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 地图w .
func MapW() -> int:
	return int(Call("mapW", 0))


# 地图h .
func MapH() -> int:
	return int(Call("mapH", 0))


# call .
func Call(name: String, fallback: Variant = null) -> Variant:
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


# callarg .
func CallArg(name: String, arg: Variant, fallback: Variant = null) -> Variant:
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call(arg)
	return fallback
