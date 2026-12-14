class_name CardArt
## 卡牌的图：取卡图、效果牌的卡图的唯一入口（皮肤接在这里：按这张卡用着的皮肤取图），带缓存的纹理；卡图背景的着色器参数（卡面、装备框、头像共用）；
## 还没有卡图时的占位。卡面怎么画在 CardFace。

const BACKGROUND_SHADER := preload("res://scenes/components/card/card_background.gdshader")
## 背景：未知的牌的底色；装备按星级的底色（下标是星级）；5★ 装备是彩虹
const UNKNOWN_BG := Color("4a5476")
const EQUIP_BG: Array[Color] = [Color(), Color("4b525e"), Color("7c5a32"), Color("4d6a90"), Color("8c6a12"), Color("5a3d93")]
const PRISM_BACKGROUND: Array[Color] = [Color("6a3fb0"), Color("2f6fb8"), Color("2aa58a"), Color("b8962e"), Color("b04a8a")]
## 还没有卡图时的种族图标、虚线六边形
const PLACEHOLDER := Color(1, 1, 1, 0.35)

## 画过的纹理：绘制命令只记纹理的 RID，要一直持有引用，否则 _draw 结束后纹理被释放，画出来是白块
static var _textures := {}


## 卡图的纹理（觉醒牌用原卡的）：这张卡有用着的皮肤（SkinDB.using）就是皮肤的图；还没有卡图时返回 null
## （卡面上画淡显的种族图标或虚线六边形）
static func art(id: String) -> Texture2D:
	return skin_art(id, SkinDB.using(CardDB.base_id(id)))


## 指定皮肤的卡图（图鉴里看皮肤）：skin 是皮肤的 id，"" 是原版
static func skin_art(id: String, skin: String) -> Texture2D:
	var path := SkinDB.art_path(skin) if skin else "res://assets/cards/%s.png" % CardDB.base_id(id)
	return cached_texture(path) if ResourceLoader.exists(path) else null


## 效果牌的卡图：卡包的在 assets/items/（仓库外画的），别的在 assets/ui/items/（just art 生成）；都没有时是 null
static func item_art(id: String) -> Texture2D:
	for path in ["res://assets/items/%s.png" % id, "res://assets/ui/items/%s.png" % id]:
		if ResourceLoader.exists(path):
			return cached_texture(path)
	return null


## 带缓存地加载纹理：在 _draw 里画的纹理都要用它取（见 _textures）
static func cached_texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]


## 还没有卡图：角色画第一种族的大图标，装备画虚线六边形（按 48 格的图标画），都淡显；size 是边长
static func draw_placeholder(canvas: CanvasItem, data: Dictionary, center: Vector2, size: float) -> void:
	if data.type == "character":
		var icon := cached_texture("res://assets/ui/icons/%s.png" % CardDB.sorted_races(data.races)[0])
		canvas.draw_texture_rect(icon, Rect2(center - Vector2.ONE * size / 2, Vector2.ONE * size), false, PLACEHOLDER)
		return
	var points := [Vector2(24, 3), Vector2(42, 13.5), Vector2(42, 34.5), Vector2(24, 45), Vector2(6, 34.5), Vector2(6, 13.5)]
	points = points.map(func(p): return center + (p - Vector2(24, 24)) * size / 48)
	for i in points.size():
		canvas.draw_dashed_line(points[i], points[(i + 1) % points.size()], PLACEHOLDER, 2.5 * size / 48, 5 * size / 48)


## 未知的牌的背景：灰蓝色的径向渐变（头像也用）
static func apply_unknown_background(shader: ShaderMaterial, size: Vector2, radius: float) -> void:
	shader.shader = BACKGROUND_SHADER
	shader.set_shader_parameter("size", size)
	shader.set_shader_parameter("radius", radius)
	shader.set_shader_parameter("mode", 0)
	shader.set_shader_parameter("mid_stop", 0.4)
	shader.set_shader_parameter("count", 3)
	var colors := _radial(UNKNOWN_BG, 0.3, 0.08)
	colors.resize(5)
	shader.set_shader_parameter("colors", PackedColorArray(colors))


## 设置背景着色器（card_background.gdshader）的参数；装备框、关卡里的头像也用。radius 等于边长一半时是圆
static func apply_background(shader: ShaderMaterial, character: Dictionary, equipment: Dictionary, size: Vector2, radius: float) -> void:
	shader.shader = BACKGROUND_SHADER
	shader.set_shader_parameter("size", size)
	shader.set_shader_parameter("radius", radius)
	var colors: Array[Color] = []
	var mode := 0
	if character:
		colors.assign(CardDB.sorted_races(character.races).map(func(r): return CardFace.RACE_COLORS[r].lerp(Color.WHITE, 0.12)))
		if colors.size() == 1:
			colors = _radial(colors[0], 0.4, 0.1)
			shader.set_shader_parameter("mid_stop", 0.4)
		else:
			mode = 1
			shader.set_shader_parameter("solid", 1 - 1 / 2.2)
			shader.set_shader_parameter("start_angle", -180.0 / colors.size())
	elif equipment.star == 5:
		mode = 1
		colors = PRISM_BACKGROUND.duplicate()
		shader.set_shader_parameter("solid", 0.0)
		shader.set_shader_parameter("start_angle", 0.0)
	else:
		colors = _radial(EQUIP_BG[equipment.star], 0.45, 0.15)
		shader.set_shader_parameter("mid_stop", 0.45)
	shader.set_shader_parameter("mode", mode)
	shader.set_shader_parameter("count", colors.size())
	colors.resize(5)
	shader.set_shader_parameter("colors", PackedColorArray(colors))


## 径向渐变的三个颜色：中心、中段（各混一些白）、边缘（混一些暗色）
static func _radial(base: Color, center_white: float, mid_white: float) -> Array[Color]:
	return [base.lerp(Color.WHITE, center_white), base.lerp(Color.WHITE, mid_white), base.lerp(CardFace.DARK, 0.25)]
