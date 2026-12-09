class_name PendingPanel
extends Control
## 待选的东西占着商店的位置（docs/plans/adventure-mvp-ui.md 4.3、4.4，样稿 mockups/adventure/pack_*.png、talent_*.png）：同样大的一块金框，
## 画待选的队列的队首那一项：
## - 打开的卡包、天赋给的"几张里选 1 张"：牌是 BuildBoard 的卡牌节点（点一下就是选它、细看和商店的牌一样），这里只画底板，
##   给出每张牌的中心（card_xs）；天赋给的一次拿几张（gain 大于 1）时，牌左边的空里写"选 1 张 / 获得 N 张"；
## - 天赋（3a 能用的样子）：3 个位置，每个位置一张素的牌（品质的颜色、类别的名字、说明），下面还盖着一张时往右下错开露出一张暗的；
##   点明的那张就是选它（chose），右上角的叉是删掉它（discarded），一共只剩 1 张时没有叉。天赋卡的外框、背面、图标、动画是 3b 的事。
## 能不能删问 RunState.can_discard；说明用 TalentDB.desc。

signal chose(index: int)
signal discarded(index: int)

const GOLD := Color("ffd98a")
## 待选的牌之间的空（PC、手机）、整块两边留的空
const CARD_GAP := {false: 100.0, true: 130.0}
const PAD := 24.0
## 天赋：牌离这一块上边多远、下面盖着的那张错开多少、叉的半径（手机上点击范围 110）、叉的圆心在牌角外面多远、牌之间的空
const TALENT_TOP := {false: 46.0, true: 58.0}
const UNDER := 14.0
const X_RADIUS := {false: 24.0, true: 30.0}
const X_OUT := 6.0
const TALENT_GAP := {false: 90.0, true: 110.0}
## 三种品质：外框、底色、类别名的颜色
const QUALITY := {
	1: {"line": Color("c8d2e0"), "bg": Color(0.13, 0.15, 0.2, 0.97), "title": Color("e6ecf5")},
	2: {"line": Color("ffd257"), "bg": Color(0.2, 0.14, 0.05, 0.97), "title": Color("ffe08a")},
	3: {"line": Color("c58aff"), "bg": Color(0.15, 0.08, 0.22, 0.97), "title": Color("f0d8ff")},
}
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const CLOSE_ICON := preload("res://assets/ui/icons/close.png")

var state: RunState
## 卡包的牌左边从哪里开始（本身的坐标，card_xs 算出来的）："选 1 张，获得 N 张"写在它左边的空里
var cards_left := 0.0
## 天赋的位置：每个 {card: 明的那张（按钮）, under: 盖着的那张, close: 叉}；不是天赋时是空的
var slots: Array = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)


## 按队首那一项重画；队列空着时藏起来
func show_state(state_: RunState) -> void:
	state = state_
	visible = not state.pending.is_empty()
	for slot in slots:
		for node in slot.values():
			remove_child(node)
			node.queue_free()
	slots = []
	if visible and state.pending[0].kind == "talent":
		_build_talents()
	_layout()
	queue_redraw()


func is_talent() -> bool:
	return visible and state.pending[0].kind == "talent"


## 卡包的牌（n 张，宽 card_w）在这一块里水平居中，各自的中心 x（画布坐标）
func card_xs(n: int, card_w: float) -> Array:
	var gap: float = CARD_GAP[global_var.touch]
	var inner := size.x - 2 * PAD
	var room := minf(gap, (inner - n * card_w) / maxf(1, n - 1))
	var total := n * card_w + (n - 1) * room
	var x0 := position.x + PAD + (inner - total) / 2
	if cards_left != x0 - position.x:
		cards_left = x0 - position.x
		queue_redraw()
	var xs := []
	for i in n:
		xs.append(x0 + i * (card_w + room) + card_w / 2)
	return xs


func _draw() -> void:
	if state == null or not visible:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var talent := is_talent()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.07, 0.15, 0.96) if talent else Color(0.12, 0.09, 0.04, 0.96)
	box.set_corner_radius_all(8)
	box.border_color = GOLD
	box.set_border_width_all(2)
	box.shadow_color = Color(1, 0.78, 0.39, 0.28)
	box.shadow_size = 30
	draw_style_box(box, rect)
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = Color(GOLD, 0.25)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(6)
	draw_style_box(inner, rect.grow(-6))
	for x in [0.0, size.x]:
		var c := Vector2(x, size.y / 2)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)]), Color.BLACK)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), GOLD)
	if not talent:
		_draw_gain()
		return
	# 删空了的位置：虚线框
	var geometry := _talent_geometry()
	for i in RunState.TALENT_SLOTS:
		if state.pending[0].slots[i].is_empty():
			DragLayer.dashed_rect(self, Rect2(geometry.xs[i], geometry.top, geometry.w, geometry.h), Color(GOLD, 0.3), 1.5, 16)


## 天赋给的"几张里选 1 张"一次拿几张（大于 1 时写出来）；别的是 0
func gain() -> int:
	var head: Dictionary = state.pending[0] if state and state.pending else {}
	return int(head.get("gain", 1)) if head.get("kind", "") == "pick" and int(head.get("gain", 1)) > 1 else 0


## 牌左边的空里两行："选 1 张"、"获得 N 张"（金色、大一些）
func _draw_gain() -> void:
	var n := gain()
	if n == 0:
		return
	var center := Vector2((PAD + cards_left) / 2, size.y / 2)
	var top := tr("ui.adventure.pick_one")
	var bottom := tr("ui.adventure.gain_n") % n
	_centered(top, SANS_MEDIUM, 26, center - Vector2(0, 24), Color(1, 0.94, 0.84, 0.8))
	_centered(bottom, SERIF_HEAVY, 36, center + Vector2(0, 22), GOLD)


func _centered(text: String, font: Font, font_size: int, center: Vector2, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(center.x - width / 2, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0, 0, 0, 0.7))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


# ---------- 天赋 ----------

func _build_talents() -> void:
	var head: Dictionary = state.pending[0]
	for i in RunState.TALENT_SLOTS:
		var stack: Array = head.slots[i]
		if stack.is_empty():
			slots.append({})
			continue
		var slot := {}
		if stack.size() > 1:
			slot.under = _talent_back(head.quality)
			add_child(slot.under)
		slot.card = _talent_card(stack[0], head.quality, i)
		add_child(slot.card)
		if state.can_discard(i) == "":
			var close := HitButton.make(CLOSE_ICON, X_RADIUS[global_var.touch] * 2)
			close.name = "Discard%d" % i
			close.theme_type_variation = &"PlainButton"
			close.icon = null
			close.draw.connect(_draw_close.bind(close))
			close.pressed.connect(func(): discarded.emit(i))
			add_child(close)
			slot.close = close
		slots.append(slot)


## 天赋的排法（样稿 talentStripHTML）：3 张横的牌在这一块里居中，左上角的 x、上边、宽、高
func _talent_geometry() -> Dictionary:
	var touch: bool = global_var.touch
	var xr: float = X_RADIUS[touch]
	var gap: float = TALENT_GAP[touch]
	var top: float = TALENT_TOP[touch]
	var bottom := size.y - 12 - UNDER
	var w0 := (size.x - 2 * PAD - 2 * gap - 2 * xr) / 3
	var h := minf(bottom - top, w0 / 1.3)
	var w := minf(w0, h * 1.45)
	var total := 3 * w + 2 * gap
	var x0 := PAD + (size.x - 2 * PAD - total) / 2
	return {"xs": [x0, x0 + w + gap, x0 + 2 * (w + gap)], "top": top, "w": w, "h": h}


func _layout() -> void:
	if slots.is_empty():
		return
	var geometry := _talent_geometry()
	var xr: float = X_RADIUS[global_var.touch]
	for i in slots.size():
		var slot: Dictionary = slots[i]
		if slot.is_empty():
			continue
		var at := Vector2(geometry.xs[i], geometry.top)
		var card_size := Vector2(geometry.w, geometry.h)
		slot.card.position = at
		slot.card.size = card_size
		if slot.has("under"):
			slot.under.position = at + Vector2.ONE * UNDER
			slot.under.size = card_size
		if slot.has("close"):
			slot.close.size = Vector2.ONE * xr * 2
			slot.close.position = at + Vector2(geometry.w + X_OUT - xr, -X_OUT - xr)


## 一张素的天赋：品质的外框和底色，类别的名字，说明（数按数据填好）；整张是按钮
func _talent_card(id: String, quality: int, index: int) -> Button:
	var style: Dictionary = QUALITY[quality]
	var card := Button.new()
	card.name = "Talent%d" % index
	card.theme_type_variation = &"PlainButton"
	card.focus_mode = FOCUS_NONE
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.set_meta("talent", id)
	card.pressed.connect(func(): chose.emit(index))
	card.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = style.bg.lightened(0.05) if card.is_hovered() else style.bg
		box.set_corner_radius_all(16)
		box.border_color = style.line
		box.set_border_width_all(3)
		box.shadow_color = Color(style.line, 0.35) if card.is_hovered() else Color(0, 0, 0, 0.55)
		box.shadow_size = 18
		card.draw_style_box(box, Rect2(Vector2.ZERO, card.size)))
	card.mouse_entered.connect(card.queue_redraw)
	card.mouse_exited.connect(card.queue_redraw)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 20)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	var title := Label.new()
	title.text = "talent_category." + TalentDB.talent(id).category
	title.add_theme_font_override("font", SERIF_HEAVY)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", style.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(title)
	var rule := ColorRect.new()
	rule.color = Color(style.line, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(rule)
	var desc := Label.new()
	desc.text = TalentDB.desc(id)
	desc.add_theme_font_override("font", SANS_MEDIUM)
	desc.add_theme_font_size_override("font_size", 26)
	desc.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(desc)
	card.add_child(column)
	return card


## 下面盖着的那张：同一品质的框，暗的，不画内容
func _talent_back(quality: int) -> Control:
	var style: Dictionary = QUALITY[quality]
	var back := Control.new()
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = style.bg.darkened(0.45)
		box.set_corner_radius_all(16)
		box.border_color = style.line.darkened(0.35)
		box.set_border_width_all(3)
		back.draw_style_box(box, Rect2(Vector2.ZERO, back.size)))
	return back


## 叉：暗红的圆、浅红的边和叉
func _draw_close(button: Button) -> void:
	var c := button.size / 2
	var r := button.size.x / 2
	button.draw_circle(c, r + 2, Color.BLACK, true, -1, true)
	button.draw_circle(c, r, Color("ff8a7a") if button.is_hovered() else Color("c8584a"), true, -1, true)
	button.draw_circle(c, r - 1.5, Color("4a1016"), true, -1, true)
	var icon := r * 1.1
	button.draw_texture_rect(CLOSE_ICON, Rect2(c - Vector2.ONE * icon / 2, Vector2.ONE * icon), false, Color("ffd0c8"))
