class_name VersusRail
extends Control
## 玩家的一列（样稿 mockups/versus/build_*、battle_* 的 .rail）：右上角齿轮下面那一竖条，备战页和战斗页同一个位置、同一个样子。
## 一个座位一格：头像圈，生命的数压在圈的下沿（出局的灰着、没有数）。先后就是 view.order（VersusView.order），和玩家列表一样。
## 所看的座位（自己打时就是自己）金底；别的记号由页面给（show_rail 的 marks）。点了一格做什么由页面接（pressed）。
## 格子一直是那几个，变了只改样子和位置：按下去到松开之间换了先后也点得中。

signal pressed(seat: int)

const FACE := {false: 58.0, true: 54.0}
const GAP := {false: 11.0, true: 8.0}
## 离收起商店的按钮多远（战斗页没有那个按钮，位置照样）
const TOP := {false: 10.0, true: 8.0}
const LIFE_SIZE := 23

## 每个座位的一格，按座位号
var cells: Array[Cell] = []
var _order := []


func _init() -> void:
	name = "Rail"
	mouse_filter = MOUSE_FILTER_IGNORE


## 摆在一页的右上角：page 是页面的大小，safe 是安全区的边距
func place(page: Vector2, safe: Dictionary) -> void:
	var touch: bool = global_var.touch
	var d: float = FACE[touch]
	position = Vector2(page.x - safe.right - GameMenu.GEAR_INSET.x - (GameMenu.GEAR_SIZE + d) / 2,
		HitButton.top_inset() + safe.top + 2 * GameMenu.GEAR_SIZE + BuildPage.FOLD_GAP[touch] + TOP[touch])
	_arrange()


## count 格一共到页面的哪里为止（右下那一列让开它）
func bottom(count: int) -> float:
	var touch: bool = global_var.touch
	return position.y + count * (FACE[touch] + GAP[touch])


## 按 view 画。marks：foe 这一回合的对手（右上角交战的记号）、mirror 打的是他的镜像；on 正在看的那一场的人（亮框）；
## wins 这一轮赢了的（右上角"胜"）、loses 输了的（压暗）；idle 是出局的点不了
func show_rail(view: Dictionary, marks := {}) -> void:
	var count: int = view.seats.size()
	while cells.size() < count:
		var cell := Cell.new()
		cell.name = "Seat%d" % cells.size()
		cell.pressed.connect(func(): pressed.emit(cell.seat))
		cell.seat = cells.size()
		add_child(cell)
		cells.append(cell)
	for i in count:
		var info: Dictionary = view.seats[i]
		var foe: bool = marks.get("foe", -1) == i
		cells[i].disabled = marks.get("idle", false) and not info.alive
		cells[i].show_look({"avatar": info.avatar, "life": info.life, "alive": info.alive, "me": i == view.seat, "foe": foe,
			"mirror": foe and marks.get("mirror", false), "on": i in marks.get("on", []), "won": i in marks.get("wins", []), "lost": i in marks.get("loses", [])})
	if view.order != _order:
		_order = view.order.duplicate()
		_arrange()


## 拖着牌时不接鼠标
func set_passive(on: bool) -> void:
	for cell in cells:
		cell.mouse_filter = MOUSE_FILTER_IGNORE if on else MOUSE_FILTER_STOP


func _arrange() -> void:
	var touch: bool = global_var.touch
	var d: float = FACE[touch]
	var gap: float = GAP[touch]
	size = Vector2(d, _order.size() * (d + gap) - gap)
	for k in _order.size():
		var cell := cells[_order[k]]
		cell.position = Vector2(0, k * (d + gap))
		cell.size = Vector2(d, d)
		cell.face.size = cell.size
		cell.marks.size = cell.size
		# 手机上左右扩到 110，上下和旁边的各占一半的空
		var side := (HitButton.HIT - d) / 2 if touch else 0.0
		cell.hit = Rect2(-side, -gap / 2, d + 2 * side, d + gap)


## 一格
class Cell extends VersusButton:
	var seat := 0
	var look := {}
	var face := VersusFace.new()
	## 头像上面的一层：生命的数、右上角的记号
	var marks := Control.new()

	func _init() -> void:
		diamonds = false
		focus_mode = FOCUS_NONE
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		face.name = "Face"
		marks.name = "Marks"
		marks.z_index = 1  # 数压在下一格的头像和框上面
		for control in [face, marks]:
			control.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(control)
		draw.connect(_draw_frame)
		marks.draw.connect(_draw_marks)

	func show_look(look_: Dictionary) -> void:
		if look_ == look:
			return
		look = look_
		face.show_face(look.avatar, seat, look.life, look.mirror, not look.alive or look.lost)
		queue_redraw()
		marks.queue_redraw()

	## 头像后面的框：所看的座位金底金边；正在看的那一场的人白框，所看的座位也在里面时他是更亮的金框
	func _draw_frame() -> void:
		if look.is_empty() or not (look.me or look.on):
			return
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.235, 0.173, 0.047, 0.92) if look.me else Color(1, 1, 1, 0.14)
		box.border_color = UiStyle.GOLD if look.me else Color.WHITE
		box.set_border_width_all(3 if look.on else 2)
		box.set_corner_radius_all(22)
		if look.on:
			box.shadow_color = Color(1, 0.78, 0.43, 0.6) if look.me else Color(1, 1, 1, 0.35)
			box.shadow_size = 10
		draw_style_box(box, Rect2(-7, -5, size.x + 14, size.y + 16))

	func _draw_marks() -> void:
		if look.is_empty():
			return
		if look.alive:
			var font := UiStyle.SANS_BOLD
			var text := str(look.life)
			var baseline := marks.size.y - 2 + (font.get_ascent(LIFE_SIZE) - font.get_descent(LIFE_SIZE)) / 2
			var at := Vector2((marks.size.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LIFE_SIZE).x) / 2, baseline)
			marks.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LIFE_SIZE, 7, Color(0, 0, 0, 0.9))
			marks.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LIFE_SIZE, VersusLook.life_color(look.life))
		var corner := Vector2(marks.size.x - 5, 7)
		if look.foe:
			marks.draw_circle(corner, 15, Color("ff8a7a"), true, -1, true)
			marks.draw_circle(corner, 13, Color("7a1414"), true, -1, true)
			marks.draw_texture_rect(VersusLook.icon("tier_normal"), Rect2(corner - Vector2(9, 9), Vector2(18, 18)), false, Color("ffd9d2"))
		elif look.won:
			VersusLook.draw_won(marks, corner, 15)
