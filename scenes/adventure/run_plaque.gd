class_name RunPlaque
extends Button
## 备战页面左下角的牌子（docs/plans/adventure-mvp-ui.md 4.1，样稿 mockups/adventure/build_states_*.png），整块是一个按钮（点开这一局的概况）：
## - 上面回合："回合"（这一回合有天赋、事件、最终对手、进入收尾时换成小标签），"6/20"，接下来 5 个回合的小标记（这一回合在最左，发亮）；
## - 中间生命：两排（3 + 2），满的心、空的心座，上限被扣掉的是裂开的灰心（排在最后）；只剩 1 点时那颗心一跳一跳、发红光；
## - 下面天赋的三个座（有天赋的回合）：没到的是虚线八角写回合，这一回合要选的发亮（拿到的徽章是 3b 的事）。
## 收尾（最后几个回合）整块牌子变暗红。数都问 AdventureRun（show_run），这里只画。

## 尺寸（PC、手机）：心、天赋的座、回合的标记
const HEART := {false: 34.0, true: 40.0}
const SEAT := {false: 33.0, true: 38.0}
const MARK := {false: 20.0, true: 22.0}
const PAD := Vector2(6, 12)
const GAP := 9.0
const GOLD := Color("ffd98a")
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")
const SERIF := preload("res://assets/fonts/serif.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
## 小标签的底色：天赋是彩色的（画成一条渐变），事件青色，最终对手和收尾红色
const TAG_COLORS := {"event": Color("4fd1c5"), "final": Color("ff8a72"), "finale": Color("ff8a72")}
const PRISM: Array[Color] = [Color("ff9ad8"), Color("ffd56e"), Color("8af5c6"), Color("7ab8ff")]
## 只剩 1 点生命时心跳的周期
const BEAT := 1.1

var run: AdventureRun
## 概况开着：边框发亮
var open := false:
	set(value):
		open = value
		queue_redraw()

var _time := 0.0
static var _glow: GradientTexture2D


static func _static_init() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 1])
	gradient.colors = PackedColorArray([Color(1, 0.25, 0.25, 0.95), Color(1, 0.16, 0.16, 0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1, 0.5)


func _init() -> void:
	flat = true
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


## 按这一局重画；只剩 1 点生命时心开始跳
func show_run(run_: AdventureRun) -> void:
	run = run_
	set_process(run.player.life == 1)
	queue_redraw()


## 一共多高（宽由页面给）
static func height_for() -> float:
	var touch: bool = global_var.touch
	return PAD.y * 2 + 24 + 46 + 5 + MARK[touch] + GAP * 4 + 2 + HEART[touch] * 2 + SEAT[touch]


func _process(delta: float) -> void:
	_time = fmod(_time + delta, BEAT)
	queue_redraw()


func _draw() -> void:
	if run == null:
		return
	var touch: bool = global_var.touch
	var turn := run.player.turn
	var finale := run.is_finale(turn)
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.06, 0.09, 0.97) if finale else Color(0.09, 0.11, 0.25, 0.97)
	if is_hovered():
		box.bg_color = box.bg_color.lightened(0.06)
	box.set_corner_radius_all(10)
	box.border_color = Color("ffe9a8") if open else (Color("ff9a86") if finale else Color(GOLD, 0.75))
	box.set_border_width_all(2 if open else 1)
	box.shadow_color = Color(1, 0.84, 0.47, 0.6) if open else (Color(1, 0.35, 0.27, 0.3) if finale else Color(0, 0, 0, 0.6))
	box.shadow_size = 20 if open else 16
	draw_style_box(box, rect)
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.set_corner_radius_all(8)
	inner.border_color = Color(0, 0, 0, 0.45)
	inner.set_border_width_all(3)
	draw_style_box(inner, rect.grow(-2))
	_diamond(Vector2(size.x / 2, 0), 7, GOLD)

	var y := PAD.y
	_draw_tag(run.round_mark(turn), finale, Vector2(size.x / 2, y + 12))
	y += 24
	var number := str(turn)
	var total := "/%d" % run.rounds()
	var big := 40 if not touch else 46
	var number_w := SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var total_w := SANS_BOLD.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var x := (size.x - number_w - total_w - 3) / 2
	var baseline := y + 40
	draw_string_outline(SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color.BLACK)
	draw_string(SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	draw_string(SANS_BOLD, Vector2(x + number_w + 3, baseline), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.55))
	y += 46 + 5
	_draw_track(turn, y)
	y += MARK[touch] + GAP
	_separator(y)
	y += 1 + GAP
	_draw_lives(y)
	y += HEART[touch] * 2 + GAP
	_separator(y)
	y += 1 + GAP
	_draw_seats(turn, y)


## 最上面一行："回合"，或者这一回合的小标签（天赋、事件、最终对手、收尾）
func _draw_tag(mark: String, finale: bool, center: Vector2) -> void:
	var key: String = {"talent": "ui.adventure.mark_talent", "event": "ui.adventure.mark_event", "final": "ui.adventure.mark_final"}.get(mark, "")
	if key == "" and finale:
		key = "ui.adventure.mark_finale"
		mark = "finale"
	if key == "":
		EconPanel.centered(self, SERIF, tr("ui.adventure.round"), center, 18, Color(0.95, 0.9, 0.77, 0.7))
		return
	var text := tr(key)
	var width := SERIF_HEAVY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 14
	var tag := Rect2(center.x - width / 2, center.y - 11, width, 22)
	if mark == "talent":
		var colors := PackedColorArray(PRISM)
		var step := tag.size.x / (colors.size() - 1)
		for i in colors.size() - 1:
			var a := tag.position + Vector2(i * step, 0)
			draw_polygon(PackedVector2Array([a, a + Vector2(step, 0), a + Vector2(step, tag.size.y), a + Vector2(0, tag.size.y)]),
				PackedColorArray([colors[i], colors[i + 1], colors[i + 1], colors[i]]))
	else:
		var box := StyleBoxFlat.new()
		box.bg_color = TAG_COLORS[mark]
		box.set_corner_radius_all(4)
		draw_style_box(box, tag)
	EconPanel.centered(self, SERIF_HEAVY, text, tag.get_center(), 16, Color("1a0e00"))


## 接下来 5 个回合的小标记：普通的回合是一个小菱形（收尾的偏红），有东西的是图标；这一回合在最左，金色、发亮
func _draw_track(turn: int, top: float) -> void:
	var m: float = MARK[global_var.touch]
	var count := mini(5, run.rounds() - turn + 1)
	var gap := 3.0
	var x := (size.x - count * m - (count - 1) * gap) / 2
	for k in count:
		var r := turn + k
		var center := Vector2(x + m / 2, top + m / 2)
		var mark := run.round_mark(r)
		var now := k == 0
		if mark == "":
			var d := 6.5 if now else 4.0
			if now:
				draw_texture_rect(_glow, Rect2(center - Vector2.ONE * 12, Vector2.ONE * 24), false, Color(1, 0.85, 0.5, 0.8))
			var fill := GOLD if now else (Color("3a1018") if run.is_finale(r) else Color("141a3a"))
			var line := Color.BLACK if now else (Color(1, 0.55, 0.47, 0.75) if run.is_finale(r) else Color(GOLD, 0.6))
			_diamond(center, d + 1.5, line)
			_diamond(center, d, fill)
		else:
			if now:
				draw_texture_rect(_glow, Rect2(center - Vector2.ONE * m, Vector2.ONE * m * 2), false, Color(1, 0.85, 0.5, 0.9))
			var size_ := m * 1.15
			draw_texture_rect(icon_of("round_" + mark), Rect2(center - Vector2.ONE * size_ / 2, Vector2.ONE * size_), false)
		x += m + gap


## 生命：两排（3 + 2），满的、空的、被扣掉的；只剩 1 点时那颗心一跳一跳、发红光
func _draw_lives(top: float) -> void:
	var h: float = HEART[global_var.touch]
	var kinds := hearts_of(run)
	var rows := [kinds.slice(0, 3), kinds.slice(3)]
	var beat := 0.0
	if run.player.life == 1:
		var t := _time / BEAT
		beat = maxf(0.0, sin(t * TAU * 2)) if t < 0.5 else 0.0
	for row in rows.size():
		var list: Array = rows[row]
		var x := (size.x - list.size() * h - (list.size() - 1) * 3) / 2
		for kind in list:
			var rect := Rect2(x, top + row * h, h, h)
			if kind == "life_full" and run.player.life == 1:
				draw_texture_rect(_glow, rect.grow(h * 0.45), false, Color(1, 1, 1, 0.75 + 0.25 * beat))
				rect = rect.grow(h * 0.06 * beat)
			draw_texture_rect(icon_of(kind), rect, false)
			x += h + 3


## 天赋的三个座：虚线八角写回合（这一回合要选的发亮、金色）
func _draw_seats(turn: int, top: float) -> void:
	var s: float = SEAT[global_var.touch]
	var rounds := run.talent_rounds()
	var gap := 6.0
	var x := (size.x - rounds.size() * s - (rounds.size() - 1) * gap) / 2
	for r in rounds:
		draw_seat(self, Vector2(x + s / 2, top + s / 2), s, r, r == turn)
		x += s + gap


## 一个没拿到的天赋的座：虚线八角，里面写第几回合；now 是这一回合要选的（金色、发亮）
static func draw_seat(canvas: CanvasItem, center: Vector2, s: float, round_: int, now: bool) -> void:
	var r := s / 2
	var points := PackedVector2Array()
	for i in 8:
		var angle := PI / 8 + i * TAU / 8
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	if now:
		canvas.draw_texture_rect(_glow, Rect2(center - Vector2.ONE * s, Vector2.ONE * s * 2), false, Color(1, 0.85, 0.5, 0.7))
		canvas.draw_colored_polygon(points, Color(0.3, 0.21, 0.06, 0.95))
		points.append(points[0])
		canvas.draw_polyline(points, GOLD, 2, true)
	else:
		canvas.draw_colored_polygon(points, Color(0.02, 0.03, 0.08, 0.5))
		for i in 8:
			canvas.draw_dashed_line(points[i], points[(i + 1) % 8], Color(GOLD, 0.55), 1.5, 3)
	var text := str(round_)
	var font_size := roundi(s * 0.42)
	var width := SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var color := Color("ffe7a8") if now else Color(1, 1, 1, 0.75)
	canvas.draw_string(SANS_BOLD, Vector2(center.x - width / 2, center.y + (SANS_BOLD.get_ascent(font_size) - SANS_BOLD.get_descent(font_size)) / 2),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 一颗颗心（生命的上限一开始有几颗就几颗）：满的 life_full、空的 life_empty、上限被扣掉的 life_sealed（排在最后）
static func hearts_of(run_: AdventureRun) -> Array:
	return hearts(run_.player.life, run_.player.max_life, run_.life_cap())


## 同上，按生命、现在的上限、一开始的上限（AdventureRun.summary 的 life、max_life、life_cap）
static func hearts(life: int, max_life: int, cap: int) -> Array:
	var list := []
	for i in cap:
		list.append("life_full" if i < life else ("life_empty" if i < max_life else "life_sealed"))
	return list


## "6/20"：这一回合是大字，"/一共几回合"字号减半、贴底（结算页、入口的对话框）
static func round_value(turn: int, rounds: int, font_size: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(UiLabel.make(str(turn), SANS_BOLD, font_size, Color.WHITE))
	var total := UiLabel.make("/%d" % rounds, SANS_BOLD, roundi(font_size / 2.0), Color(1, 1, 1, 0.55))
	total.size_flags_vertical = SIZE_SHRINK_END
	box.add_child(total)
	return box


static func icon_of(name: String) -> Texture2D:
	return CardFace.cached_texture("res://assets/ui/adventure/%s.png" % name)


func _separator(y: float) -> void:
	var w := size.x * 0.82
	var x := (size.x - w) / 2
	var steps := 12
	for i in steps:
		var t := (i + 0.5) / steps
		var alpha := 0.55 * (1 - absf(t - 0.5) * 2)
		draw_line(Vector2(x + i * w / steps, y), Vector2(x + (i + 1) * w / steps, y), Color(GOLD, alpha), 1)


func _diamond(center: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0), center + Vector2(0, r), center + Vector2(-r, 0)]), color)
