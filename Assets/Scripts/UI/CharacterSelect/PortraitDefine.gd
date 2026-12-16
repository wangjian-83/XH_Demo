extends RefCounted

# 选人与存档列表头像格的表现参数: 立绘整图加圆角遮罩窗口, 参数按各立绘头部实测 .

# 格子高度 .
const CELL_HEIGHT := 104.85

# 角色 tag 到表现参数 .
const BY_HERO := {
	# 剑客头像裁剪与偏移参数 .
	"剑客": {
		"tex": "res://Assets/Resources/Texture/units/swordsmanMale.webp",
		"texPx": Vector2(256, 341),
		"clip": Vector4(78.59, 27.7, 168.41, 94.3),
		"radius": 5.28,
		"offsets": Vector4(-116.99, -39.94, 270.63, 476.38),
	},
	# 蚌精头像裁剪与偏移参数 .
	"蚌精": {
		"tex": "res://Assets/Resources/Texture/units/clamSpirit.webp",
		"texPx": Vector2(384, 512),
		"clip": Vector4(140.18, 138.7, 271.82, 236.31),
		"radius": 7.74,
		"offsets": Vector4(-142.83, -141.3, 253.9, 387.67),
	},
	# 狐灵头像裁剪与偏移参数 .
	"狐灵": {
		"tex": "res://Assets/Resources/Texture/units/foxSpirit.webp",
		"texPx": Vector2(384, 512),
		"clip": Vector4(110.81, 65.83, 223.19, 149.17),
		"radius": 6.61,
		"offsets": Vector4(-132.1, -77.67, 332.62, 541.95),
	},
}


# 按 tag 取表现参数 .
static func ForHero(heroTag: String) -> Dictionary:
	# 规整 tag 后查表 .
	var _key := heroTag.strip_edges()
	if BY_HERO.has(_key):
		return BY_HERO[_key]
	return {}
