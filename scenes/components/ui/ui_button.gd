@tool
class_name UiButton
extends Button
## 按钮：底板来自主题（Button / PrimaryButton），两端各画一枚金色菱形。

const GOLD := Color("ffd98a")
const SIZE := 10.0
## 手机上按钮的点击范围至少这么大（docs/design/art-direction.md 5.1）
const HIT := 110.0

@export var diamonds := true:
	set(value):
		diamonds = value
		queue_redraw()


func _draw() -> void:
	if not diamonds:
		return
	var color := Color(GOLD, 0.35) if disabled else GOLD
	var y := size.y / 2
	for x in [0.0, size.x]:
		_diamond(Vector2(x, y), SIZE + 2, Color.BLACK)
		_diamond(Vector2(x, y), SIZE, color)


func _diamond(center: Vector2, d: float, color: Color) -> void:
	var r := d / 2
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0), center + Vector2(0, r), center + Vector2(-r, 0)]), color)


## 手机上把按钮的点击范围扩到 HIT，图形不变：按钮本身放大（中心不动），底板往里缩回原来的大小、内容边距跟着加。
## 图形的大小取 custom_minimum_size（放在容器里的按钮），没有就取 offset（用锚点摆的按钮）；PC 上不改
static func pad_hit(button: Button) -> void:
	if not global_var.touch:
		return
	var graphic := button.custom_minimum_size
	if graphic == Vector2.ZERO:
		graphic = Vector2(button.offset_right - button.offset_left, button.offset_bottom - button.offset_top)
	var pad := ((Vector2.ONE * HIT - graphic) / 2).max(Vector2.ZERO)
	if pad == Vector2.ZERO:
		return
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box: StyleBox = button.get_theme_stylebox(state).duplicate()
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			var d: float = pad.x if side in [SIDE_LEFT, SIDE_RIGHT] else pad.y
			box.set_content_margin(side, box.get_content_margin(side) + d)
			if box is StyleBoxTexture or box is StyleBoxFlat:
				box.set_expand_margin(side, box.get_expand_margin(side) - d)
		button.add_theme_stylebox_override(state, box)
	if button.custom_minimum_size != Vector2.ZERO:
		button.custom_minimum_size += pad * 2
	else:
		button.offset_left -= pad.x
		button.offset_right += pad.x
		button.offset_top -= pad.y
		button.offset_bottom += pad.y
