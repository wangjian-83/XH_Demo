extends RefCounted

# 世界头顶名字标签层,给 NPC,玩家角色和精英怪挂名字,己方绿色,敌方红色,带深色描边 .

# 名字字号,屏幕像素,不随镜头缩放 .
const NAME_FONT_SIZE := 16
# 名字描边宽度,深色描边保证任何地形上都看得清 .
const NAME_OUTLINE_WIDTH := 4
# 名字标签的高度,屏幕像素,气泡层按这个名字带把气泡往上让位 .
const NAME_HEIGHT := 20.0
# 名字与头顶气泡之间的间隙,屏幕像素 .
const NAME_GAP := 3.0
# 人形棋子头顶锚点离 token 顶边的距离,与气泡层 NPC_HEAD_Y 同一条锚线 .
const HEAD_ANCHOR_Y := 34.0
# 怪物名字相对 token 顶边再抬起的距离,屏幕像素 .
const MONSTER_TOP_GAP := 2.0
# 己方名字颜色,绿色 .
const FRIEND_COLOR := Color(0.45, 1.0, 0.45, 1.0)
# 敌方名字颜色,红色 .
const ENEMY_COLOR := Color(1.0, 0.36, 0.32, 1.0)
# 名字描边颜色,深色 .
const OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.92)
# 名字标签层的节点名 .
const LAYER_NAME := "WorldNameTags"

# 地图根节点,名字层挂到它下面 .
var MapRoot: Node = null
# 回调,取当前镜头缩放倍数 .
var zoom: Callable
# 承载所有名字标签的控件层 .
var layer: Control = null
# 当前名字标签表,编号对应节点,文本缓存和阵营标记 .
var tags: Dictionary = {}


# 装配名字层,保存回调并创建独立控件层 .
func Setup(mapRoot: Node, zoom: Callable, layerZ: int) -> void:
	self.MapRoot = mapRoot
	self.zoom = zoom
	layer = Control.new()
	layer.name = LAYER_NAME
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = layerZ
	if self.MapRoot != null and is_instance_valid(self.MapRoot):
		self.MapRoot.add_child(layer)


# 每帧刷新名字标签,entries 每项含 key,token,name,enemy,kind,kind 分 human 与 monster .
func Tick(entries: Array) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	# 当前镜头缩放,取不到时按一倍处理 .
	var _zoom := float(zoom.call()) if zoom.is_valid() else 1.0
	# 缩放倒数,用来抵消镜头缩放 .
	var _inv := 1.0 / maxf(_zoom, 0.01)
	# 记录本帧仍然需要的名字编号 .
	var _seen: Dictionary = {}
	for _raw in entries:
		if not (_raw is Dictionary):
			continue
		# 当前名字条目 .
		var _entry: Dictionary = _raw
		# 条目的稳定编号 .
		var _key := str(_entry.get("key", ""))
		if _key.is_empty():
			continue
		# 名字所属的棋子节点 .
		var _token := _entry.get("token") as Control
		if _token == null or not is_instance_valid(_token):
			continue
		# 棋子不可见时不挂名字 .
		if not _token.visible:
			continue
		# 名字文本,空名字不挂 .
		var _nameText := str(_entry.get("name", "")).strip_edges()
		if _nameText.is_empty():
			continue
		_seen[_key] = true
		# 确保名字标签存在并同步文本与阵营 .
		var _mark := Ensure(_key, _nameText, bool(_entry.get("enemy", false)))
		if _mark.is_empty():
			continue
		# 名字标签节点 .
		var _label := _mark.get("node") as Label
		if _label == null or not is_instance_valid(_label):
			continue
		# 透明度跟着棋子走,迷雾淡入淡出时名字一起淡 .
		_label.modulate.a = clampf(_token.modulate.a, 0.0, 1.0)
		Place(_label, _token, str(_entry.get("kind", "human")), _inv)
	# 清理本帧没有再出现的旧名字 .
	for _rawKey in tags.keys():
		if not _seen.has(str(_rawKey)):
			Drop(str(_rawKey))


# 确保某个编号有名字标签,文本或阵营变了就改属性 .
func Ensure(key: String, nameText: String, enemy: bool) -> Dictionary:
	# 按编号取现有名字记录 .
	var _current: Variant = tags.get(key, null)
	if _current is Dictionary:
		# 当前名字记录 .
		var _mark: Dictionary = _current
		# 当前名字标签节点 .
		var _label := _mark.get("node") as Label
		if _label != null and is_instance_valid(_label):
			if str(_mark.get("name", "")) != nameText:
				_label.text = nameText
				_label.size = _label.get_minimum_size()
				_label.pivot_offset = Vector2(_label.size.x * 0.5, _label.size.y)
				_mark["name"] = nameText
			if bool(_mark.get("enemy", false)) != enemy:
				_label.add_theme_color_override("font_color", ENEMY_COLOR if enemy else FRIEND_COLOR)
				_mark["enemy"] = enemy
			return _mark
		tags.erase(key)
	# 新建名字标签节点 .
	var _node := Label.new()
	_node.name = "NameTag"
	_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_node.text = nameText
	# 字号,颜色和深色描边 .
	_node.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	_node.add_theme_color_override("font_color", ENEMY_COLOR if enemy else FRIEND_COLOR)
	_node.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	_node.add_theme_constant_override("outline_size", NAME_OUTLINE_WIDTH)
	# 尺寸取文字最小尺寸,轴心取底边中点 .
	_node.size = _node.get_minimum_size()
	_node.pivot_offset = Vector2(_node.size.x * 0.5, _node.size.y)
	if layer != null and is_instance_valid(layer):
		layer.add_child(_node)
	# 记录节点,文本和阵营 .
	var _created := {"node": _node, "name": nameText, "enemy": enemy}
	tags[key] = _created
	return _created


# 把名字标签放到棋子头顶锚点,缩放反向抵消镜头缩放 .
func Place(label: Label, token: Control, kind: String, inv: float) -> void:
	if label == null or not is_instance_valid(label):
		return
	# 头顶锚点,怪物放在 token 顶边正中,人形人物放在头顶锚线上 .
	var _anchor := Vector2.ZERO
	if kind == "monster":
		_anchor = token.position + Vector2(token.size.x * 0.5, -MONSTER_TOP_GAP * inv)
	else:
		_anchor = token.position + Vector2(token.size.x * 0.5, HEAD_ANCHOR_Y)
	label.scale = Vector2(inv, inv)
	label.position = _anchor - label.pivot_offset


# 移除某个编号的名字标签节点 .
func Drop(key: String) -> void:
	# 按编号取现有名字记录 .
	var _mark: Variant = tags.get(key, null)
	if _mark is Dictionary:
		# 名字标签节点 .
		var _node := (_mark as Dictionary).get("node")
		if _node != null and is_instance_valid(_node):
			(_node as Node).queue_free()
	tags.erase(key)


# 清空全部名字标签并释放控件层 .
func Clear() -> void:
	for _rawKey in tags.keys():
		Drop(str(_rawKey))
	tags.clear()
	if layer != null and is_instance_valid(layer):
		layer.queue_free()
	layer = null
	MapRoot = null
