extends Node

# 物件视图,属于 WorldView 拆分后的第 4 个模块,负责立绘流式取放,层序排序,遮挡半隐和揭雾挂 token

@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本,提供格子坐标等纯逻辑计算
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 立绘被遮挡时的半透明系数
const OCCLUDE_ALPHA := 0.40
# 前后关系判定容差,立绘在角色脚下再往下超过这么多像素仍有实体,才算人在建筑后面
const OCCLUDE_BELOW_TOLERANCE := 26.0
# 遮挡采样用的缩略图边长,把大图缩到这个小网格再取透明度
const ALPHA_GRID := 96
# 移动揭雾的默认步数,脚下每换一格记一次,攒够步数再推一次揭雾
const DEFAULT_REVEAL_STEP := 3

# 物件流式管理器,负责物件立绘的按格取放和顺序整理
var ObjectStream = null

# 窄 host 回调表,模块只通过它读取外部状态和触发动作
var host: Dictionary = {}
# 每走多少格触发一次移动揭雾
var revealEvery := DEFAULT_REVEAL_STEP
# 距离上次揭雾已经走过的格数
var revealSteps := 0
# 上一次记录揭雾的格子,用来判断脚下格是否变化
var revealCellSeen := Vector2i(-1, -1)
# 纹理实例编号到透明度缩略图的缓存
var alphaImages: Dictionary = {}
# 当前处于半隐状态的立绘集合
var occluders: Dictionary = {}


# 注入窄 host 回调表,装配本模块
func Setup(host: Dictionary) -> void:
	self.host = host


# 收尾清理,物件层节点随场景树走,这里只清空透明采样,遮挡和待揭雾缓存
func Teardown() -> void:
	alphaImages.clear()
	occluders.clear()
	pendingRevealCells.clear()
	pendingRevealAnimate.clear()


# 挂接物件流式管理器
func AttachStream(stream) -> void:
	ObjectStream = stream


# 挂接迷雾模块,监听格子揭晓信号
func AttachFog(fog) -> void:
	if fog != null and fog.has_signal("CellsRevealed"):
		fog.CellsRevealed.connect(OnFogCellsRevealed)


# 设置移动揭雾的步数间隔
func SetRevealEvery(value: int) -> void:
	revealEvery = value


# 重置移动揭雾记录,从指定格重新开始计数
func ResetReveal(cell: Vector2i) -> void:
	revealCellSeen = cell
	revealSteps = 0


# 单帧揭雾挂载的时间预算,单位微秒
const REVEAL_SLICE_US := 4000
# 排队等待挂载的揭雾格列表
var pendingRevealCells: Array[Vector2i] = []
# 与待揭雾格一一对应的淡入开关列表
var pendingRevealAnimate: Array[bool] = []


# 每帧更新物件流式,先按时间预算消化排队中的揭雾格,再交给流式管理器
func UpdateStreaming(force := false) -> void:
	if not is_instance_valid(ObjectStream):
		return
	if not pendingRevealCells.is_empty():
		# 计算本帧处理揭雾队列的时间截止点
		var _deadline := Time.get_ticks_usec() + REVEAL_SLICE_US
		# 记录这一批是否实际挂出了新立绘
		var _mounted := false
		while not pendingRevealCells.is_empty() and Time.get_ticks_usec() < _deadline:
			# 从队尾取出一格待揭雾格
			var _cell: Vector2i = pendingRevealCells.pop_back()
			# 取出该格对应的淡入开关
			var _animate: bool = bool(pendingRevealAnimate.pop_back())
			if RevealTokens(_cell, _animate):
				_mounted = true
		if pendingRevealCells.is_empty() and _mounted:
			ObjectStream.FlushOrder()
	ObjectStream.UpdateStreaming(force)


# 请求流式管理器取回指定格的物件立绘
func AcquireCell(cell: Vector2i) -> void:
	if is_instance_valid(ObjectStream):
		ObjectStream.AcquireCell(cell)


# 把地图物件条目交给流式管理器登记
func CollectMapObject(obj: Dictionary) -> void:
	if ObjectStream != null:
		ObjectStream.CollectMapObject(obj)


# 列出所有参与层序的节点,把类型组里的 token 和直接挂载的零散节点一起返回
func ObjectChildrenFlat() -> Array:
	if ObjectStream != null and is_instance_valid(ObjectStream):
		return ObjectStream.OrderChildren()
	# 没有流式管理器时,直接取物件层节点
	var _layer = Call("objectsLayer", null)
	return _layer.get_children() if _layer != null else []


# 重排所有参与层序的立绘和鱼跳特效,按视觉下沿排序并刷新遮挡
func ResortSprites() -> void:
	# 取性能统计入口,没启用时为空
	var _perf: Variant = Kernel.Perf
	# 记录重排开始时间,用于统计耗时
	var _started := Time.get_ticks_usec()
	# 收集参与排序的节点及其排序键
	var _entries: Array = []
	# 逐个遍历所有参与层序的节点
	for _child in ObjectChildrenFlat():
		if _child is Control:
			# 立绘节点按矩形下沿中点和下沿高度建排序项
			var _token := _child as Control
			_entries.append({
				"node": _token,
				"y": _token.position.y + _token.size.y,
				"x": _token.position.x + _token.size.x * 0.5,
			})
		elif _child is Node2D and _child.has_meta("fishFx"):
			# 鱼跳特效按节点位置的 y 值建排序项
			var _fx := _child as Node2D
			_entries.append({
				"node": _fx,
				"y": _fx.position.y,
				"x": _fx.position.x,
			})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		# 取出第一个条目的纵向排序值
		var _ay := float(a["y"])
		# 取出第二个条目的纵向排序值
		var _by := float(b["y"])
		if not is_equal_approx(_ay, _by):
			return _ay < _by
		return float(a["x"]) > float(b["x"])
	)
	# 按排好的顺序依次写入层级索引,越靠后层级越高
	for _i in range(_entries.size()):
		(_entries[_i]["node"] as CanvasItem).z_index = mini(_i + 2, 4096)
	if _perf != null:
		_perf.call("NoteSpan", "物件重排", Time.get_ticks_usec() - _started)
	UpdateOcclusion()


# 刷新遮挡,画在英雄之后且确实盖住英雄采样点的立绘会半隐,同时更新英雄描边
func UpdateOcclusion() -> void:
	# 取性能统计入口,没启用时为空
	var _perf: Variant = Kernel.Perf
	# 记录遮挡刷新开始时间,用于统计耗时
	var _started := Time.get_ticks_usec()
	# 取英雄立绘节点,取不到时直接返回
	var _heroToken = Call("heroToken", null)
	# 取英雄身上的遮挡采样点
	var _heroPoints: PackedVector2Array = Call("heroPoints", PackedVector2Array())
	if _heroToken == null or _heroPoints.is_empty():
		return
	# 取英雄立绘在本地坐标里的矩形
	var _heroLocalRect: Rect2 = Call("heroLocalRect", Rect2())
	# 取英雄当前层级,用来判断谁画在英雄之后
	var _heroZ: int = _heroToken.z_index
	# 算出英雄立绘在父级坐标里的矩形范围
	var _heroRect := Rect2(_heroToken.position + _heroLocalRect.position, _heroLocalRect.size)
	# 记下这一帧需要半隐的立绘集合。
	var _fresh: Dictionary = {}
	# 记录是否有立绘盖住英雄,用于决定是否开启英雄描边
	var _covered := false
	# 逐个检查参与层序的节点
	for _child in ObjectChildrenFlat():
		if _child == _heroToken or not (_child is Control):
			continue
		# 当前节点转成立绘控件继续判断
		var _token := _child as Control
		if _token.has_meta("tornado"):
			continue
		if not _token.visible or _token.z_index <= _heroZ:
			continue
		if not _token.has_meta("tex"):
			continue
		# 取立绘原纹理,没有纹理时跳过
		var _texture: Texture2D = _token.get_meta("tex")
		if _texture == null:
			continue
		# 取立绘实际绘制矩形
		var _drawn: Rect2 = _token.get_meta("drawnRect")
		if not Rect2(_token.position + _drawn.position, _drawn.size).intersects(_heroRect):
			continue
		if not TokenCoversHero(_token, _texture, _drawn, _heroToken, _heroPoints):
			continue
		_covered = true
		if not ArtBelowFeet(_token, _texture, _drawn):
			continue
		_fresh[_token] = true
	# 遍历上一轮半隐的立绘,已经不需要半隐的恢复不透明
	for _raw in occluders.keys():
		# 转成立绘控件并检查节点是否还有效
		var _old := _raw as Control
		if not _fresh.has(_old) and is_instance_valid(_old):
			SetTokenOccluded(_old, false)
	# 给这一帧新需要半隐的立绘打开遮挡效果。
	for _raw in _fresh.keys():
		SetTokenOccluded(_raw as Control, true)
	occluders = _fresh
	CallArg("setHeroGlow", not _fresh.is_empty())
	# 英雄描边只取决于有没有被立绘盖住,在建筑后面半隐和前面被屋檐挡住不半隐都要描
	CallArg("setHeroXray", _covered)
	if _perf != null:
		_perf.call("NoteSpan", "遮挡", Time.get_ticks_usec() - _started)


# 判断立绘在角色脚下是否还有不透明实体,有就说明人站在建筑后面或里面
func ArtBelowFeet(token: Control, texture: Texture2D, drawn: Rect2) -> bool:
	# 把英雄脚下点换算到立绘本地坐标
	var _feetLocal: Vector2 = Call("heroGroundPoint", Vector2.ZERO) - token.position
	# 取脚下点的本地横坐标
	var _x := _feetLocal.x
	if _x < drawn.position.x + 2.0 or _x > drawn.position.x + drawn.size.x - 2.0:
		return false
	# 从脚下点再往下留出容差作为采样起点
	var _y := _feetLocal.y + OCCLUDE_BELOW_TOLERANCE
	# 算出绘制矩形的下边界
	var _yEnd := drawn.position.y + drawn.size.y
	while _y < _yEnd:
		if AlphaAt(texture, drawn, Vector2(_x, _y)) > 0.35:
			return true
		_y += 6.0
	return false


# 判断立绘上的不透明像素是否盖住英雄身上的采样点
func TokenCoversHero(token: Control, texture: Texture2D, drawn: Rect2,
		heroToken: Control, heroPoints: PackedVector2Array) -> bool:
	# 记录命中的不透明采样点数量
	var _covered := 0
	# 逐个检查英雄身上的采样点
	for _point in heroPoints:
		if AlphaAt(texture, drawn, heroToken.position + _point - token.position) > 0.35:
			_covered += 1
			if _covered >= 3:
				return true
	return false


# 树和山体以及碎石和矿洞属于地形件,不参与半隐,压透明度会像消失或山塌
func TokenOccludeAlpha(token: Control) -> float:
	# 取节点对象池键,用来识别地形件
	var _poolKey := str(token.get_meta("poolKey", ""))
	if _poolKey.begins_with("tree:") or _poolKey.begins_with("prop:tree_"):
		return 1.0
	if _poolKey.begins_with("mountain:") or _poolKey.begins_with("rock:") \
			or _poolKey.begins_with("mine"):
		return 1.0
	return OCCLUDE_ALPHA


# 设置立绘是否处于遮挡半隐状态,并立即应用透明度
func SetTokenOccluded(token: Control, occluded: bool) -> void:
	token.set_meta("occAlpha", TokenOccludeAlpha(token) if occluded else 1.0)
	ApplyTokenAlpha(token)


# 迷雾淡入和遮挡半隐各占一个系数,相乘后写进 modulate,互不覆盖
func ApplyTokenAlpha(token: Control) -> void:
	token.modulate.a = float(token.get_meta("fadeAlpha", 1.0)) * float(token.get_meta("occAlpha", 1.0))


# 设置立绘的迷雾淡入系数,并立即应用透明度
func SetTokenFade(token: Control, value: float) -> void:
	token.set_meta("fadeAlpha", value)
	ApplyTokenAlpha(token)


# 生成并缓存 96x96 的缩略图当透明度遮罩,判定遮挡够用,也不把整张大图常驻内存
func AlphaImage(texture: Texture2D) -> Image:
	# 用纹理实例编号作为缓存键
	var _key := texture.get_instance_id()
	if alphaImages.has(_key):
		return alphaImages[_key]
	# 取纹理原始图像数据
	var _source := texture.get_image()
	# 生成缩略图,取不到原图时保持为空
	var _image: Image = null
	if _source != null and not _source.is_empty():
		_image = _source.duplicate()
		if _image.is_compressed():
			_image.decompress()
		_image.resize(ALPHA_GRID, ALPHA_GRID, Image.INTERPOLATE_BILINEAR)
	alphaImages[_key] = _image
	return _image


# 取纹理在绘制矩形内某个局部点的透明度,越界或取不到图时按不透明处理
func AlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if texture == null or drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return 1.0
	if not drawn.has_point(local):
		return 0.0
	# 取缓存的透明度缩略图,没有时按不透明处理
	var _image := AlphaImage(texture)
	if _image == null or _image.is_empty():
		return 1.0
	# 把局部坐标换算成绘制矩形内的比例
	var _uv := (local - drawn.position) / drawn.size
	# 把横向比例换算成缩略图列号并限制在图像范围内
	var _px := clampi(int(_uv.x * float(_image.get_width())), 0, _image.get_width() - 1)
	# 把纵向比例换算成缩略图行号并限制在图像范围内
	var _py := clampi(int(_uv.y * float(_image.get_height())), 0, _image.get_height() - 1)
	return _image.get_pixel(_px, _py).a


# 揭开己方城镇视野,转发给迷雾模块,阵营和 cluster 与 gate 的解析规则随迷雾模块走
func RevealBuildings() -> void:
	# 取当前地图数据,包含物件和出生点列表
	var _map: Dictionary = Call("map", {})
	# 取迷雾模块,存在时转发城镇揭雾
	var _fog = Call("fogLayer", null)
	if _fog != null:
		_fog.RevealBuildings(_map.get("objects", []), _map.get("starts", []))


# 兼容外部测试按原名调用，转发给迷雾模块，按中心格揭雾。
func RevealAround(center: Vector2i, animate := true) -> void:
	# 取迷雾模块,存在时转发指定中心揭雾
	var _fog = Call("fogLayer", null)
	if _fog != null:
		_fog.RevealAround(center, animate)


# 英雄移动时按脚下格子推进揭雾,格子每变一次记一次,攒够步数再推一次
func RevealFollowingHero() -> void:
	# 取性能统计入口,没启用时为空
	var _perf: Variant = Kernel.Perf
	# 记录移动揭雾开始时间,用于统计耗时
	var _started := Time.get_ticks_usec()
	# 取英雄立绘节点,取不到时不揭雾
	var _heroToken = Call("heroToken", null)
	if _heroToken == null:
		return
	# 用英雄脚下点和地图尺寸算出当前所在格
	var _cell := WORLD_LOGIC.CellAt(Call("heroGroundPoint", Vector2.ZERO),
		MapW(), MapH(), Call("tile", Vector2.ZERO))
	if _cell.x < 0 or _cell == revealCellSeen:
		return
	revealCellSeen = _cell
	revealSteps += 1
	if revealSteps < revealEvery:
		return
	# 累计步数达到间隔后清零并揭开周围视野
	revealSteps = 0
	RevealAround(_cell)
	if _perf != null:
		_perf.call("NoteSpan", "英雄揭雾", Time.get_ticks_usec() - _started)


# 迷雾模块抛出的揭雾格子,逐格挂出对应立绘,当帧挂不完的排队,留给 UpdateStreaming 按时间预算消化
func OnFogCellsRevealed(cells: Array, animate: bool) -> void:
	if not is_instance_valid(ObjectStream):
		return
	# 计算本帧处理揭雾格的时间截止点
	var _deadline := Time.get_ticks_usec() + REVEAL_SLICE_US
	# 记录本批是否实际挂出了新立绘
	var _mounted := false
	# 逐个处理迷雾模块抛来的揭雾格
	for _rawCell in cells:
		# 把原始格子值转成 Vector2i
		var _cell: Vector2i = _rawCell
		if Time.get_ticks_usec() >= _deadline:
			pendingRevealCells.append(_cell)
			pendingRevealAnimate.append(animate)
			continue
		if RevealTokens(_cell, animate):
			_mounted = true
	if _mounted:
		ObjectStream.FlushOrder()


# 挂出指定格的立绘和覆盖物 token,支持淡入显示
func RevealTokens(cell: Vector2i, animate: bool) -> bool:
	# 记录本次挂载是否真的产生变化
	var _mounted := false
	if ObjectStream.StreamCells().has(cell) and not ObjectStream.CellTokens().has(cell):
		AcquireCell(cell)
		_mounted = ObjectStream.CellTokens().has(cell)
	# 取出该格新揭出的覆盖物 token 列表
	var _fresh: Array = ObjectStream.RevealCoverTokens(cell)
	# 逐个处理覆盖物 token
	for _raw in _fresh:
		if not (_raw is Control):
			continue
		# 转成控件并检查是否有效,无效则跳过
		var _coverToken := _raw as Control
		if not is_instance_valid(_coverToken):
			continue
		_mounted = true
		_coverToken.visible = true
		FadeTokenIn(_coverToken, animate)
	# 取出该格已挂载的立绘 token 列表
	var _tokens: Array = ObjectStream.CellTokens().get(cell, [])
	# 逐个处理该格立绘 token
	for _raw in _tokens:
		if not (_raw is Control):
			continue
		# 转成控件并检查是否有效,无效则跳过
		var _token := _raw as Control
		if not is_instance_valid(_token):
			continue
		_token.visible = true
		FadeTokenIn(_token, animate)
	return _mounted


# 立绘揭出时的淡入处理,animate 为真时从 0 淡到 1,否则直接满亮度
func FadeTokenIn(token: Control, animate: bool) -> void:
	if animate:
		SetTokenFade(token, 0.0)
		# 创建立绘的淡入补间
		var _tween := token.create_tween()
		_tween.tween_method(
			func(value: float) -> void: SetTokenFade(token, value), 0.0, 1.0, 0.22
		)
	else:
		SetTokenFade(token, 1.0)


# 取英雄当前所在格,取不到时返回原点格
func HeroCell() -> Vector2i:
	# 从 host 取英雄格,返回值不是格子时用原点格
	var _raw: Variant = Call("heroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 取地图宽度格数
func MapW() -> int:
	return int(Call("mapW", 0))


# 取地图高度格数
func MapH() -> int:
	return int(Call("mapH", 0))


# 通过 host 回调表调用无参回调,取不到可调用对象时返回默认值
func Call(name: String, fallback: Variant = null) -> Variant:
	# 从 host 表里取出回调,不是有效可调用对象时返回默认值
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


# 通过 host 回调表调用带一个参数的回调,取不到可调用对象时返回默认值
func CallArg(name: String, arg: Variant, fallback: Variant = null) -> Variant:
	# 从 host 表里取出回调,不是有效可调用对象时返回默认值
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call(arg)
	return fallback
