class_name HitButton
extends Button
## 只有图标的按钮（叉、齿轮、细看面板里的返回）：样式是主题的 IconButton。
## 手机上点击范围扩到 HIT（docs/design/art-direction.md 5.1），图形不变：只改 _has_point，按钮本身的大小不动。

const HIT := 110.0

## 点击范围向四周多出的距离（手机上按图形大小算，PC 上是 0）
var hit_pad := Vector2.ZERO


## graphic 是按钮图形的边长
static func make(texture: Texture2D, graphic: float) -> HitButton:
	var button := HitButton.new()
	button.theme_type_variation = &"IconButton"
	button.icon = texture
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = FOCUS_NONE
	button.custom_minimum_size = Vector2.ONE * graphic
	if global_var.touch:
		button.hit_pad = Vector2.ONE * maxf(0, (HIT - graphic) / 2)
	return button


func _has_point(point: Vector2) -> bool:
	return Rect2(-hit_pad, size + hit_pad * 2).has_point(point)
