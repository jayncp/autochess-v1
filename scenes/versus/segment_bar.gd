class_name SegmentBar
extends HBoxContainer
## 几个挨在一起、选一个的块（多人的"8 人 / 6 人"）：选着的是金的

signal chose(index: int)

var buttons: Array[Button] = []


## keys 是每块写什么（翻译 key），on 是现在选着第几块
static func make(keys: Array, on: int, height := 56.0) -> SegmentBar:
	var bar := SegmentBar.new()
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 0)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var group := ButtonGroup.new()
	for k in keys.size():
		var button := Block.new()
		button.text = keys[k]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = k == on
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.custom_minimum_size = Vector2(HitButton.HIT, height)
		button.add_theme_font_override("font", UiStyle.SERIF_HEAVY)
		button.add_theme_font_size_override("font_size", 24)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := StyleBoxFlat.new()
			var lit: bool = state.ends_with("pressed")
			box.bg_color = Color(0.27, 0.19, 0.05, 0.97) if lit else Color(0.016, 0.024, 0.063, 0.8)
			box.border_color = UiStyle.GOLD if lit else Color(UiStyle.GOLD, 0.4)
			box.set_border_width_all(2)
			button.add_theme_stylebox_override(state, box)
		for font in ["font_color", "font_hover_color"]:
			button.add_theme_color_override(font, Color(0.95, 0.9, 0.77, 0.55))
		button.add_theme_stylebox_override("disabled", button.get_theme_stylebox("normal"))
		button.add_theme_color_override("font_disabled_color", Color(0.95, 0.9, 0.77, 0.25))
		for font in ["font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(font, Color("fff3d0"))
		button.pressed.connect(func(): bar.chose.emit(k))
		bar.add_child(button)
		bar.buttons.append(button)
	return bar


## 现在选着第几块
func index() -> int:
	return buttons.find_custom(func(b): return b.button_pressed)


## 手机上点击范围上下扩到 110（左右挨着，不扩）
class Block extends Button:
	func _has_point(point: Vector2) -> bool:
		var rect := HitButton.hit_rect(self, true)
		return Rect2(0, rect.position.y, size.x, rect.size.y).has_point(point)
