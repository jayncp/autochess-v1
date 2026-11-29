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


## 页面左上、右上角的按钮（齿轮、返回）离屏幕上边的距离：手机上点击范围（110）不伸出屏幕
static func top_inset() -> float:
	return maxf(16.0, (HIT - 66.0) / 2) if global_var.touch else 16.0


## 手机上一列按钮（VBoxContainer 里的 UiButton）的点击范围扩到 110：相邻两个按钮之间插一段空，点击范围正好不重叠
static func space_column(column: VBoxContainer) -> void:
	var gap := column.get_theme_constant("separation")
	var previous: Control = null
	for child in column.get_children():
		if not child is UiButton:
			previous = null
			continue
		child.touch_hit = true
		if previous and global_var.touch:
			var need: float = HIT - (previous.custom_minimum_size.y + child.custom_minimum_size.y) / 2
			if need > gap:
				var spacer := Control.new()
				spacer.custom_minimum_size.y = maxf(0, need - 2 * gap)
				spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
				column.add_child(spacer)
				column.move_child(spacer, child.get_index())
		previous = child


## 别的控件（UiButton、TabButton、FilterOption、搜索框）的 touch_hit 用：手机上点击范围向四周扩到至少 HIT 见方，图形不变。
## 相邻的控件之间要留够空，点击范围才不重叠（由排版的页面负责）
static func hit_rect(control: Control, on: bool) -> Rect2:
	var pad := ((Vector2.ONE * HIT - control.size) / 2).max(Vector2.ZERO) if on and global_var.touch else Vector2.ZERO
	return Rect2(-pad, control.size + pad * 2)
