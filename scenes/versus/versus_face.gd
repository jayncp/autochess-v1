class_name VersusFace
extends Control
## 多人的头像（样稿 mockups/versus/colors.png）：一张卡图（或皮肤）裁成圆，外面一圈座位的颜色。圈的弧长是生命（从正上方顺时针，少掉的是黑的）；
## 镜像是紫圈、图上蒙一层紫色；出局、没回来的整个变灰变暗。没有座位的人（观战的）是灰蓝的细圈（plain）。
## 都在 _draw 里画（图按圆形的多边形贴上去），一屏放几十个也不重。点了做什么由放它的地方接 gui_input。

const PLAIN := Color("8a93ad")
const SIDES := 48
const GRAY_SHADER := preload("res://scenes/versus/gray.gdshader")

## 头像：角色卡的 id，或者皮肤的 id
var avatar := ""
var color := PLAIN
## 圈画多长（0–1）
var part := 1.0
var mirror := false
var plain := false
var gone := false:
	set(value):
		if value != gone:
			gone = value
			material = gray() if gone else null

static var _backs := {}


## size_ 是直径；seat 是第几个座位（-1 是没有座位的人）；life 是生命（100 是满的，null 是不表示生命、画满）
static func make(avatar_: String, size_: float, seat: int, life: Variant = null, mirror_ := false, gone_ := false) -> VersusFace:
	var face := VersusFace.new()
	face.custom_minimum_size = Vector2.ONE * size_
	face.size_flags_vertical = SIZE_SHRINK_CENTER
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.show_face(avatar_, seat, life, mirror_, gone_)
	return face


func show_face(avatar_: String, seat: int, life: Variant = null, mirror_ := false, gone_ := false) -> void:
	avatar = avatar_
	plain = seat < 0
	mirror = mirror_
	color = PLAIN if plain else (UiStyle.MIRROR if mirror else UiStyle.SEATS[seat])
	part = 1.0 if life == null else clampf(life / 100.0, 0, 1)
	gone = gone_
	queue_redraw()


## 头像的图：皮肤的、角色卡的原画（不跟着自己用着的皮肤换）；认不得的是 null
static func art(id: String) -> Texture2D:
	if SkinDB.has(id):
		return CardArt.cached_texture(SkinDB.art_path(id))
	return CardArt.skin_art(id, "") if CardDB.has(id) else null


func _draw() -> void:
	var s := minf(size.x, size.y)
	var center := size / 2
	var r := s * (0.46 if plain else 0.39)
	draw_circle(center + Vector2(0, s * 0.02), s / 2, Color(0, 0, 0, 0.45), true, -1, true)
	var circle := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SIDES:
		var p := Vector2.from_angle(TAU * i / SIDES) * r
		circle.append(center + p)
		uv.append(p / (2 * r) + Vector2(0.5, 0.5))
	draw_polygon(circle, [Color.WHITE], uv, _back(color))
	var image := art(avatar)
	if image:
		# 图高是圆的 96%，顶上空 6%，左右居中
		var side := 2 * r * 0.96
		var corner := center + Vector2(-side / 2, -r + 2 * r * 0.06)
		var points := PackedVector2Array()
		for p in circle:
			points.append((p - corner) / side)
		draw_polygon(circle, [Color(0.75, 0.7, 0.85) if mirror else Color.WHITE], points, image)
	if mirror:
		draw_colored_polygon(circle, Color(0.45, 0.2, 0.92, 0.5))
	draw_arc(center, r, 0, TAU, SIDES, Color.BLACK, maxf(2.0, s * 0.03), true)
	if plain:
		draw_arc(center, r + s * 0.02, 0, TAU, SIDES, color, maxf(1.5, s * 0.035), true)
		return
	draw_arc(center, s * 0.45, 0, TAU, SIDES, Color(0, 0, 0, 0.8), s * 0.1, true)
	if part > 0:
		draw_arc(center, s * 0.45, -PI / 2, -PI / 2 + TAU * part, maxi(8, roundi(SIDES * part)), color, s * 0.08, true)


## 圆里的底色：座位的颜色，中间亮、边上暗
static func _back(base: Color) -> GradientTexture2D:
	if not _backs.has(base):
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0, 1])
		gradient.colors = PackedColorArray([base.lerp(Color.WHITE, 0.1).lerp(Color("0a0c1c"), 0.35), base.lerp(Color("0a0c1c"), 0.7)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.35)
		texture.fill_to = Vector2(1, 0.75)
		_backs[base] = texture
	return _backs[base]


## 整个变灰的材质
static func gray() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = GRAY_SHADER
	return look
