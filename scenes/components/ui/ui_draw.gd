class_name UiDraw
## 代码里画界面的几个共用的小函数：一行字居中、菱形、虚线圆角框；没做成时抖一下。

## 一行字的中心放在 center（可以带描边）
static func centered(canvas: CanvasItem, font: Font, text: String, center: Vector2, font_size: int, color: Color, outline := Color(0, 0, 0, 0)) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := Vector2(center.x - width / 2, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2)
	if outline.a > 0:
		canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, outline)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 实心的菱形：中心 center，r 是中心到顶点的距离
static func diamond(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0), center + Vector2(0, r), center + Vector2(-r, 0)]), color)


## 虚线圆角框：四条边画虚线，四个角画实线圆弧（拖动的区域、卡位、买走的格子、删空的天赋位置）
static func dashed_rect(canvas: CanvasItem, rect: Rect2, color: Color, width: float, radius: float) -> void:
	var r := radius
	var a := rect.position
	var b := rect.end
	for edge in [[Vector2(a.x + r, a.y), Vector2(b.x - r, a.y)], [Vector2(b.x, a.y + r), Vector2(b.x, b.y - r)],
			[Vector2(b.x - r, b.y), Vector2(a.x + r, b.y)], [Vector2(a.x, b.y - r), Vector2(a.x, a.y + r)]]:
		canvas.draw_dashed_line(edge[0], edge[1], color, width, 7.0)
	for corner in [[Vector2(a.x + r, a.y + r), PI], [Vector2(b.x - r, a.y + r), -PI / 2], [Vector2(b.x - r, b.y - r), 0.0], [Vector2(a.x + r, b.y - r), PI / 2]]:
		canvas.draw_arc(corner[0], r, corner[1], corner[1] + PI / 2, 8, color, width, true)


## 没做成（买不起、没有空位、打不开的牌）时抖一下：item 是卡牌节点、头像、按钮；抖着时再调不叠加
static func shake(item: CanvasItem) -> void:
	if item.has_meta("shake"):
		return
	var x: float = item.position.x
	var tween := item.create_tween()
	item.set_meta("shake", tween)
	for offset in [-10.0, 8.0, -5.0, 3.0, 0.0]:
		tween.tween_property(item, "position:x", x + offset, 0.045)
	tween.finished.connect(func(): item.remove_meta("shake"))
