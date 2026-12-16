extends RefCounted

# 角色头像: 把全身立绘裁成方形上半身, 卡池/队伍槽/名片/物品卡共用 .
# 用 ImageTexture 保证遮罩 shader 的 UV 稳定在 0 到 1 .

# 裁图边长占原图宽度比例 .
const CROP_SIZE := 0.55
# 方形头像覆盖目录 .
const AVATAR_DIR := "art/units/avatars/"

# 立绘路径到头像的缓存 .
static var cache: Dictionary = {}


# 物品格用图, 角色卡按 merge_key 找立绘, 其余用物品图标 .
static func ItemTexture(assets, data, itemDef: Dictionary) -> Texture2D:
	if str(itemDef.get("category", "")) == "character" and data != null:
		# 合并后的英雄定义 .
		var _heroDef: Dictionary = data.Hero(str(itemDef.get("mergeKey", "")))
		if not _heroDef.is_empty():
			# 英雄头像贴图 .
			var _portrait := Texture(assets, _heroDef)
			if _portrait != null:
				return _portrait
	return assets.LoadIcon(str(itemDef.get("icon", "")))


# 取角色方形头像, 优先覆盖图, 否则自动裁切 .
static func Texture(assets, heroDef: Dictionary) -> Texture2D:
	# 全身立绘资源路径 .
	var _spritePath := str(heroDef.get("sprite", ""))
	if _spritePath.is_empty():
		return null
	if cache.has(_spritePath):
		return cache[_spritePath] as Texture2D
	# 预生成方形头像路径 .
	var _avatarPath := AVATAR_DIR + _spritePath.get_file().get_basename() + ".webp"
	# 预生成头像贴图 .
	var _avatar: Texture2D = assets.LoadTexture(_avatarPath)
	if _avatar != null:
		cache[_spritePath] = _avatar
		return _avatar
	# 立绘原图贴图 .
	var _source: Texture2D = assets.LoadTexture(_spritePath)
	if _source == null:
		return null
	# 立绘图像 .
	var _image := _source.get_image()
	if _image == null:
		return null
	# 原图宽度 .
	var _width := _image.get_width()
	# 原图高度 .
	var _height := _image.get_height()
	if _width <= 0 or _height <= 0:
		return null
	# 裁切方形边长 .
	var _cropSize := maxi(1, int(float(_width) * CROP_SIZE))
	# 图像有效内容矩形 .
	var _used := _image.get_used_rect()
	# 内容顶部, 无内容从零起 .
	var _contentTop := _used.position.y if _used.size.y > 0 else 0
	@warning_ignore("integer_division")
	# 水平居中裁切起点 .
	var _x := clampi((_width - _cropSize) / 2, 0, maxi(0, _width - _cropSize))
	# 纵向从内容顶部起裁 .
	var _y := clampi(_contentTop, 0, maxi(0, _height - _cropSize))
	# 裁出的方形图像 .
	var _cropped := _image.get_region(Rect2i(_x, _y, _cropSize, _cropSize))
	if _cropped == null:
		return null
	# 生成并缓存的头像贴图 .
	var _texture := ImageTexture.create_from_image(_cropped)
	cache[_spritePath] = _texture
	return _texture
