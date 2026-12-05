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


## 手机上按钮的图形高（样稿：开始战斗 104，别的按钮 84；PC 是 84、54）
const PHONE_PRIMARY := 104.0
const PHONE_BUTTON := 84.0


## 一列按钮（VBoxContainer 里的 UiButton，或者一行并排的几个 UiButton）的点击范围在手机上扩到 110：
## 手机上按钮换成样稿的大小，列里的空改成一段段的空白，相邻两行按钮之间正好够点击范围不重叠，别的地方是原来的空
static func space_column(column: VBoxContainer) -> void:
	var rows := column.get_children()
	for row in rows:
		for button in _buttons(row):
			button.touch_hit = true
			if global_var.touch:
				button.custom_minimum_size.y = PHONE_PRIMARY if button.theme_type_variation == &"PrimaryButton" else PHONE_BUTTON
	if not global_var.touch:
		return
	var gap := column.get_theme_constant("separation")
	column.add_theme_constant_override("separation", 0)
	for i in range(1, rows.size()):
		var above: Array = _buttons(rows[i - 1])
		var below: Array = _buttons(rows[i])
		var space := float(gap)
		if not above.is_empty() and not below.is_empty():
			space = maxf(space, HIT - (above[0].custom_minimum_size.y + below[0].custom_minimum_size.y) / 2)
		var spacer := Control.new()
		spacer.custom_minimum_size.y = space
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(spacer)
		column.move_child(spacer, rows[i].get_index())


## 这一行里的按钮：本身是按钮，或者一行并排的按钮
static func _buttons(row: Node) -> Array:
	if row is UiButton:
		return [row]
	if row is HBoxContainer:
		return row.get_children().filter(func(c): return c is UiButton)
	return []


## 一列按钮最下面那个按钮的点击范围比列的下边多出来多少（手机上按钮比 110 矮时往下伸）
static func column_overhang(column: VBoxContainer) -> float:
	var rows := column.get_children().filter(func(c): return c.visible and not _buttons(c).is_empty())
	if rows.is_empty() or not global_var.touch:
		return 0.0
	return maxf(0, (HIT - _buttons(rows[-1])[0].custom_minimum_size.y) / 2)


## 别的控件（UiButton、TabButton、FilterOption、搜索框）的 touch_hit 用：手机上点击范围向四周扩到至少 HIT 见方，图形不变。
## 相邻的控件之间要留够空，点击范围才不重叠（由排版的页面负责）
static func hit_rect(control: Control, on: bool) -> Rect2:
	var pad := ((Vector2.ONE * HIT - control.size) / 2).max(Vector2.ZERO) if on and global_var.touch else Vector2.ZERO
	return Rect2(-pad, control.size + pad * 2)
