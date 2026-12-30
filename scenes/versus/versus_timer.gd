class_name VersusTimer
extends Control
## 阶段的倒计时（样稿 mockups/versus/build_*.png）：大的数字后面一个小的 s，下面一条会缩短的条；最后几秒（hot）变红、发光。
## 数由页面每帧给（show_time），这里只画。wide 是横着的样子（拍卖）：没有底板，数字在左、条在右。

const PLATE := Color(0.016, 0.024, 0.063, 0.86)
const HOT := Color("ff6a55")
## 变红时的边、外面的光
const HOT_LINE := Color("ff8a7a")
const HOT_GLOW := Color(1, 0.27, 0.2, 0.45)

var left := 0.0
var total := 1.0
var hot := false
var font_size := 40
var wide := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## 还剩 left_ 秒，一共 total_ 秒
func show_time(left_: float, total_: float, hot_: bool) -> void:
	if left == left_ and total == total_ and hot == hot_:
		return
	left = maxf(left_, 0.0)
	total = maxf(total_, 0.01)
	hot = hot_
	queue_redraw()


## 写出来的数：不到一秒也算一秒，走到头才是 0
func shown() -> int:
	return ceili(left - 0.001)


func _draw() -> void:
	if wide:
		_draw_wide()
		return
	var box := StyleBoxFlat.new()
	box.bg_color = PLATE
	box.set_corner_radius_all(10)
	box.border_color = HOT_LINE if hot else Color(UiStyle.GOLD, 0.45)
	box.set_border_width_all(2)
	if hot:
		box.shadow_color = HOT_GLOW
		box.shadow_size = 12
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var bar := Rect2(14, size.y - 20, size.x - 28, 11)
	var text := str(shown())
	var small := roundi(font_size * 0.5)
	var width := UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var unit := UiStyle.SANS_BOLD.get_string_size("s", HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var x := (size.x - width - unit - 2) / 2
	var middle := (bar.position.y + 2) / 2
	var baseline := middle + (UiStyle.SANS_BOLD.get_ascent(font_size) - UiStyle.SANS_BOLD.get_descent(font_size)) / 2
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, HOT if hot else Color.WHITE)
	draw_string(UiStyle.SANS_BOLD, Vector2(x + width + 2, baseline), "s", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.75))
	_bar(bar, Color(0, 0, 0, 0.75), HOT_LINE if hot else Color(UiStyle.GOLD, 0.5))
	var fill := bar.grow(-1.5)
	fill.size.x *= clampf(left / total, 0, 1)
	if fill.size.x >= 1:
		_bar(fill, Color("ff5a45") if hot else Color("ffe3a8"), Color(0, 0, 0, 0))


func _draw_wide() -> void:
	var text := str(shown())
	var small := roundi(font_size * 0.5)
	var width := UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := size.y / 2 + (UiStyle.SANS_BOLD.get_ascent(font_size) - UiStyle.SANS_BOLD.get_descent(font_size)) / 2
	# 数字靠右贴着条，位数变了条不动
	var bar := Rect2(font_size * 1.9, size.y / 2 - 7, size.x - font_size * 1.9, 14)
	var x := bar.position.x - 14 - small * 0.6 - width
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, HOT if hot else Color.WHITE)
	draw_string(UiStyle.SANS_BOLD, Vector2(x + width + 2, baseline), "s", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.75))
	_bar(bar, Color(0, 0, 0, 0.7), HOT_LINE if hot else Color(UiStyle.GOLD, 0.5))
	var fill := bar.grow(-1.5)
	fill.size.x *= clampf(left / total, 0, 1)
	if fill.size.x >= 1:
		_bar(fill, Color("ff5a45") if hot else Color("ffe3a8"), Color(0, 0, 0, 0))


func _bar(rect: Rect2, color: Color, line: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(floori(minf(rect.size.y, rect.size.x) / 2))
	box.border_color = line
	if line.a > 0:
		box.set_border_width_all(1)
	draw_style_box(box, rect)
