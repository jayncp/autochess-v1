class_name SideToggle
extends Button
## "我方 / 对方"的切换（科研模式选卡区的右上角）：一个按钮，显示现在选的一方，点一下换到另一方。
## 底色是这一方阵营旗帜的颜色（我方蓝、对方红，SideTag.COLORS），文字后面一个小的 ⇄ 表示点了会换。
## 大小和勾选块一样（height 是图形的高）；手机上点击范围扩到 HitButton.HIT（图形不变）。

signal side_changed(side: int)

const FONT_SIZE := 22
const PAD := 14.0
const ARROWS := Vector2(16, 12)
const GAP := 8.0

## 1 对方，2 我方
var side := 2:
	set(value):
		side = value
		queue_redraw()
## 手机上点击范围扩到 HitButton.HIT（相邻的由页面留够空）
var touch_hit := false
## 正好放下内容的宽（两种文字取宽的那个，换边时宽度不变）
var natural_width := 0.0


func _init(height := 48.0) -> void:
	focus_mode = FOCUS_NONE
	flat = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var text_width := 0.0
	for key in ["ui.board.ally", "ui.board.enemy"]:
		text_width = maxf(text_width, UiStyle.SANS_BOLD.get_string_size(tr(key), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	natural_width = ceilf(PAD + text_width + GAP + ARROWS.x + PAD)
	custom_minimum_size = Vector2(natural_width, height)
	pressed.connect(func():
		side = 3 - side
		side_changed.emit(side))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	return HitButton.hit_rect(self, touch_hit).has_point(point)


func _draw() -> void:
	var colors: Array = SideTag.COLORS[side == 1]
	var box := StyleBoxFlat.new()
	box.bg_color = colors[0].lightened(0.12) if is_hovered() else colors[0]
	box.border_color = colors[2]
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.shadow_color = Color(colors[1], 0.6)
	box.shadow_size = 4
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var label := tr("ui.board.enemy" if side == 1 else "ui.board.ally")
	var width := UiStyle.SANS_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var left := (size.x - (width + GAP + ARROWS.x)) / 2
	var baseline := size.y / 2 + (UiStyle.SANS_BOLD.get_ascent(FONT_SIZE) - UiStyle.SANS_BOLD.get_descent(FONT_SIZE)) / 2
	draw_string(UiStyle.SANS_BOLD, Vector2(left, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
	# ⇄：上面一支往右、下面一支往左
	var at := Vector2(left + width + GAP, size.y / 2 - ARROWS.y / 2)
	var color := Color(1, 1, 1, 0.75)
	for row in 2:
		var y := at.y + row * ARROWS.y
		var tip := Vector2(at.x + (ARROWS.x if row == 0 else 0.0), y)
		var tail := Vector2(at.x + (0.0 if row == 0 else ARROWS.x), y)
		var back := -4.0 if row == 0 else 4.0
		draw_line(tail, tip, color, 2, true)
		draw_polyline(PackedVector2Array([tip + Vector2(back, -4), tip, tip + Vector2(back, 4)]), color, 2, true)
