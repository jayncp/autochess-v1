@tool
class_name UiButton
extends Button
## 按钮：底板来自主题（Button / PrimaryButton / DangerButton），两端各画一枚菱形（金色，红色的按钮是浅红）。

const RED := Color("ff9a86")
const SIZE := 10.0

@export var diamonds := true:
	set(value):
		diamonds = value
		queue_redraw()
## 手机上点击范围扩到 HitButton.HIT（图形不变；相邻的按钮由页面留够空）
@export var touch_hit := false


## 代码里搭一个按钮：文字（翻译 key）、底板的样式（空的是普通的 Button）、最小的大小、字号（0 是主题的字号）。
## 点击范围、焦点、图标、名字由调用的地方各自设
static func make(text_: String, style := &"", min_size := Vector2.ZERO, font_size := 0) -> UiButton:
	var button := UiButton.new()
	button.text = text_
	button.theme_type_variation = style
	button.custom_minimum_size = min_size
	if font_size:
		button.add_theme_font_size_override("font_size", font_size)
	return button


func _has_point(point: Vector2) -> bool:
	return HitButton.hit_rect(self, touch_hit).has_point(point)


func _draw() -> void:
	if not diamonds:
		return
	var base := RED if theme_type_variation == &"DangerButton" else UiStyle.GOLD
	var color := Color(base, 0.35) if disabled else base
	var y := size.y / 2
	for x in [0.0, size.x]:
		_diamond(Vector2(x, y), SIZE + 2, Color.BLACK)
		_diamond(Vector2(x, y), SIZE, color)


func _diamond(center: Vector2, d: float, color: Color) -> void:
	var r := d / 2
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0), center + Vector2(0, r), center + Vector2(-r, 0)]), color)

