class_name UiLabel
extends Label
## 代码里搭界面时的一行字：给定字体、字号、颜色，不接收点击（冒险模式的选对手、对手那一行、结算页、入口的对话框共用）。


static func make(text_: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = text_
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
