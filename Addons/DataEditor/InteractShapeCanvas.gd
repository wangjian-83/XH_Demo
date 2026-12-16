@tool
extends Control

## 交互设定画布, 等距格与选中物件的立绘, 按游戏内尺寸, 底边中心压在锚点格上.
## 两种刷子, 交互点(一格, 左键设/右键清), 障碍(左键刷/右键擦).
## 只算格子数据, 不写盘; 面板负责保存.

signal ShapeEdited
## 半径刷子改了半径, kind 为 "interactRange" (外圈) 或 "clickRange" (内圈).
signal RangeEdited(kind: String, value: float)

# 交互形状工具脚本, 负责数据规范化和默认值.
const INTERACTSHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

# 画布编辑模式枚举 .
enum Mode { POINT, BLOCK, PASSAGE, RANGE_OUTER, RANGE_INNER, CLEAR_CELL, DOOR }

## 与游戏里同一套等距格, 一格 176x88.
const TILE := Vector2(176.0, 88.0)
# 可见格子半径, 以锚点格为中心向四周扩展的格数.
const GRID_RADIUS := 12
# 画布四周留白像素.
const PAD := 22.0
## 锚点格下面留这么多像素画"门前"的格子.
const GRID_BOTTOM := 76.0
# 自动适配缩放的最大倍率上限.
const MAX_SCALE := 1.0
## 滚轮缩放, 1.0 表示按控件宽度/高度自动适配; 锚点格(底边中心)不变.
const ZOOM_MIN := 0.4
# 最大缩放倍率.
const ZOOM_MAX := 3.0
# 每次滚轮缩放的倍率步进.
const ZOOM_STEP := 1.12

# 画布背景色.
const BG_COLOR := Color(0.065, 0.072, 0.082, 1.0)
# 普通格线颜色.
const GRID_LINE := Color(0.34, 0.36, 0.38, 0.55)
# 鼠标悬停格描边色.
const HOVER_LINE := Color(1, 1, 1, 0.5)
# 锚点格描边色.
const ANCHOR_LINE := Color(0.42, 0.9, 0.55, 0.95)
# 障碍格填充色.
const BLOCK_FILL := Color(0.85, 0.22, 0.22, 0.30)
# 障碍格描边色.
const BLOCK_LINE := Color(0.95, 0.32, 0.32, 0.95)
# 通道格填充色.
const PASSAGE_FILL := Color(0.20, 0.65, 0.85, 0.26)
# 通道格描边色.
const PASSAGE_LINE := Color(0.35, 0.85, 1.0, 0.95)
# 外圈半径线颜色.
const RANGE_OUTER_COLOR := Color(0.35, 0.85, 1.0, 0.95)
# 内圈半径线颜色.
const RANGE_INNER_COLOR := Color(1.0, 0.78, 0.28, 0.95)
# 门格填充色.
const DOOR_FILL := Color(0.30, 0.92, 0.55, 0.32)
# 门格描边色.
const DOOR_LINE := Color(0.38, 1.0, 0.62, 0.95)
# 交互点填充色.
const POINT_FILL := Color(0.98, 0.78, 0.28, 0.95)
# 交互点内圈描边色.
const POINT_LINE := Color(1.0, 0.95, 0.75, 1.0)

# 当前显示的立绘贴图.
var texture: Texture2D = null
# 条目类型, 例如 prop 或 icon.
var kind := ""
# 当前立绘显示尺寸, 单位像素.
var artSize := Vector2(120, 160)
# 图标尺寸配置, 仅 icon 类型使用.
var iconSize := 0.0
# 当前画布缩放倍率, 由控件尺寸和缩放共同决定.
var canvasScale := 1.0
# 用户滚轮缩放倍率.
var zoom := 1.0
# 锚点格的屏幕坐标, 也就是控件底边中心加平移.
var anchor := Vector2.ZERO
# 当前刷子模式, 默认交互点.
var mode: int = Mode.POINT
# 已画障碍格集合, 键为格子坐标.
var blocked: Dictionary = {}
# 通道格集合, 生成器按它保留空地.
var passage: Dictionary = {}
# 可交互点坐标, 未设置时为空.
var point: Variant = null
## 交互点(内圈圆心), 和可交互点分开摆放; 数据里没单独设时跟 point 重合.
var clickPoint: Variant = null
## 门(寻路点), 点这栋建筑时人走到这一格; 格空间浮点, 按格中心存.
var door: Variant = null
## 两个点的立绘 UV (0..1, 相对于显示立绘矩形); 改立绘尺寸时点跟着图走.
var pointUv: Variant = null
# 点击点的立绘 UV 坐标.
var clickUv: Variant = null
## 正在拖的是哪个点, "point" 可交互点 / "clickPoint" 交互点.
var draggingTarget := ""
## Alt 加左键拖拽调半径, 表示正在调哪个圈的半径.
var resizingRange := false
# 正在调半径的目标点, 默认外点.
var resizingTarget := "point"
## 触发参数, enter 为进入内圈自动 / key 为进外圈按键 / mouse 为进外圈点内圈.
var trigger := INTERACTSHAPES.TRIGGER_DEFAULT
# 外圈交互半径, 单位格.
var interactRange := INTERACTSHAPES.INTERACT_RANGE_DEFAULT
# 内圈点击半径, 单位格.
var clickRange := INTERACTSHAPES.CLICK_RANGE_DEFAULT
## 障碍刷子动过没有, 没动过就沿用运行时自动占地; 动过(哪怕擦空)就以手画为准.
var blocksTouched := false
## 通道刷子动过没有, 动过才写 passage 键, 生成器按它保留空地.
var passageTouched := false
# 当前鼠标悬停格, 100000 表示不在画布上.
var hover := Vector2i(100000, 100000)
# 是否正在按住左键连续绘制.
var painting := false
# 上一次绘制到的格子, 用于拖拽插值.
var lastPaint := Vector2i(100000, 100000)
## 正在拖动交互点, 按住点本身移动, 用来精确对焦.
var draggingPoint := false
## 中键拖拽平移, pan 是相对"底边中心"的像素偏移, 缩放/改尺寸都不丢.
var pan := Vector2.ZERO
# 是否正在按住中键平移画布.
var panning := false
# 中键按下时的鼠标起点.
var panStart := Vector2.ZERO
# 中键按下时的画布平移起点.
var panOrigin := Vector2.ZERO
## 当前条目原始配置字典, 供尺寸计算和显示逻辑使用.
var entryData: Dictionary = {}
## 立绘显示尺寸的手动覆盖, 编辑器预览用, 不进数据. ZERO 表示沿用自动尺寸.
var artOverride := Vector2.ZERO
## 表里手填的"立绘偏移"像素(右移, 下移), 只影响这一行的立绘, 别的行是 0.
var artOffset := Vector2.ZERO


# 控件就绪时接收鼠标输入, 裁剪内容并监听尺寸变化.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	resized.connect(UpdateGeometry)
	UpdateGeometry()


# 载入一条数据贴图和条目配置, 刷新立绘尺寸和几何并重绘.
func SetEntry(Entry: Dictionary, texture: Texture2D) -> void:
	entryData = Entry
	self.texture = texture
	kind = str(Entry.get("kind", "prop"))
	iconSize = float(Entry.get("iconSize", 0.0))
	artSize = EntryArtSize(Entry, texture)
	ApplyArtOverride()
	UpdateGeometry()
	queue_redraw()


## 手动设定立绘显示尺寸, 单位像素, 未乘缩放. 传 ZERO 恢复自动尺寸.
func SetArtOverride(size: Vector2) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		artOverride = Vector2.ZERO
		artSize = EntryArtSize(entryData, texture)
	else:
		artOverride = size
		artSize = size
	UpdateGeometry()
	# 立绘尺寸变了, 点按 UV 跟着图走, 格坐标重算; 顺手把 shape 写回行.
	var _changed := false
	if pointUv is Vector2:
		point = CellOfUv(pointUv as Vector2)
		_changed = true
	if clickUv is Vector2:
		# 点击点也按 UV 重算格坐标, 标记为已改动.
		clickPoint = CellOfUv(clickUv as Vector2)
		_changed = true
	queue_redraw()
	if _changed:
		ShapeEdited.emit()


# 返回当前手动立绘尺寸覆盖值.
func ArtOverride() -> Vector2:
	return artOverride


## 整张立绘偏移多少像素, 表里 art offset x 与 art offset y 两列. 只动这一行, ZERO 表示不动.
func SetArtOffset(value: Vector2) -> void:
	if artOffset.is_equal_approx(value):
		return
	artOffset = value
	queue_redraw()


## 当前实际用于绘制的立绘尺寸, 含自动尺寸或手动覆盖.
func ArtDisplaySize() -> Vector2:
	return artSize


## 不看手动覆盖时按贴图算出来的尺寸, 用来判断当前值是不是"跟默认一样".
func AutoArtSize() -> Vector2:
	return EntryArtSize(entryData, texture)


# 有手动立绘尺寸覆盖时, 用它替换当前绘制尺寸.
func ApplyArtOverride() -> void:
	if artOverride.x > 0.0 and artOverride.y > 0.0:
		artSize = artOverride


# 用交互点数据重置画布状态, 包括障碍, 通道, 两个点, 门, UV, 触发方式和半径.
func SetShape(shape: Dictionary) -> void:
	# 先把传入形状整理成统一格式.
	var _clean := INTERACTSHAPES.NormalizeShape(shape)
	blocked.clear()
	# 逐格恢复障碍格子.
	for _raw in INTERACTSHAPES.BlockedOf(_clean):
		blocked[_raw] = true
	blocksTouched = INTERACTSHAPES.HasBlocked(shape)
	passage.clear()
	# 逐格恢复通道格子.
	for _raw in INTERACTSHAPES.PassageOf(_clean):
		passage[_raw] = true
	passageTouched = INTERACTSHAPES.HasPassage(shape)
	point = INTERACTSHAPES.PointOf(_clean)
	clickPoint = INTERACTSHAPES.ClickPointOf(_clean)
	door = INTERACTSHAPES.DoorOf(_clean)
	pointUv = INTERACTSHAPES.PointUvOf(_clean)
	clickUv = INTERACTSHAPES.ClickUvOf(_clean)
	# 旧数据只有格坐标, 按当前立绘矩形补一份 UV, 之后改尺寸/运行时都按图走.
	if not (pointUv is Vector2) and point is Vector2:
		pointUv = UvOfCell(point as Vector2)
	if not (clickUv is Vector2) and clickPoint is Vector2:
		clickUv = UvOfCell(clickPoint as Vector2)
	# 两个点都按 UV 反算格坐标, 再恢复触发方式和双半径.
	if pointUv is Vector2:
		point = CellOfUv(pointUv as Vector2)
	if clickUv is Vector2:
		clickPoint = CellOfUv(clickUv as Vector2)
	trigger = INTERACTSHAPES.TriggerOf(_clean)
	interactRange = INTERACTSHAPES.InteractRangeOf(_clean)
	clickRange = INTERACTSHAPES.ClickRangeOf(_clean)
	queue_redraw()


# 把当前点, 障碍和通道打包成交互点数据字典.
func GetShape() -> Dictionary:
	# 触发方式/双半径是行顶层字段, 由数据编辑器的表单控件写; 这里只交出点/障碍/通道.
	return INTERACTSHAPES.MakeShape(
		point, blocked.keys(), passage.keys(),
		blocksTouched or not blocked.is_empty(),
		passageTouched or not passage.is_empty(),
		"", -1.0, -1.0, clickPoint, pointUv, clickUv, door)


# 设置触发方式并重绘半径圈.
func SetTrigger(Trigger: String) -> void:
	self.trigger = Trigger
	queue_redraw()


## 把当前点/障碍/通道重新提交给面板, 触发方式/半径这类顶层字段改了也要补写交互点数据.
func CommitShape() -> void:
	if point is Vector2 or clickPoint is Vector2 or door is Vector2 \
			or blocksTouched or passageTouched:
		ShapeEdited.emit()


# 设置外圈和内圈半径, 负数按 0 处理并重绘.
func SetRanges(interactRange: float, clickRange: float) -> void:
	self.interactRange = maxf(0.0, interactRange)
	self.clickRange = maxf(0.0, clickRange)
	queue_redraw()


# 当前触发方式.
func Trigger() -> String:
	return trigger


# 当前外圈半径.
func InteractRange() -> float:
	return interactRange


# 当前内圈半径.
func ClickRange() -> float:
	return clickRange


# 切换当前刷子模式并重绘画布.
func SetMode(mode: int) -> void:
	self.mode = mode
	queue_redraw()


## 当前鼠标悬停的格, 鼠标不在画布上时是无效格.
func HoverCell() -> Vector2i:
	return hover


## 设置某个点, 格空间浮点坐标, 可落在格子内任意位置. target 为 point / clickPoint.
## 门(寻路点), 按格中心存. 门不覆盖任何设定, 用户 11 月 14 日已定案.
## 该格是不是障碍/通道完全由红蓝刷决定, 想门可走就在同一格再画通道(蓝格加门),
## 想不可走就只画障碍(红格加门). 放门不再自动删同格红格.
func SetDoor(cell: Vector2i) -> void:
	# 把门格坐标转成浮点向量.
	var _normalized := Vector2(cell)
	if door is Vector2 and (door as Vector2).is_equal_approx(_normalized):
		return
	door = _normalized
	ShapeEdited.emit()
	queue_redraw()


# 设置可交互点或点击点的格空间坐标, 同时更新对应 UV.
func SetPoint(p: Vector2, target: String = "point") -> void:
	# 坐标保留 3 位小数, 避免浮点误差.
	var _normalized := Vector2(snappedf(p.x, 0.001), snappedf(p.y, 0.001))
	# 取目标点当前坐标, 判断是否重复设置.
	var _current: Variant = clickPoint if target == "clickPoint" else point
	if _current is Vector2 and (_current as Vector2).is_equal_approx(_normalized):
		return
	# 两个点是否从未分开过, 拖外点时是否带着内点走.
	var _followClick := false
	if target == "point":
		_followClick = clickPoint == null or (
			clickPoint is Vector2 and point is Vector2
			and (clickPoint as Vector2).is_equal_approx(point as Vector2))
	# 分别写入点击点或可交互点, 并同步记录对应 UV.
	if target == "clickPoint":
		clickPoint = _normalized
		clickUv = UvOfCell(_normalized)
	else:
		point = _normalized
		pointUv = UvOfCell(_normalized)
		# 两个点没分开过时, 拖外点会带着点击点一起走; 分开过的仍各拖各的.
		if _followClick:
			clickPoint = _normalized
			clickUv = pointUv
	# 点只是圆心落点标记, 落在哪格都不动那格的障碍,
	# 交互点画在建筑立绘中间时, 删掉同格红格会在屋内凿出可走的洞, 用户 11 月 14 日反馈.
	ShapeEdited.emit()
	queue_redraw()


## 鼠标位置转换为精确坐标, 不吸附格子中心.
func SetPointAt(pos: Vector2, target: String = "point") -> void:
	SetPoint(CellSpaceAt(pos), target)


## 鼠标抓住了哪个点, 两点重合时按当前刷子决定, 否则内点永远拖不到.
func NearestPointAt(pos: Vector2) -> String:
	# 鼠标是否落在外点 16 像素范围内.
	var _outerHit := point is Vector2 and pos.distance_to(CellCenterF(point)) <= 16.0
	# 鼠标是否落在内点 16 像素范围内.
	var _innerHit := clickPoint is Vector2 and pos.distance_to(CellCenterF(clickPoint)) <= 16.0
	if mode == Mode.RANGE_INNER and _innerHit:
		return "clickPoint"
	if _outerHit:
		return "point"
	if _innerHit:
		return "clickPoint"
	return ""


## 当前刷子下这个位置能不能抓点拖动, 只有"点 / 两个半径"刷子抢点击.
## 障碍, 通道, 清空格子不抢 -- 否则交互点周围 16 像素以内永远在拖点,
## 红格既刷不上也清不掉, 用户 11 月 5 日反馈的就是这个.
func GrabbablePointAt(pos: Vector2) -> String:
	if mode != Mode.POINT and mode != Mode.RANGE_OUTER and mode != Mode.RANGE_INNER:
		return ""
	return NearestPointAt(pos)


## 只清这一格, 交互点, 障碍, 通道一并清掉, 其他格不动.
func ClearCell(cell: Vector2i) -> void:
	if cell.x == 100000:
		return
	# 记录这次清格是否真的删掉了内容.
	var _changed := false
	# 清掉落在这一格的可交互点.
	if point is Vector2 and Vector2i(roundi((point as Vector2).x), roundi((point as Vector2).y)) == cell:
		point = null
		_changed = true
	if clickPoint is Vector2 and Vector2i(roundi((clickPoint as Vector2).x), roundi((clickPoint as Vector2).y)) == cell:
		clickPoint = null
		_changed = true
	# 清掉落在这一格的点击点.
	if blocked.has(cell):
		blocksTouched = true
		blocked.erase(cell)
		_changed = true
	# 若是障碍格就擦掉并标记手画过.
	if passage.has(cell):
		passageTouched = true
		passage.erase(cell)
		_changed = true
	# 若是通道格就擦掉并标记手画过.
	if door is Vector2 and Vector2i(roundi((door as Vector2).x), roundi((door as Vector2).y)) == cell:
		door = null
		_changed = true
	# 若是门格就移除门, 最后统一发信号重绘.
	if not _changed:
		return
	ShapeEdited.emit()
	queue_redraw()


## 滚轮缩放倍率, 锚点格(控件底边中心)固定不动, 格子和立绘一起缩放.
func SetZoom(value: float) -> void:
	# 缩放倍率限制在最小和最大值之间.
	var _clamped := clampf(value, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(_clamped, zoom):
		return
	zoom = _clamped
	UpdateGeometry()
	queue_redraw()


# 当前滚轮缩放倍率.
func Zoom() -> float:
	return zoom


## 中键双击复位, 缩放回 1.0, 平移回到零点.
func ResetView() -> void:
	pan = Vector2.ZERO
	panning = false
	zoom = 1.0
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	UpdateGeometry()
	queue_redraw()


# 清空当前画布上的障碍, 通道和两个点并通知面板.
func ClearCurrent() -> void:
	# 清空障碍, 通道, 两个点及其 UV.
	blocked.clear()
	blocksTouched = false
	passage.clear()
	passageTouched = false
	point = null
	clickPoint = null
	pointUv = null
	clickUv = null
	# 配置清空后通知面板, 并刷新画布.
	ShapeEdited.emit()
	queue_redraw()


# 当前可交互点的格空间坐标.
func CurrentPoint() -> Variant:
	return point


## 交互点(内圈圆心), 没单独摆时跟可交互点重合.
func CurrentClickPoint() -> Variant:
	return clickPoint


# 当前障碍格数量.
func BlockCount() -> int:
	return blocked.size()


## 按立绘把"立绘真正盖住的格"一次刷成障碍, 格心落在不透明像素里, 且 5 个探针里
## 至少 3 个命中, 与运行时没画红格时的 mass footprint 采样完全一致.
## 刷完仍可用右键逐格擦, 返回这次新刷进去的格数.
func FillBlockedFromArt() -> int:
	if texture == null:
		return 0
	# 读取贴图像素数据, 取不到就直接返回.
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		return 0
	# get image() 有的贴图类型返回内部引用, 别原地 resize/转换把贴图改了.
	_image = _image.duplicate()
	if _image.is_compressed():
		_image.decompress()
	if _image.get_format() != Image.FORMAT_RGBA8:
		_image.convert(Image.FORMAT_RGBA8)
	# 贴图宽度.
	var _imgW := _image.get_width()
	# 贴图高度.
	var _imgH := _image.get_height()
	# 当前显示立绘矩形.
	var _rect := ArtRect()
	if _imgW <= 0 or _imgH <= 0 or _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return 0
	# 5 个探针偏移, 中心加四个方向, 用来判断格子是否盖住立绘.
	var _probes: Array = [Vector2(0.0, 0.0), Vector2(0.23, 0.0), Vector2(-0.23, 0.0),
		Vector2(0.0, 0.23), Vector2(0.0, -0.23)]
	# 这次新刷进去的障碍格数量.
	var _added := 0
	# 纵向遍历立绘可能覆盖的行.
	for _dy in range(-6, 4):
		# 横向遍历立绘可能覆盖的列.
		for _dx in range(-6, 4):
			# 当前遍历到的格子坐标.
			var _cell := Vector2i(_dx, _dy)
			# 当前格的屏幕中心点.
			var _center := CellCenter(_cell)
			# 当前格命中的探针数量.
			var _hits := 0
			# 格心探针是否命中, 作为整格命中的前提.
			var _centerHit := false
			# 逐个检查 5 个探针是否落在不透明像素上.
			for _probeIndex in _probes.size():
				# 当前探针在格子内的相对偏移.
				var _probe: Vector2 = _probes[_probeIndex]
				# 探针在屏幕上的位置, 按格子和画布缩放偏移.
				var _at := _center + Vector2(_probe.x * TILE.x * 0.5, _probe.y * TILE.y * 0.5) * canvasScale
				# 探针相对立绘框的 UV 坐标.
				var _uv := (_at - _rect.position) / _rect.size
				# 探针命中的贴图列号.
				var _tx := int(_uv.x * float(_imgW))
				# 探针命中的贴图行号.
				var _ty := int(_uv.y * float(_imgH))
				if _tx < 0 or _ty < 0 or _tx >= _imgW or _ty >= _imgH:
					continue
				if _image.get_pixel(_tx, _ty).a > 0.5:
					_hits += 1
					if _probeIndex == 0:
						_centerHit = true
			if not (_centerHit and _hits >= 3):
				continue
			# 障碍盖到通道, 同格通道让位, 与刷子规则一致.
			if passage.has(_cell):
				passage.erase(_cell)
			if not blocked.has(_cell):
				blocked[_cell] = true
				_added += 1
	# 只要有新刷进去的格, 标记手画过并通知面板.
	if _added > 0:
		blocksTouched = true
		ShapeEdited.emit()
		queue_redraw()
	return _added


# 当前通道格数量.
func PassageCount() -> int:
	return passage.size()


# 按条目配置和贴图算立绘显示尺寸, 图标固定为正方形.
func EntryArtSize(Entry: Dictionary, texture: Texture2D) -> Vector2:
	if str(Entry.get("kind", "")) == "icon":
		# 图标类条目的最小显示尺寸为 24 像素.
		var _icon := maxf(iconSize, 24.0)
		return Vector2(_icon, _icon)
	if texture == null or texture.get_height() <= 0:
		return Vector2(120, 160)
	# 条目里的立绘缩放系数.
	var _artScale := float(Entry.get("scale", 1.0))
	# 立绘高度, 取条目 height 乘以 scale.
	var _height := float(Entry.get("height", 180.0)) * _artScale
	# 贴图宽高比.
	var _aspect := float(texture.get_width()) / float(texture.get_height())
	# 按高度和宽高比算出的初始宽度.
	var _width := _height * _aspect
	# 宽度上限, 乘以条目缩放系数.
	var _cap := float(Entry.get("widthCap", 0.0)) * _artScale
	if _cap > 0.0 and _width > _cap:
		_width = _cap
		_height = _width / _aspect
	return Vector2(maxf(8.0, _width), maxf(8.0, _height))


# 按控件尺寸, 立绘尺寸, 底部留白和缩放重算画布几何.
func UpdateGeometry() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	# 当前立绘宽度, 至少 8 像素.
	var _artW := maxf(8.0, artSize.x)
	# 当前立绘高度, 至少 8 像素.
	var _artH := maxf(8.0, artSize.y)
	# 按可用宽度算出的适配缩放.
	var _fitW := (size.x - PAD * 2.0) / _artW
	# 按可用高度算出的适配缩放.
	var _fitH := (size.y - GRID_BOTTOM - PAD) / _artH
	canvasScale = clampf(minf(_fitW, _fitH), 0.05, MAX_SCALE) * zoom
	anchor = Vector2(size.x * 0.5, size.y - GRID_BOTTOM) + pan
	queue_redraw()


# 绘制画布背景, 立绘, 格线, 障碍, 通道, 门, 圈和点.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	if texture != null:
		# 与运行时一样按比例放进立绘框, 即 STRETCH KEEP ASPECT CENTERED,
		# 不锁比例改尺寸时 editor 和游戏看到的是同一块矩形, 点才不会错位.
		draw_texture_rect(texture, ArtRect(), false)
	# 格线压在立绘上, 选格子时不被图挡住.
	for _cell in VisibleCells():
		DrawDiamondOutline(_cell, GRID_LINE, 1.0)
	# 逐格画通道蓝菱形, 盖在格线上.
	for _cell in passage.keys():
		# 当前通道格的菱形顶点.
		var _passageDiamond := Diamond(_cell as Vector2i, 0.82)
		draw_colored_polygon(_passageDiamond, PASSAGE_FILL)
		DrawDiamondOutline(_cell as Vector2i, PASSAGE_LINE, 1.6)
	# 逐格画障碍红菱形, 盖在格线上.
	for _cell in blocked.keys():
		# 当前障碍格的菱形顶点.
		var _cellDiamond := Diamond(_cell as Vector2i, 0.82)
		draw_colored_polygon(_cellDiamond, BLOCK_FILL)
		DrawDiamondOutline(_cell as Vector2i, BLOCK_LINE, 1.6)
	if hover.x != 100000:
		# 清除模式用红框, 提示这一下点下去会清掉这格.
		var _hoverColor := BLOCK_LINE if mode == Mode.CLEAR_CELL else HOVER_LINE
		# 清除模式用较粗的红框, 其他模式用细白框.
		var _hoverWidth := 1.8 if mode == Mode.CLEAR_CELL else 1.2
		DrawDiamondOutline(hover, _hoverColor, _hoverWidth)
	DrawDiamondOutline(Vector2i.ZERO, ANCHOR_LINE, 2.0)
	# 圈跟着触发方式显示, 进入为只内圈, 按键为只外圈, 鼠标为内外两圈. 两个圈各有自己的圆心.
	# 门(寻路点), 绿格, 画在障碍之上, 点之下.
	if door is Vector2:
		# 门所在的整数格子.
		var _doorCell := Vector2i(roundi((door as Vector2).x), roundi((door as Vector2).y))
		draw_colored_polygon(Diamond(_doorCell, 0.82), DOOR_FILL)
		DrawDiamondOutline(_doorCell, DOOR_LINE, 2.0)
	if point is Vector2 and trigger != "enter":
		DrawRangeCircle(CellCenterF(point), interactRange, RANGE_OUTER_COLOR)
	# 黄圈为触发区, 画了门就画在门上, 即门上的圈, 没画门才画在点击点上.
	if door is Vector2 and trigger != "key":
		DrawRangeCircle(CellCenterF(door), clickRange, RANGE_INNER_COLOR)
	elif clickPoint is Vector2 and trigger != "key":
		DrawRangeCircle(CellCenterF(clickPoint), clickRange, RANGE_INNER_COLOR)
	# 外点大, 内点小, 两个圆心重合时也能看出是两个独立的点.
	if point is Vector2:
		DrawPoint(point, POINT_FILL, POINT_LINE, 1.0)
	if clickPoint is Vector2:
		DrawPoint(clickPoint, RANGE_INNER_COLOR, POINT_LINE, 0.6)


## 画面按正圆显示, 1 格半径等于 TILE.y/2 即 44 像素, 与运行时的立绘像素圆采用同一规则.
func DrawRangeCircle(center: Vector2, radius: float, color: Color) -> void:
	if radius <= 0.0:
		return
	# 半径换算成屏幕像素半径, 一格半径等于 TILE.y/2.
	var _pixelRadius := radius * TILE.y * 0.5 * canvasScale
	if _pixelRadius <= 0.5:
		return
	draw_arc(center, _pixelRadius, 0.0, TAU, 72, color, 2.0, true)


# 在指定格画一个圆点标记, sizeScale 控制外点或内点的大小.
func DrawPoint(cell: Vector2, fill: Color, line: Color, sizeScale: float = 1.0) -> void:
	# 点的屏幕中心坐标.
	var _center := CellCenterF(cell)
	# 点半径随画布缩放变化, 并限制在 3 到 14 像素之间.
	var _radius := clampf(minf(TILE.x, TILE.y) * 0.5 * canvasScale * 0.55, 3.0, 14.0) * sizeScale
	draw_circle(_center, _radius + 1.5, Color(0, 0, 0, 0.55))
	draw_circle(_center, _radius, fill)
	draw_arc(_center, _radius, 0.0, TAU, 24, line, 1.6, true)


# 画空心菱形格框, 用于格线, 障碍, 通道, 门和悬停提示.
func DrawDiamondOutline(cell: Vector2i, color: Color, width: float) -> void:
	# 闭合菱形需要把首点再追加到末尾.
	var _points := Diamond(cell, 1.0)
	_points.append(_points[0])
	draw_polyline(_points, color, width, true)


# 生成某格的菱形顶点, shrink 控制相对格子的收缩比例.
func Diamond(cell: Vector2i, shrink: float) -> PackedVector2Array:
	# 格子中心, 作为菱形的基准点.
	var _center := CellCenter(cell)
	# 菱形半宽, 按画布缩放和收缩比例计算.
	var _hw := TILE.x * 0.5 * canvasScale * shrink
	# 菱形半高, 按画布缩放和收缩比例计算.
	var _hh := TILE.y * 0.5 * canvasScale * shrink
	return PackedVector2Array([
		_center + Vector2(0, -_hh),
		_center + Vector2(_hw, 0),
		_center + Vector2(0, _hh),
		_center + Vector2(-_hw, 0),
	])


# 整数格坐标对应的屏幕中心点.
func CellCenter(cell: Vector2i) -> Vector2:
	return CellCenterF(Vector2(cell))


## 浮点格坐标转换为屏幕坐标, 交互点可以落在格子内任意位置, 不再吸附中心.
func CellCenterF(cell: Vector2) -> Vector2:
	return anchor + Vector2(
		(cell.x - cell.y) * TILE.x * 0.5,
		(cell.x + cell.y) * TILE.y * 0.5) * canvasScale


# 返回画布当前需要绘制的所有格子.
func VisibleCells() -> Array:
	# 收集当前可见的格子列表.
	var _cells: Array = []
	# 纵向遍历所有可见行.
	for _dy in range(-GRID_RADIUS, GRID_RADIUS + 1):
		# 横向遍历所有可见列.
		for _dx in range(-GRID_RADIUS, GRID_RADIUS + 1):
			_cells.append(Vector2i(_dx, _dy))
	return _cells


## 当前显示立绘矩形, 屏幕坐标. 点按这个矩形换算相对位置, 改尺寸/缩放时点跟着图走.
## 手动尺寸和纹理比例不一致时按比例居中留白, 与运行时 WorldLogic.FitTexture 采用同一方式.
func ArtRect() -> Rect2:
	# 以锚点为底边中心的立绘显示框.
	var _box := Rect2(
		anchor - Vector2(artSize.x * 0.5, artSize.y) * canvasScale,
		artSize * canvasScale)
	if texture == null or texture.get_height() <= 0:
		return _box
	# 贴图原始尺寸.
	var _tex := texture.get_size()
	if _tex.x <= 0.0 or _tex.y <= 0.0:
		return _box
	# 贴图与立绘框之间取较小的缩放比例.
	var _fit := minf(_box.size.x / _tex.x, _box.size.y / _tex.y)
	# 贴图实际绘制的尺寸.
	var _drawn := _tex * _fit
	# 贴图按比例居中放进框内的实际矩形.
	var _rect := Rect2(_box.position + (_box.size - _drawn) * 0.5, _drawn)
	# 与运行时采用同一方式, 贴图底部那几行全透明不算画面, 按框底边锚会把立绘顶得浮在格子上方.
	# 这里把矩形整体下移"透明底边"那截, 看得见的底边才压在格心, 运行时 Sprite 下移同一值.
	var _shift := Vector2(0.0, INTERACTSHAPES.VisibleBottomRatio(texture) * _drawn.y)
	_shift += artOffset * canvasScale
	return Rect2(_rect.position + _shift, _rect.size)


# 格坐标换算成显示立绘矩形内的 UV 坐标.
func UvOfCell(cell: Vector2) -> Vector2:
	# 当前立绘矩形, 用来把格中心换算成 UV.
	var _rect := ArtRect()
	if _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return Vector2(0.5, 1.0)
	return (CellCenterF(cell) - _rect.position) / _rect.size


# 立绘 UV 坐标换算成格空间浮点坐标.
func CellOfUv(uv: Vector2) -> Vector2:
	# 当前立绘矩形, 用来把 UV 换算回格空间.
	var _rect := ArtRect()
	return CellSpaceAt(_rect.position + uv * _rect.size)


## 屏幕坐标转换为格空间浮点坐标, 不取整.
func CellSpaceAt(pos: Vector2) -> Vector2:
	if canvasScale <= 0.0:
		return Vector2.ZERO
	# 相对锚点的位移除以画布缩放.
	var _d := (pos - anchor) / canvasScale
	# 横轴方向分量.
	var _u := _d.x / (TILE.x * 0.5)
	# 纵轴方向分量.
	var _v := _d.y / (TILE.y * 0.5)
	return Vector2((_u + _v) * 0.5, (_v - _u) * 0.5)


# 鼠标位置对应的格子, 缩放无效时返回哨兵格.
func CellAt(pos: Vector2) -> Vector2i:
	if canvasScale <= 0.0:
		return Vector2i(100000, 100000)
	# 鼠标位置换算到格空间浮点坐标.
	var _space := CellSpaceAt(pos)
	return Vector2i(roundi(_space.x), roundi(_space.y))


# 画布输入入口, 处理平移, 调半径, 拖点, 缩放和左右键绘制.
func _gui_input(event: InputEvent) -> void:
	# 拖拽平移优先, 且不要求立绘已加载.
	if event is InputEventMouseMotion and panning:
		# 在画布外松开中键时收不到 release, 用按键状态兜底, 避免视图一直跟着鼠标跑.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			panning = false
			mouse_default_cursor_shape = Control.CURSOR_CROSS
		else:
			# 正在拖拽平移时的鼠标移动量.
			var _drag := event as InputEventMouseMotion
			pan = panOrigin + (_drag.position - panStart)
			UpdateGeometry()
			accept_event()
			return
	# Alt 加拖拽调半径, 优先于拖点和画笔, 实时跟手.
	if event is InputEventMouseMotion and resizingRange:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			resizingRange = false
		else:
			ApplyRangeFromScreen((event as InputEventMouseMotion).position, resizingTarget)
			accept_event()
			return
	# 拖交互点, 任何刷子下都优先于画笔, 用来精确对焦.
	if event is InputEventMouseMotion and draggingPoint:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			draggingPoint = false
			draggingTarget = ""
		else:
			SetPointAt((event as InputEventMouseMotion).position, draggingTarget)
			accept_event()
			return
	if event is InputEventMouseButton:
		# 当前处理的鼠标按钮事件.
		var _mouse := event as InputEventMouseButton
		if _mouse.pressed and (_mouse.button_index == MOUSE_BUTTON_WHEEL_UP or _mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			# 吃掉滚轮, 避免外层 ScrollContainer 同时滚动表单.
			var _factor := ZOOM_STEP if _mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
			SetZoom(zoom * _factor)
			accept_event()
			return
		# 中键负责拖拽平移, 双击则复位视图.
		if _mouse.button_index == MOUSE_BUTTON_MIDDLE:
			if _mouse.pressed:
				if _mouse.double_click:
					ResetView()
				else:
					# 按住中键开始平移并记录起点, 松开后恢复十字光标.
					panning = true
					panStart = _mouse.position
					panOrigin = pan
					mouse_default_cursor_shape = Control.CURSOR_DRAG
			else:
				panning = false
				mouse_default_cursor_shape = Control.CURSOR_CROSS
			accept_event()
			return
	# 没有贴图时后续鼠标交互直接返回.
	if texture == null:
		return
	if event is InputEventMouseMotion:
		# 当前处理的鼠标移动事件.
		var _motion := event as InputEventMouseMotion
		# 左键在画布外松开时 painting 状态会卡住, 之后动一下鼠标就一路擦/画, 这里兜底复位.
		if painting and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			painting = false
			lastPaint = Vector2i(100000, 100000)
		# 鼠标移动后所在的格子.
		var _cell := CellAt(_motion.position)
		if _cell != hover:
			hover = _cell
			queue_redraw()
		# 悬到交互点上给手型, 提示可以按住拖.
		var _wantCursor := Control.CURSOR_POINTING_HAND if not GrabbablePointAt(_motion.position).is_empty() else Control.CURSOR_CROSS
		if mouse_default_cursor_shape != _wantCursor:
			mouse_default_cursor_shape = _wantCursor
		if painting:
			PaintLine(lastPaint, _cell)
		return
	if event is InputEventMouseButton:
		# 当前处理的鼠标按钮事件.
		var _button := event as InputEventMouseButton
		# 鼠标按钮事件里的本地位置.
		var _pos := _button.position
		if _button.button_index == MOUSE_BUTTON_LEFT:
			if _button.pressed:
				# Alt 加左键, 拖拽实时改半径. 按下只锁定目标, 移动才生效, 避免按下瞬间跳变.
				if _button.alt_pressed:
					resizingRange = true
					resizingTarget = ResizeTargetAt(_pos)
					accept_event()
					return
				# 先看是不是点在某个点上, 按住就能拖动对焦, 不必切模式.
				# 但只有点/半径刷子才抢这一下, 障碍/通道/清空格子要让点击落到底下那格.
				var _grabbed := GrabbablePointAt(_pos)
				if not _grabbed.is_empty():
					draggingPoint = true
					draggingTarget = _grabbed
					return
				if mode == Mode.POINT:
					# 交互点按鼠标精确位置放, 不吸附格子中心.
					SetPointAt(_pos)
					return
				# 进入连续绘制状态, 从当前格开始刷并记录上一格.
				painting = true
				lastPaint = CellAt(_pos)
				Paint(lastPaint)
			else:
				# 松开左键时复位调半径, 拖点, 连续绘制和上一格状态.
				resizingRange = false
				draggingPoint = false
				draggingTarget = ""
				painting = false
				lastPaint = Vector2i(100000, 100000)
			return
		# 右键按下时擦除鼠标位置对应的格.
		if _button.button_index == MOUSE_BUTTON_RIGHT and _button.pressed:
			Erase(CellAt(_pos))


# 沿直线把起点到终点之间的格子依次刷一遍.
func PaintLine(from: Vector2i, to: Vector2i) -> void:
	if from == to or from.x == 100000:
		Paint(to)
		return
	# 两个格坐标之间需要走的步数.
	var _steps := maxi(absi(to.x - from.x), absi(to.y - from.y))
	# 从起点到终点逐步插值, 避免快速拖动漏格.
	for _i in range(1, _steps + 1):
		# 当前插值比例, 0 到 1 之间.
		var _t := float(_i) / float(_steps)
		Paint(Vector2i(
			roundi(lerpf(float(from.x), float(to.x), _t)),
			roundi(lerpf(float(from.y), float(to.y), _t))))
	lastPaint = to


# 按当前刷子处理一格, 分别分派给半径, 清格, 点, 门, 通道或障碍.
func Paint(cell: Vector2i) -> void:
	if cell.x == 100000:
		return
	# 半径刷子, 清格刷子, 点刷子和门刷子直接分派处理.
	if mode == Mode.RANGE_OUTER or mode == Mode.RANGE_INNER:
		PaintRange(cell)
		return
	if mode == Mode.CLEAR_CELL:
		ClearCell(cell)
		return
	if mode == Mode.POINT:
		# 走 SetPoint 按格中心落点, 鼠标点击路径则用 SetPointAt 传精确位置.
		SetPoint(Vector2(cell))
		return
	if mode == Mode.DOOR:
		SetDoor(cell)
		return
	# 记录这次绘制是否真的改动了格子数据.
	var _changed := false
	if mode == Mode.PASSAGE:
		passageTouched = true
		# 通道替换同格障碍, 点可以跟通道重叠, 不动.
		if blocked.has(cell):
			blocked.erase(cell)
			_changed = true
		if not passage.has(cell):
			passage[cell] = true
			_changed = true
	else:
		blocksTouched = true
		# 障碍盖到点/通道, 把同格的点/通道清掉, 三类格子不再共存.
		if passage.has(cell):
			passage.erase(cell)
			_changed = true
		# 清掉同格的可交互点与障碍重复项.
		if point is Vector2i and point == cell:
			point = null
			_changed = true
		if not blocked.has(cell):
			blocked[cell] = true
			_changed = true
	# 格子数据没有变化就不发信号, 有变化才通知面板并重绘.
	if not _changed:
		return
	ShapeEdited.emit()
	queue_redraw()


# 右键擦除当前刷子对应的一格, 或把半径刷子清零.
func Erase(cell: Vector2i) -> void:
	if cell.x == 100000:
		return
	if mode == Mode.RANGE_OUTER or mode == Mode.RANGE_INNER:
		EraseRange()
		return
	if mode == Mode.CLEAR_CELL:
		ClearCell(cell)
		return
	# 按刷子分别擦除门, 点, 通道或障碍, 擦不到就返回.
	if mode == Mode.DOOR:
		if not (door is Vector2) 				or Vector2i(roundi((door as Vector2).x), roundi((door as Vector2).y)) != cell:
			return
		door = null
	# 点刷子只擦可交互点.
	elif mode == Mode.POINT:
		if not (point is Vector2i) or point != cell:
			return
		point = null
	elif mode == Mode.PASSAGE:
		if not passage.has(cell):
			return
		# 通道刷子只擦通道格, 障碍刷子只擦障碍格, 有改动才通知面板.
		passageTouched = true
		passage.erase(cell)
	else:
		if not blocked.has(cell):
			return
		blocksTouched = true
		blocked.erase(cell)
	ShapeEdited.emit()
	queue_redraw()


## 半径刷子, 点格子就是把半径设成该格到交互点的屏幕像素距离 / (TILE.y/2).
## 与画布上画的像素圆, 运行时以点为圆心的像素判定采用同一规则; 不再用格空间欧氏距离.
func PaintRange(cell: Vector2i) -> void:
	# 外圈刷子走外圈半径, 否则走内圈半径.
	var _isOuter := mode == Mode.RANGE_OUTER
	# 外圈调交互点, 内圈调点击点.
	var _targetName := "point" if _isOuter else "clickPoint"
	# 取当前刷子对应圆心的落点.
	var _originValue: Variant = point if _isOuter else clickPoint
	if not (_originValue is Vector2):
		# 还没有这个点, 这一下先落点, 半径沿用当前值, 之后再点格子按距离调.
		SetPoint(Vector2(cell), _targetName)
		return
	# 点在交互点自己那格不是清零操作, 用户只是点到了点上.
	# 真正清零只留右键, 避免保存后半径莫名变成 0, 用户 11 月 5 日复报.
	var _originCell := Vector2i(roundi((_originValue as Vector2).x), roundi((_originValue as Vector2).y))
	if _originCell == cell:
		return
	# 目标格中心到交互点的屏幕像素距离.
	var _px := CellCenterF(Vector2(cell)).distance_to(CellCenterF(_originValue as Vector2))
	if _px <= 0.5:
		return
	# 以 44 像素一格为基准换算像素距离到格数, 避免除零.
	var _scalar := maxf(0.001, TILE.y * 0.5 * canvasScale)
	SetRange(_isOuter, _px / _scalar)


## Alt 加拖拽, 半径跟鼠标实时变, 保留 0.1 格精度.
func ApplyRangeFromScreen(screenPos: Vector2, target: String) -> void:
	# clickPoint 以外的目标都按外圈处理.
	var _isOuter := target != "clickPoint"
	# 当前要调半径的圆心, 没有这个点就直接返回.
	var _center: Variant = point if _isOuter else clickPoint
	if not (_center is Vector2):
		return
	# 鼠标位置到圆心的屏幕像素距离.
	var _px := screenPos.distance_to(CellCenterF(_center as Vector2))
	# 以 44 像素一格为基准换算像素距离到格数, 避免除零.
	var _scalar := maxf(0.001, TILE.y * 0.5 * canvasScale)
	SetRange(_isOuter, _px / _scalar)


## 这次要调哪个圈的半径, 按下的位置贴哪个点就调哪个, 否则跟当前刷子走.
func ResizeTargetAt(pos: Vector2) -> String:
	# 鼠标按在点上就调那个点对应的圈, 否则按当前刷子选外圈或内圈.
	var _grabbed := NearestPointAt(pos)
	if not _grabbed.is_empty():
		return _grabbed
	return "clickPoint" if mode == Mode.RANGE_INNER else "point"


# 设置外圈或内圈半径, 对齐到 0.1 格后通过信号通知面板.
func SetRange(isOuter: bool, value: float) -> void:
	# 半径限制在 0 以上并保留 0.1 格精度.
	var _clamped := maxf(0.0, snappedf(value, 0.1))
	# 当前同名半径, 值没变就不发信号.
	var _current := interactRange if isOuter else clickRange
	if is_equal_approx(_current, _clamped):
		return
	# 只更新变化的那一圈半径并发信号, 最后重绘画布.
	if isOuter:
		interactRange = _clamped
		RangeEdited.emit("interactRange", _clamped)
	else:
		clickRange = _clamped
		RangeEdited.emit("clickRange", _clamped)
	queue_redraw()


## 右键, 把当前刷子的半径清零.
func EraseRange() -> void:
	# 外圈刷子对应外圈半径, 否则是内圈半径.
	var _isOuter := mode == Mode.RANGE_OUTER
	# 当前半径, 用来判断是否真的发生变化.
	var _current := interactRange if _isOuter else clickRange
	if is_zero_approx(_current):
		return
	# 把对应半径清零并发信号, 最后重绘画布.
	if _isOuter:
		interactRange = 0.0
		RangeEdited.emit("interactRange", 0.0)
	else:
		clickRange = 0.0
		RangeEdited.emit("clickRange", 0.0)
	queue_redraw()
