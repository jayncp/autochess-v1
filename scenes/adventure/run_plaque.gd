class_name RunPlaque
extends Button
## 备战页面左下角的牌子（docs/plans/adventure-mvp-ui.md 4.1，样稿 mockups/adventure/build_states_*.png），整块是一个按钮（点开这一局的概况）：
## - 上面回合："回合"（这一回合有天赋、事件、最终对手、进入收尾时换成小标签），"6/20"，接下来 5 个回合的小标记（这一回合在最左，发亮）；
## - 中间生命：两排（3 + 2），满的心、空的心座，上限被扣掉的是裂开的灰心（排在最后）；只剩 1 点时那颗心一跳一跳、发红光；
## - 下面天赋的三个座（有天赋的回合）：拿到的是天赋的徽章（TalentBadge），没到的是虚线八角写回合，这一回合要选的发亮；
##   PC 悬停在一个徽章上：牌子右边一块小牌子，只写这一条（徽章和说明），尖角指着它（手机点牌子看概况）。
## - 额外的天赋（不占座的：别的天赋给的、事件给的，AdventureRun.extra_talents）：三个座后面挂一个小标签"+N"，压着牌子的右边框；
##   没有时不画。PC 悬停在它上面，右边的小牌子列出这几条（徽章和说明）。拿到时飞过来的那几条落下之前不算（landing）。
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
const TAG_COLORS := {"event": Color("4fd1c5"), "elite": Color("ff8a72"), "final": Color("ff8a72"), "finale": Color("ff8a72")}
const PRISM: Array[Color] = [Color("ff9ad8"), Color("ffd56e"), Color("8af5c6"), Color("7ab8ff")]
## 只剩 1 点生命时心跳的周期
const BEAT := 1.1
## PC 悬停的小牌子：宽、离牌子多远、徽章多大
const TIP_WIDTH := 430.0
const TIP_GAP := 16.0
const TIP_BADGE := 64.0
## "+N" 的小标签（PC、手机）：大小，压进牌子右边框多少
const EXTRA := {false: Vector2(34, 24), true: Vector2(40, 28)}
const EXTRA_INSET := 6.0
## 悬停在"+N"上时小牌子记的"天赋"
const EXTRAS := "+"
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")

var run: AdventureRun
## 概况开着：边框发亮
var open := false:
	set(value):
		open = value
		if open:
			_hover_talent("")
		queue_redraw()

var _time := 0.0
## 天赋的座：[范围, 天赋的 id（没拿到是空的）]，画的时候记下来
var _seats: Array = []
## 额外的天赋还在飞过来的条数（落下之前"+N"不算它们）
var landing := 0:
	set(value):
		landing = value
		queue_redraw()
## "+N" 的范围（画的时候记下来；没有额外的天赋时也记，飞过来的落在这里）、现在画不画
var _extra := Rect2()
var _extra_shown := false
## PC 悬停的小牌子（第一次悬停时建），和它现在写的那条天赋（额外的天赋是 EXTRAS）
var _tip: PanelContainer
var _tip_talent := ""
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
	mouse_exited.connect(func():
		queue_redraw()
		_hover_talent(""))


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
	var key: String = {"talent": "ui.adventure.mark_talent", "event": "ui.adventure.mark_event", "elite": "ui.adventure.mark_elite",
		"final": "ui.adventure.mark_final"}.get(mark, "")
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


## 天赋的三个座：拿到的是徽章，没到的是虚线八角写回合（这一回合要选的发亮、金色）；记下每个座的范围
func _draw_seats(turn: int, top: float) -> void:
	var s: float = SEAT[global_var.touch]
	var rounds := run.talent_rounds()
	var seats := run.talent_seats()
	var gap := 6.0
	var x := (size.x - rounds.size() * s - (rounds.size() - 1) * gap) / 2
	_seats = []
	for i in rounds.size():
		var center := Vector2(x + s / 2, top + s / 2)
		if seats[i]:
			TalentBadge.draw(self, seats[i], center, s)
		else:
			TalentBadge.draw_seat(self, center, s, rounds[i], rounds[i] == turn)
		_seats.append([Rect2(center - Vector2.ONE * s / 2, Vector2.ONE * s), seats[i]])
		x += s + gap
	var tab: Vector2 = EXTRA[global_var.touch]
	_extra = Rect2(Vector2(size.x - EXTRA_INSET, top + (s - tab.y) / 2), tab)
	var count := extra_count()
	_extra_shown = count > 0
	if _extra_shown:
		_draw_extra(count)


## 现在"+N"写几（还在飞过来的不算）
func extra_count() -> int:
	return maxi(run.extra_talents().size() - landing, 0) if run else 0


## "+N"：深底金边的小圆角标签，压着牌子的右边框
func _draw_extra(count: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.11, 0.25, 0.97).lightened(0.06) if _tip_talent == EXTRAS else Color(0.09, 0.11, 0.25, 0.97)
	box.set_corner_radius_all(int(_extra.size.y / 2))
	box.border_color = GOLD
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 6
	draw_style_box(box, _extra)
	EconPanel.centered(self, SANS_BOLD, "+%d" % count, _extra.get_center(), 17 if not global_var.touch else 19, GOLD)


## 点击和悬停的范围：牌子加上"+N"（它伸出牌子的右边）
func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) or _extra_shown and _extra.has_point(point)


## "+N" 在画布上的范围（额外的天赋飞到这里）；还没画过时是牌子的范围
func extra_rect() -> Rect2:
	return Rect2(global_position + _extra.position, _extra.size) if _extra.has_area() else get_global_rect()


## 第 stage 次天赋的座在画布上的范围（选天赋时选中的那张飞到这里）；还没画过时是牌子的范围
func seat_rect(stage: int) -> Rect2:
	if stage < 1 or stage > _seats.size():
		return get_global_rect()
	var seat: Rect2 = _seats[stage - 1][0]
	return Rect2(global_position + seat.position, seat.size)


## PC 悬停：指针在哪个拿到了的天赋上，就出它的小牌子；在"+N"上出额外的天赋的
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not global_var.touch:
		var found := ""
		for seat in _seats:
			if seat[1] and seat[0].grow(3).has_point(event.position):
				found = seat[1]
		if _extra_shown and _extra.grow(3).has_point(event.position):
			found = EXTRAS
		_hover_talent(found)


## 牌子右边的小牌子：徽章和说明（"+N" 是额外的天赋，一条一行），尖角指着悬停的那个；不超过牌子的底边，
## 有"+N"时摆在它的右边。talent 为空时收起来
func _hover_talent(talent: String) -> void:
	if talent == _tip_talent:
		return
	_tip_talent = talent
	if _extra_shown:
		queue_redraw()
	if _tip:
		_tip.queue_free()
		_tip = null
	if talent == "" or open:
		return
	var seat: Rect2 = _extra if talent == EXTRAS else _seats.filter(func(x): return x[1] == talent)[0][0]
	_tip = talent_tip(run.extra_talents().map(func(e): return e.id) if talent == EXTRAS else [talent])
	add_child(_tip)
	_tip.reset_size()
	var center_y := seat.get_center().y
	var left := maxf(size.x, _extra.end.x) if _extra_shown else size.x
	_tip.position = Vector2(left + TIP_GAP, minf(center_y - _tip.size.y / 2, size.y - _tip.size.y))
	point_left(_tip, center_y - _tip.position.y)


## 天赋的小牌子（牌子上悬停的、对局记录里一局的页面上的）：深色的底、淡金的边，一条一行（徽章和说明）；不接收输入，盖在上面（z_index）
static func talent_tip(ids: Array) -> PanelContainer:
	var tip := PanelContainer.new()
	tip.name = "TalentTip"
	tip.mouse_filter = MOUSE_FILTER_IGNORE
	tip.z_index = 100
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.21, 0.97)
	box.set_corner_radius_all(8)
	box.border_color = Color(GOLD, 0.6)
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.7)
	box.shadow_size = 18
	box.content_margin_left = 16
	box.content_margin_right = 20
	box.content_margin_top = 16
	box.content_margin_bottom = 18
	tip.add_theme_stylebox_override("panel", box)
	var rows := VBoxContainer.new()
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 12)
	for id in ids:
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 14)
		row.add_child(TalentBadge.make(id, TIP_BADGE))
		var desc := UiLabel.make(TalentDB.desc(id), SANS_MEDIUM, 19, Color(1, 1, 1, 0.9))
		desc.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = TIP_WIDTH - TIP_BADGE - 50
		desc.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(desc)
		rows.add_child(row)
	tip.add_child(rows)
	return tip


## 小牌子左边的尖角，指着 y（小牌子自己的坐标）
static func point_left(tip: PanelContainer, y: float) -> void:
	var box: StyleBoxFlat = tip.get_theme_stylebox("panel")
	tip.draw.connect(func():
		var c := Vector2(0, y)
		tip.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(1, -9), c + Vector2(1, 9)]), box.bg_color)
		tip.draw_polyline(PackedVector2Array([c + Vector2(1, -9), c + Vector2(-9, 0), c + Vector2(1, 9)]), box.border_color, 2, true))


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
