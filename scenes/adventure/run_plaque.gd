class_name RunPlaque
extends Button
## 备战页面左下角的牌子（docs/design/ui.md 6.8，样稿 mockups/adventure/build_states_*.png），整块是一个按钮（点开这一局的概况）：
## - 上面回合："回合"（这一回合有天赋、事件、最终对手、进入收尾时换成小标签），"6/20"，接下来 5 个回合的小标记（这一回合在最左，发亮）；
## - 中间生命：两排（3 + 2），满的心、空的心座，上限被扣掉的是裂开的灰心（排在最后）；只剩 1 点时那颗心一跳一跳、发红光；
## - 下面天赋的三个座（有天赋的回合）：拿到的是天赋的徽章（TalentBadge），没到的是虚线八角写回合，这一回合要选的发亮；
##   PC 悬停在一个徽章上：牌子右边一块小牌子，只写这一条（徽章和说明），尖角指着它（手机点牌子看概况）。
## - 额外的天赋（不占座的：别的天赋给的、事件给的）：三个座后面挂一个小标签"+N"，压着牌子的右边框；
##   没有时不画。PC 悬停在它上面，右边的小牌子列出这几条（徽章和说明）。拿到时飞过来的那几条落下之前不算（landing）。
## 收尾（最后几个回合）整块牌子变暗红。
## 要的数由页面给（show_info 的 info），这里只画。多人的牌子（VersusPlaque）换掉回合数和生命那两段。

## 尺寸（PC、手机）：心、天赋的座、回合的标记
const HEART := {false: 34.0, true: 40.0}
const SEAT := {false: 33.0, true: 38.0}
const MARK := {false: 20.0, true: 22.0}
const PAD := Vector2(6, 12)
const GAP := 9.0
## 小标签的底色：天赋是彩色的（画成一条渐变），事件青色，多人的拍卖紫色，最终对手和收尾红色
const TAG_COLORS := {"event": Color("4fd1c5"), "auction": Color("c79bff"), "elite": Color("ff8a72"), "final": Color("ff8a72"), "finale": Color("ff8a72")}
const PRISM: Array[Color] = [Color("ff9ad8"), Color("ffd56e"), Color("8af5c6"), Color("7ab8ff")]
## 只剩 1 点生命时心跳的周期
const BEAT := 1.1
## 画从这一回合起几个回合的标记
const AHEAD := 5
## "+N" 的小标签（PC、手机）：大小，压进牌子右边框多少
const EXTRA := {false: Vector2(34, 24), true: Vector2(40, 28)}
const EXTRA_INSET := 6.0
## 悬停在"+N"上时小牌子记的"天赋"
const EXTRAS := "+"

## 现在的数：
## - turn、rounds（一共几回合）；marks：从这一回合起每个回合 [标记（AdventureRun.round_mark，普通的是 ""）, 是不是收尾]，最多 AHEAD 个；
## - life（现在的生命）、hearts（RunLook.hearts）；
## - talent_rounds（有天赋的回合）、seats（每一次选的天赋的 id，还没选的是 ""）、extras（额外的天赋的 id）
var info := {}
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


## 按给的数重画（没变就不动）
func show_info(info_: Dictionary) -> void:
	if info_ == info:
		return
	info = info_
	set_process(_beating())
	queue_redraw()


## 只剩 1 点生命时心开始跳
func _beating() -> bool:
	return info.life == 1


## 一共多高（宽由页面给）
func full_height() -> float:
	var touch: bool = global_var.touch
	return PAD.y * 2 + 24 + 46 + 5 + MARK[touch] + GAP * 4 + 2 + _life_height() + SEAT[touch]


func _process(delta: float) -> void:
	_time = fmod(_time + delta, BEAT)
	queue_redraw()


func _draw() -> void:
	if info.is_empty():
		return
	var touch: bool = global_var.touch
	var finale: bool = info.marks[0][1]
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.06, 0.09, 0.97) if finale else Color(0.09, 0.11, 0.25, 0.97)
	if is_hovered():
		box.bg_color = box.bg_color.lightened(0.06)
	box.set_corner_radius_all(10)
	box.border_color = Color("ffe9a8") if open else (Color("ff9a86") if finale else Color(UiStyle.GOLD, 0.75))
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
	UiDraw.diamond(self, Vector2(size.x / 2, 0), 7, UiStyle.GOLD)

	var y := PAD.y
	_draw_tag(info.marks[0][0], finale, Vector2(size.x / 2, y + 12))
	y += 24
	_draw_number(y)
	y += 46 + 5
	_draw_track(y)
	y += MARK[touch] + GAP
	_separator(y)
	y += 1 + GAP
	_draw_life(y)
	y += _life_height() + GAP
	_separator(y)
	y += 1 + GAP
	_draw_seats(y)


## 第几回合："6/20"，"/20"小一些；y 是这一段（46 高）的上边
func _draw_number(y: float) -> void:
	var touch: bool = global_var.touch
	var number := str(info.turn)
	var total := "/%d" % info.rounds
	var big := 40 if not touch else 46
	var number_w := UiStyle.SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var total_w := UiStyle.SANS_BOLD.get_string_size(total, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var x := (size.x - number_w - total_w - 3) / 2
	var baseline := y + 40
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 6, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline), number, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	draw_string(UiStyle.SANS_BOLD, Vector2(x + number_w + 3, baseline), total, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.55))


## 最上面一行："回合"，或者这一回合的小标签（天赋、事件、最终对手、收尾）
func _draw_tag(mark: String, finale: bool, center: Vector2) -> void:
	var key := _tag_text(mark)
	if key == "" and finale:
		key = "ui.adventure.mark_finale"
		mark = "finale"
	if key == "":
		UiDraw.centered(self, UiStyle.SERIF, tr("ui.adventure.round"), center, 18, Color(0.95, 0.9, 0.77, 0.7))
		return
	var text := tr(key)
	var width := UiStyle.SERIF_HEAVY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 14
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
	UiDraw.centered(self, UiStyle.SERIF_HEAVY, text, tag.get_center(), 16, Color("1a0e00"))


## 有标记的回合的小标签写什么（翻译 key）；普通的回合是 ""
func _tag_text(mark: String) -> String:
	return {"talent": "ui.adventure.mark_talent", "event": "ui.adventure.mark_event", "elite": "ui.adventure.mark_elite",
		"final": "ui.adventure.mark_final"}.get(mark, "")


## 接下来 5 个回合的小标记：普通的回合是一个小菱形（收尾的偏红），有东西的是图标；这一回合在最左，金色、发亮
func _draw_track(top: float) -> void:
	var m: float = MARK[global_var.touch]
	var count: int = info.marks.size()
	var gap := 3.0
	var x := (size.x - count * m - (count - 1) * gap) / 2
	for k in count:
		var center := Vector2(x + m / 2, top + m / 2)
		var mark: String = info.marks[k][0]
		var late: bool = info.marks[k][1]
		var now := k == 0
		if mark == "":
			var d := 6.5 if now else 4.0
			if now:
				draw_texture_rect(_glow, Rect2(center - Vector2.ONE * 12, Vector2.ONE * 24), false, Color(1, 0.85, 0.5, 0.8))
			var fill := UiStyle.GOLD if now else (Color("3a1018") if late else Color("141a3a"))
			var line := Color.BLACK if now else (Color(1, 0.55, 0.47, 0.75) if late else Color(UiStyle.GOLD, 0.6))
			UiDraw.diamond(self, center, d + 1.5, line)
			UiDraw.diamond(self, center, d, fill)
		else:
			if now:
				draw_texture_rect(_glow, Rect2(center - Vector2.ONE * m, Vector2.ONE * m * 2), false, Color(1, 0.85, 0.5, 0.9))
			var size_ := m * 1.15
			draw_texture_rect(RunLook.icon_of("round_" + mark), Rect2(center - Vector2.ONE * size_ / 2, Vector2.ONE * size_), false)
		x += m + gap


## 生命那一段的高
func _life_height() -> float:
	return HEART[global_var.touch] * 2


## 生命：两排（3 + 2），满的、空的、被扣掉的；只剩 1 点时那颗心一跳一跳、发红光
func _draw_life(top: float) -> void:
	var h: float = HEART[global_var.touch]
	var kinds: Array = info.hearts
	var rows := [kinds.slice(0, 3), kinds.slice(3)]
	var beat := 0.0
	if _beating():
		var t := _time / BEAT
		beat = maxf(0.0, sin(t * TAU * 2)) if t < 0.5 else 0.0
	for row in rows.size():
		var list: Array = rows[row]
		var x := (size.x - list.size() * h - (list.size() - 1) * 3) / 2
		for kind in list:
			var rect := Rect2(x, top + row * h, h, h)
			if kind == "life_full" and _beating():
				draw_texture_rect(_glow, rect.grow(h * 0.45), false, Color(1, 1, 1, 0.75 + 0.25 * beat))
				rect = rect.grow(h * 0.06 * beat)
			draw_texture_rect(RunLook.icon_of(kind), rect, false)
			x += h + 3


## 天赋的三个座：拿到的是徽章，没到的是虚线八角写回合（这一回合要选的发亮、金色）；记下每个座的范围
func _draw_seats(top: float) -> void:
	var s: float = SEAT[global_var.touch]
	var rounds: Array = info.talent_rounds
	var seats: Array = info.seats
	var gap := 6.0
	var x := (size.x - rounds.size() * s - (rounds.size() - 1) * gap) / 2
	_seats = []
	for i in rounds.size():
		var center := Vector2(x + s / 2, top + s / 2)
		if seats[i]:
			TalentBadge.draw(self, seats[i], center, s)
		else:
			TalentBadge.draw_seat(self, center, s, rounds[i], rounds[i] == info.turn)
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
	return maxi(info.extras.size() - landing, 0) if info else 0


## "+N"：深底金边的小圆角标签，压着牌子的右边框
func _draw_extra(count: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.11, 0.25, 0.97).lightened(0.06) if _tip_talent == EXTRAS else Color(0.09, 0.11, 0.25, 0.97)
	box.set_corner_radius_all(int(_extra.size.y / 2))
	box.border_color = UiStyle.GOLD
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 6
	draw_style_box(box, _extra)
	UiDraw.centered(self, UiStyle.SANS_BOLD, "+%d" % count, _extra.get_center(), 17 if not global_var.touch else 19, UiStyle.GOLD)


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
	_tip = TalentTip.make(info.extras if talent == EXTRAS else [talent])
	add_child(_tip)
	_tip.reset_size()
	var center_y := seat.get_center().y
	var left := maxf(size.x, _extra.end.x) if _extra_shown else size.x
	_tip.position = Vector2(left + TalentTip.GAP, minf(center_y - _tip.size.y / 2, size.y - _tip.size.y))
	TalentTip.point_left(_tip, center_y - _tip.position.y)


func _separator(y: float) -> void:
	var w := size.x * 0.82
	var x := (size.x - w) / 2
	var steps := 12
	for i in steps:
		var t := (i + 0.5) / steps
		var alpha := 0.55 * (1 - absf(t - 0.5) * 2)
		draw_line(Vector2(x + i * w / steps, y), Vector2(x + (i + 1) * w / steps, y), Color(UiStyle.GOLD, alpha), 1)

