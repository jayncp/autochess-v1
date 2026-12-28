class_name VersusButton
extends UiButton
## 点击范围能由页面指定的按钮（hit，本身的坐标；空的是按钮自己的大小）：多人备战页右下那一列挤在一起，手机上往 110 扩时碰上旁边的就停。
## tone 是按钮的几种样子：gold 准备、选天赋（主题的金色按钮）；ready 已准备（绿）、locked 即将开战（红）。

const TONES := {
	"ready": [Color("16491f"), Color("8dff7a"), Color("d8ffd0")],
	"locked": [Color("4a1218"), Color("ff8a7a"), Color("ffd0c8")],
}

var hit := Rect2()
## 字前面的图标，和字一起居中（Button 自己的 icon 在宽按钮上会靠到最左边）
var mark: Texture2D:
	set(value):
		mark = value
		queue_redraw()
var tone := "gold":
	set(value):
		if value != tone:
			tone = value
			_restyle()


## 只有图标的方按钮
static func make_icon(texture: Texture2D) -> VersusButton:
	var button := VersusButton.new()
	button.theme_type_variation = &"IconButton"
	button.icon = texture
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = FOCUS_NONE
	button.diamonds = false
	return button


func _has_point(point: Vector2) -> bool:
	return hit.has_point(point) if hit.has_area() else super(point)


func _draw() -> void:
	super()
	if mark == null:
		return
	var side := get_theme_font_size("font_size") * 1.1
	var word := get_theme_font("font").get_string_size(tr(text), HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	var color := get_theme_color("font_disabled_color" if disabled else "font_color")
	draw_texture_rect(mark, Rect2((size.x - word) / 2 - side - 10, (size.y - side) / 2, side, side), false, color)


func _restyle() -> void:
	const STATES := ["normal", "hover", "pressed", "disabled"]
	const FONTS := ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color",
		"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_disabled_color"]
	if not TONES.has(tone):
		for state in STATES:
			remove_theme_stylebox_override(state)
		for font in FONTS:
			remove_theme_color_override(font)
		return
	var look: Array = TONES[tone]
	for state in STATES:
		var box := StyleBoxFlat.new()
		box.bg_color = look[0].lightened(0.08) if state == "hover" else look[0]
		box.border_color = look[1]
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.shadow_color = Color(look[1], 0.35)
		box.shadow_size = 12
		add_theme_stylebox_override(state, box)
	for font in FONTS:
		add_theme_color_override(font, look[2])
