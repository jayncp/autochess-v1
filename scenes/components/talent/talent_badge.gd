class_name TalentBadge
extends Control
## 天赋的图标（docs/plans/adventure-mvp-ui.md 4.4，样稿 mockups/adventure/talent_cards_*.png）：八角徽章，外圈是品质的材质
## （1 银、2 金、3 彩），里面是类别的图形；素材 assets/ui/talents/<类别>_<品质>.png（just art，四周留了阴影和光晕的空）。
## 还没拿到的天赋画成"座"：虚线八角，里面写第几回合来；这一回合要选的金色、发亮。
## 天赋卡、左下角的牌子、概况、结算页、入口都用：当控件用（talent 为空时画座），或者直接画在别的控件上（draw、draw_seat）。
## 大小一律指八角的大小。

## 素材里八角占的比例（64 网格四周各留 8）
const ART_SCALE := 80.0 / 64.0
const GOLD := Color("ffd98a")
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")

## 天赋的 id；空的是座
var talent := ""
## 座：第几回合来、是不是这一回合要选的
var round_ := 0
var now := false

## 座发亮用的一团光（白的，按颜色调）
static var _glow: GradientTexture2D
static var _textures := {}


static func _static_init() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 1])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1, 0.5)


## 一个徽章（talent 为空时是第 round_ 回合的座），八角 size 见方
static func make(talent_: String, size_: float, round__ := 0, now_ := false) -> TalentBadge:
	var badge := TalentBadge.new()
	badge.talent = talent_
	badge.round_ = round__
	badge.now = now_
	badge.custom_minimum_size = Vector2.ONE * size_
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	return badge


## 这条天赋的徽章图（按它的类别、品质）。留着引用：画的时候只记 RID，图被释放了就画成白块
static func texture(id: String) -> Texture2D:
	var info := TalentDB.talent(id)
	var key := "%s_%d" % [info.category, int(info.quality)]
	if not _textures.has(key):
		_textures[key] = load("res://assets/ui/talents/%s.png" % key)
	return _textures[key]


## 画一个徽章：中心 center，八角 size 见方
static func draw(canvas: CanvasItem, id: String, center: Vector2, size_: float) -> void:
	var s := size_ * ART_SCALE
	canvas.draw_texture_rect(texture(id), Rect2(center - Vector2.ONE * s / 2, Vector2.ONE * s), false)


## 画一个座：虚线八角，里面写第几回合；now 是这一回合要选的（金色、发亮）
static func draw_seat(canvas: CanvasItem, center: Vector2, size_: float, round__: int, now_: bool) -> void:
	var r := size_ / 2
	var points := PackedVector2Array()
	for i in 8:
		var angle := PI / 8 + i * TAU / 8
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	if now_:
		canvas.draw_texture_rect(_glow, Rect2(center - Vector2.ONE * size_, Vector2.ONE * size_ * 2), false, Color(1, 0.85, 0.5, 0.55))
		canvas.draw_colored_polygon(points, Color(0.3, 0.21, 0.06, 0.95))
		points.append(points[0])
		canvas.draw_polyline(points, GOLD, 2, true)
	else:
		canvas.draw_colored_polygon(points, Color(0.02, 0.03, 0.08, 0.5))
		for i in 8:
			canvas.draw_dashed_line(points[i], points[(i + 1) % 8], Color(GOLD, 0.55), 1.5, 3)
	var text := str(round__)
	var font_size := roundi(size_ * 0.42)
	var width := SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var color := Color("ffe7a8") if now_ else Color(1, 1, 1, 0.75)
	canvas.draw_string(SANS_BOLD, Vector2(center.x - width / 2, center.y + (SANS_BOLD.get_ascent(font_size) - SANS_BOLD.get_descent(font_size)) / 2),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if talent:
		draw(self, talent, size / 2, s)
	else:
		draw_seat(self, size / 2, s, round_, now)
