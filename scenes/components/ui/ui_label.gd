class_name UiLabel
extends Label
## 代码里搭界面时的一行字：给定字体、字号、颜色，不接收点击（冒险模式的选对手、对手那一行、结算页、入口的对话框共用）。

const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")


static func make(text_: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = text_
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## 蓝底的小牌子：选对手那一层的"我方"、结算页的"阵容"（蓝同科研模式我方的阵营标签）
static func ally_tag(text_: String) -> Label:
	var label := make(text_, SERIF_HEAVY, 24, Color("e6f0ff"))
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1d3d7a")
	box.set_corner_radius_all(4)
	box.border_color = Color("a9c6ff")
	box.set_border_width_all(1)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	label.add_theme_stylebox_override("normal", box)
	return label
