class_name Coin
## 金币（样稿 mockups/shop.js 的 coin）：金色圆币，浅色的内环，中间一枚菱形。价格、金币数、利息、卖出都用它。
## 直接画在给的 CanvasItem 上：一枚金币（draw）、压着价格的金币（draw_price）、金币后面一串字（draw_amount，amount_width 是它多宽）；
## 金币加数字的小控件（tag：强对手赢了另给的金币）。

const LIGHT := Color("fff6c8")
const MID := Color("ffd257")
const DARK := Color("b07410")
const EDGE := Color("6b4508")
const RING := Color(1, 0.953, 0.753, 0.7)
const MARK := Color("a8700f")
const MARK_EDGE := Color("7a4f06")
## 价格的数字（压在金币上）
const PRICE_TEXT := Color("3a2300")
## 买不起：数字变红
const POOR_TEXT := Color("ff9080")


## 在 canvas 上画一枚金币：center、半径 r；dim 是暗掉的（买不起、利息没到）；mark 为假时不画中间的菱形（上面要写数字）；
## fill 是只亮下面这一部分（0–1，利息的下一枚按进度从下往上涂，其余是暗的）
static func draw(canvas: CanvasItem, center: Vector2, r: float, dim := false, mark := true, fill := 1.0) -> void:
	canvas.draw_circle(center + Vector2(0, r * 0.12), r * 1.04, Color(0, 0, 0, 0.55))
	if fill < 1.0:
		_face(canvas, center, r, true, mark)
		if fill > 0:
			# 亮的部分：从下往上，用多边形裁出圆的下面一段
			var top := center.y + r - 2 * r * fill
			var points := PackedVector2Array()
			for i in 33:
				var a := PI * 2 * i / 32.0
				var p := center + Vector2(cos(a), sin(a)) * r
				points.append(Vector2(p.x, maxf(p.y, top)))
			canvas.draw_colored_polygon(points, MID)
			canvas.draw_arc(center, r, 0, TAU, 32, EDGE, maxf(1.0, r * 0.12), true)
		return
	_face(canvas, center, r, dim, mark)


static func _face(canvas: CanvasItem, center: Vector2, r: float, dim: bool, mark: bool) -> void:
	var tone := func(c: Color) -> Color:
		return Color(c.v * 0.42, c.v * 0.42, c.v * 0.42) if dim else c
	# 斜着的渐变：左上亮、右下深，用几圈同心圆近似
	canvas.draw_circle(center, r, tone.call(DARK))
	canvas.draw_circle(center - Vector2(r, r) * 0.1, r * 0.86, tone.call(MID))
	canvas.draw_circle(center - Vector2(r, r) * 0.3, r * 0.32, tone.call(MID.lerp(LIGHT, 0.6)))
	canvas.draw_arc(center, r, 0, TAU, 40, tone.call(EDGE), maxf(1.0, r * 0.12), true)
	canvas.draw_arc(center, r * 0.69, 0, TAU, 40, Color(tone.call(RING), RING.a), maxf(1.0, r * 0.08), true)
	if mark:
		var d := r * 0.45
		var diamond := PackedVector2Array([center + Vector2(0, -d), center + Vector2(d * 0.77, 0), center + Vector2(0, d), center + Vector2(-d * 0.77, 0)])
		canvas.draw_colored_polygon(diamond, tone.call(MARK))
		diamond.append(diamond[0])
		canvas.draw_polyline(diamond, tone.call(MARK_EDGE), maxf(1.0, r * 0.05), true)


## 金币上压一个数字（商店牌的价格）：poor 时金币灰、数字红
static func draw_price(canvas: CanvasItem, center: Vector2, r: float, value: int, poor := false) -> void:
	draw(canvas, center, r, poor, false)
	var size := roundi(r * 1.24)
	var text := str(value)
	var width := UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := center.y + (UiStyle.SANS_BOLD.get_ascent(size) - UiStyle.SANS_BOLD.get_descent(size)) / 2
	var color := POOR_TEXT if poor else PRICE_TEXT
	if poor:
		canvas.draw_string_outline(UiStyle.SANS_BOLD, Vector2(center.x - width / 2, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, roundi(r * 0.12)), Color.BLACK)
	canvas.draw_string(UiStyle.SANS_BOLD, Vector2(center.x - width / 2, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## "金币 + 数字"：画在 canvas 上，左边是金币；返回占的宽
static func draw_amount(canvas: CanvasItem, left_center: Vector2, r: float, text: String, font_size: int, color: Color, dim := false, font: Font = UiStyle.SANS_BOLD) -> float:
	draw(canvas, left_center + Vector2(r, 0), r, dim)
	var x := left_center.x + 2 * r + r * 0.3
	var baseline := left_center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	canvas.draw_string_outline(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	canvas.draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return 2 * r + r * 0.3 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


static func amount_width(r: float, text: String, font_size: int, font: Font = UiStyle.SANS_BOLD) -> float:
	return 2 * r + r * 0.3 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## 金币加数字的小控件（强对手赢了另给的金币：对手那一行、选对手、战斗结束、对局记录）：半径 r、字号 font_size，dim 是灰掉的（没拿到），
## plus 是写成"+N"（没赢的补偿）
static func tag(amount: int, r: float, font_size: int, dim := false, plus := false) -> Control:
	var text := ("+%d" if plus else "%d") % amount
	var box := Control.new()
	box.name = "Gold"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(amount_width(r, text, font_size) + 4, maxf(2 * r, font_size) + 4)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.draw.connect(func(): draw_amount(box, Vector2(1, box.size.y / 2), r, text, font_size, MID.lerp(LIGHT, 0.5)))
	if dim:
		box.modulate = Color(0.55, 0.55, 0.6, 0.8)
	return box
