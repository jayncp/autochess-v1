class_name PendingPanel
extends Control
## 待选的东西占着商店的位置（docs/plans/adventure-mvp-ui.md 4.3、4.4，样稿 mockups/adventure/pack_*.png、talent_*.png）：同样大的一块金框，
## 画待选的队列的队首那一项：
## - 打开的卡包、天赋给的"几张里选 1 张"：牌是 BuildBoard 的卡牌节点（点一下就是选它、细看和商店的牌一样），这里只画底板，
##   给出每张牌的中心（card_xs）；天赋给的一次拿几张（gain 大于 1）时，牌左边的空里写"选 1 张 / 获得 N 张"；
## - 天赋：3 个位置，每个位置一张天赋卡（TalentCard），下面还盖着一张时往右下错开露出它的背面；点明的那张就是选它（chose），
##   右上角的叉是删掉它（discarded），一共只剩 1 张时没有叉。删掉的牌烧散（Dissolve），下面那张移上来、翻开、发一下白光
##   （页面把删除的事件交给 show_state 时播）；删空了的位置画虚线框。能不能删问 RunState.can_discard。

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
## 删除的动画：烧散多久；下面那张等多久开始移上来、移多久、翻开的每一半多久、白光多久褪掉
const BURN := 0.5
const RISE_DELAY := 0.1
const RISE := 0.22
const FLIP := 0.12
const SHINE := 0.45
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const CLOSE_ICON := preload("res://assets/ui/icons/close.png")

var state: RunState
## 卡包的牌左边从哪里开始（本身的坐标，card_xs 算出来的）："选 1 张，获得 N 张"写在它左边的空里
var cards_left := 0.0
## 天赋的位置：每个 {card: 明的那张, under: 盖着的那张的背面, close: 叉, flip: 翻开时的背面}；不是天赋时是空的
var slots: Array = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)


## 按队首那一项重画；队列空着时藏起来。events 里有删掉天赋（discard）时：那张烧散，露出来的那张翻开
func show_state(state_: RunState, events: Array = []) -> void:
	state = state_
	visible = state.waiting() != ""
	var burned := -1
	for e in events:
		if e.type == "discard":
			burned = e.index
	if burned >= 0 and burned < slots.size() and slots[burned].has("card"):
		_burn(slots[burned].card)
		slots[burned].erase("card")
	for slot in slots:
		for node in slot.values():
			remove_child(node)
			node.queue_free()
	slots = []
	if is_talent():
		_build_talents()
	_layout()
	if burned >= 0 and is_talent() and slots[burned].has("card"):
		_reveal(slots[burned])
	# 烧着的在最上面（露出来的那张从它下面移上来）
	for group in find_children("*", "CanvasGroup", false, false):
		move_child(group, -1)
	queue_redraw()


func is_talent() -> bool:
	return visible and state.talent_offer() != {}


## 这一块画的那一项：先天赋，再待选的牌最上面那项
func head() -> Dictionary:
	if state == null:
		return {}
	var talent := state.talent_offer()
	return talent if talent else state.card_offer()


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
		if head().slots[i].is_empty():
			DragLayer.dashed_rect(self, Rect2(geometry.xs[i], geometry.top, geometry.w, geometry.h), Color(GOLD, 0.3), 1.5, 16)


## 天赋给的"几张里选 1 张"一次拿几张（大于 1 时写出来）；别的是 0
func gain() -> int:
	var top := head()
	return int(top.get("gain", 1)) if top.get("kind", "") == "pick" and int(top.get("gain", 1)) > 1 else 0


## 牌左边的空里两行："选 1 张"、"获得 N 张"（金色、大一些）
func _draw_gain() -> void:
	var n := gain()
	if n == 0:
		return
	var center := Vector2((PAD + cards_left) / 2, size.y / 2)
	var top := tr("ui.adventure.pick_one")
	var bottom := tr("ui.adventure.gain_n") % n
	EconPanel.centered(self, SANS_MEDIUM, top, center - Vector2(0, 24), 26, Color(1, 0.94, 0.84, 0.8), Color(0, 0, 0, 0.7))
	EconPanel.centered(self, SERIF_HEAVY, bottom, center + Vector2(0, 22), 36, GOLD, Color(0, 0, 0, 0.7))


# ---------- 天赋 ----------

func _build_talents() -> void:
	var offer := head()
	for i in RunState.TALENT_SLOTS:
		var stack: Array = offer.slots[i]
		if stack.is_empty():
			slots.append({})
			continue
		var slot := {}
		if stack.size() > 1:
			slot.under = TalentCard.back(offer.quality)
			add_child(slot.under)
		var card := TalentCard.make(stack[0])
		card.name = "Talent%d" % i
		card.pressed.connect(func(): chose.emit(i))
		slot.card = card
		add_child(card)
		if state.can_discard_talent(i) == "":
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


## 删掉的那张：套一个烧散的 CanvasGroup，烧完去掉
func _burn(card: TalentCard) -> void:
	var group := Dissolve.group(40.0)
	add_child(group)
	card.reparent(group)
	card.name = "Burning"
	card.disabled = true
	card.mouse_filter = MOUSE_FILTER_IGNORE
	var material: ShaderMaterial = group.material
	var tween := group.create_tween()
	tween.tween_method(func(v: float): material.set_shader_parameter("progress", v), 0.0, 1.0, BURN) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(group.queue_free)


## 露出来的那张：先是背面在原来盖着的地方，移上来，翻过来（横着收窄再展开），发一下白光
func _reveal(slot: Dictionary) -> void:
	var card: TalentCard = slot.card
	var at := card.position
	var flip := TalentCard.back(card.quality)
	flip.size = card.size
	flip.position = at + Vector2.ONE * UNDER
	flip.pivot_offset = card.size / 2
	add_child(flip)
	move_child(flip, card.get_index())
	slot.flip = flip
	card.visible = false
	card.pivot_offset = card.size / 2
	card.scale.x = 0.0
	var tween := flip.create_tween()
	tween.tween_interval(RISE_DELAY)
	tween.tween_property(flip, "position", at, RISE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flip, "scale:x", 0.0, FLIP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		flip.visible = false
		card.visible = true
		card.glow = 1.0
		var open := card.create_tween()
		open.tween_property(card, "scale:x", 1.0, FLIP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		open.tween_property(card, "glow", 0.0, SHINE))


## 叉：暗红的圆、浅红的边和叉
func _draw_close(button: Button) -> void:
	var c := button.size / 2
	var r := button.size.x / 2
	button.draw_circle(c, r + 2, Color.BLACK, true, -1, true)
	button.draw_circle(c, r, Color("ff8a7a") if button.is_hovered() else Color("c8584a"), true, -1, true)
	button.draw_circle(c, r - 1.5, Color("4a1016"), true, -1, true)
	var icon := r * 1.1
	button.draw_texture_rect(CLOSE_ICON, Rect2(c - Vector2.ONE * icon / 2, Vector2.ONE * icon), false, Color("ffd0c8"))
