class_name TalentLayer
extends Modal
## 选天赋的弹窗（docs/plans/talent-popup.md 4.1，没有样稿，按计划的排法直接做）：整屏压暗的一层，盖在备战页面上。
## - 左上角标题"选择天赋"，旁边写第几次（"1 / 3"）。
## - 中间三个位置并排，每个位置一张大的天赋卡（TalentCard，高约屏幕的一半，手机、电脑同一个排法：card_size），下面还盖着一张时
##   往右下错开露出它的背面。点明的那张就是选它（chose，不确认）。
## - 每张明的右上角一个叉（暗红的圆，手机上点击范围 110），点一下就删、不确认（discarded）：删掉的那张烧散（Dissolve），
##   下面那张移上来、翻开、发一下白光（页面把删除的事件交给 show_state 时播）；删空的位置画虚线框；一共只剩 1 张时没有叉。
##   能不能删问 RunState.can_discard_talent。
## - 选中（play_chosen，约 CHOSEN 秒）：那张缩小、徽章飞到左下角牌子上这一次的座，别的一起淡出，播完去掉这一层（页面接着播天赋做的事）。
## - 收起：右下角主按钮的位置是"收起"（盖在页面的主按钮上，同样大小），点压暗的空白处、Esc 也是；收起就是关掉这一层，状态不变。
## - 右上角的齿轮还在最上面（盖在页面的齿轮上，打开页面的同一个菜单）。
## 数都问 RunState，这里只排。

signal chose(index: int)
signal discarded(index: int)

const GOLD := Color("ffd98a")
## 压暗的底色
const DIM := Color(0.016, 0.024, 0.063, 0.9)
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const CLOSE_ICON := preload("res://assets/ui/icons/close.png")
## 天赋卡的高是屏幕的几成；两边至少留的空、牌之间的空（叉的点击范围在牌外，手机上留够 110）
const CARD_HEIGHT := 0.5
const SIDE := 40.0
const GAP := {false: 90.0, true: 110.0}
## 下面盖着的那张往右下错开多少、叉的半径（手机上点击范围 110，大部分在牌外）、叉的圆心在牌角外面多远
const UNDER := 24.0
const X_RADIUS := {false: 28.0, true: 32.0}
const X_OUT := 8.0
## 删除的动画：烧散多久；下面那张等多久开始移上来、移多久、翻开的每一半多久、白光多久褪掉
const BURN := 0.5
const RISE_DELAY := 0.1
const RISE := 0.22
const FLIP := 0.12
const SHINE := 0.45
## 选中的动画多久
const CHOSEN := 0.4

var state: RunState
## 天赋的位置：每个 {card: 明的那张, under: 盖着的那张的背面, close: 叉, flip: 翻开时的背面}；删空的是 {}
var slots: Array = []
## 右下角的"收起"（盖在 main 上）
var fold_button := UiButton.new()
## 页面的主按钮："收起"按它的位置和大小摆
var main: Control
var _head := HBoxContainer.new()
var _stage := Label.new()
## 现在摆的是哪一次（offer 的 stage 和每个位置的牌）：变了才重新摆
var _key := ""
## 选中的动画在播（不接收点击、不收起，播完自己去掉）
var _leaving := false
var _tween: Tween


## 打开：盖在 page 上；main 是页面的主按钮（"收起"摆在它的位置），open_menu 是齿轮打开的菜单
static func open(page: Control, state_: RunState, main_: Control, open_menu: Callable) -> TalentLayer:
	var layer := TalentLayer.new()
	layer.state = state_
	layer.main = main_
	layer._build()
	page.add_child(layer)
	GameMenu.add_gear(layer, open_menu)
	layer.show_state(state_)
	return layer


## 天赋卡的大小：高是屏幕的一半，宽按天赋卡的比例；安全区里放不下三张（加上牌之间的空、盖着的那张错开的）时按宽缩小
static func card_size(view: Vector2, safe: Dictionary, touch: bool) -> Vector2:
	var room: float = view.x - safe.left - safe.right - 2 * SIDE - 2 * float(GAP[touch]) - UNDER
	var h := minf(view.y * CARD_HEIGHT, room / (3 * TalentCard.ASPECT))
	return Vector2(h * TalentCard.ASPECT, h)


func _build() -> void:
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 22)
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "ui.adventure.choose_talent"
	title.add_theme_font_size_override("font_size", 46)
	var gold := ShaderMaterial.new()
	gold.shader = Dialog.GOLD_TEXT_SHADER
	gold.set_shader_parameter("height", 64.0)
	title.material = gold
	_head.add_child(title)
	_stage.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_stage.add_theme_font_override("font", SANS_MEDIUM)
	_stage.add_theme_font_size_override("font_size", 28)
	_stage.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.75))
	_stage.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(_stage)
	add_child(_head)
	fold_button.name = "Fold"
	fold_button.text = "ui.adventure.fold"
	fold_button.touch_hit = true
	fold_button.pressed.connect(close)
	add_child(fold_button)
	# 页面重新布局之后主按钮会挪（它在战斗区的容器里，容器下一帧才排）："收起"跟着它
	resized.connect(_queue_layout)
	if main:
		main.item_rect_changed.connect(_queue_layout)
		main.get_parent().item_rect_changed.connect(_queue_layout)


func _ready() -> void:
	_queue_layout()


func _queue_layout() -> void:
	_layout.call_deferred()


## 收起（选中的动画在播时不收起：播完自己去掉）
func close() -> void:
	if not _leaving:
		queue_free()


## 选中的动画：第 index 个位置那张缩小，徽章飞到 seat（画布上的范围：左下角牌子上这一次的座），快到时淡掉；压暗的底、别的牌、叉、
## 标题、收起、齿轮一起淡出。这时不接收点击。播完去掉这一层，调 done（页面接着按发生了什么重新摆）
func play_chosen(index: int, seat: Rect2, done: Callable) -> void:
	_leaving = true
	var card: TalentCard = slots[index].card
	for child in get_children():
		if child is Control:
			child.mouse_filter = MOUSE_FILTER_IGNORE
	move_child(card, -1)
	var badge := card.badge_rect()
	card.pivot_offset = badge.get_center()
	var tween := create_tween().set_parallel()
	_tween = tween
	tween.tween_property(card, "position", seat.get_center() - global_position - badge.get_center(), CHOSEN) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card, "scale", Vector2.ONE * seat.size.y / badge.size.y, CHOSEN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card, "modulate:a", 0.0, CHOSEN * 0.3).set_delay(CHOSEN * 0.7)
	tween.tween_property(self, "self_modulate:a", 0.0, CHOSEN * 0.7)
	for child in get_children():
		if child != card and child is CanvasItem:
			tween.tween_property(child, "modulate:a", 0.0, CHOSEN * 0.4)
	tween.chain().tween_callback(func():
		queue_free()
		done.call())


## 按现在要选的天赋重画（同一次、牌没变就不动）。events 里有删掉天赋（discard）时：那张烧散，露出来的那张翻开
func show_state(state_: RunState, events: Array = []) -> void:
	state = state_
	var offer := state.talent_offer()
	if offer.is_empty():
		return
	var key := var_to_str([offer.stage, offer.slots])
	if key == _key:
		return
	_key = key
	_stage.text = "%d / %d" % [offer.stage, state.talent_order.size()]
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
	_build_slots(offer)
	_layout()
	if burned >= 0 and slots[burned].has("card"):
		_reveal(slots[burned])
	# 烧着的在最上面（露出来的那张从它下面移上来）
	for group in find_children("*", "CanvasGroup", false, false):
		move_child(group, -1)
	queue_redraw()


## 点压暗的空白处（不在牌和盖着的那张上）是收起
func _gui_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var geometry := _geometry()
		for i in RunState.TALENT_SLOTS:
			if Rect2(geometry.xs[i], geometry.top, geometry.w + UNDER, geometry.h + UNDER).has_point(event.position):
				return
		close()


## 压暗的底，删空了的位置画虚线框
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM)
	if slots.is_empty():
		return
	var geometry := _geometry()
	for i in slots.size():
		if not slots[i].has("card"):
			DragLayer.dashed_rect(self, Rect2(geometry.xs[i], geometry.top, geometry.w, geometry.h), Color(GOLD, 0.3), 1.5, 16)


func _build_slots(offer: Dictionary) -> void:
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
	# 齿轮、收起在牌的上面
	move_child(fold_button, -1)
	var gear := get_node_or_null("Gear")
	if gear:
		move_child(gear, -1)


## 三个位置的排法：天赋卡（card_size）在安全区里水平居中，上下在标题和屏幕底之间居中；每个位置左上角的 x、上边、宽、高
func _geometry() -> Dictionary:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var card := card_size(size, safe, touch)
	var gap: float = GAP[touch]
	var total := 3 * card.x + 2 * gap + UNDER
	var x0: float = safe.left + (size.x - safe.left - safe.right - total) / 2
	var head_bottom := _head.position.y + _head.size.y
	var bottom: float = size.y - safe.bottom
	var top := maxf(head_bottom + 24, (head_bottom + bottom - card.y - UNDER) / 2)
	return {"xs": [x0, x0 + card.x + gap, x0 + 2 * (card.x + gap)], "top": top, "w": card.x, "h": card.y}


## 标题在左上角（和页面左上角的返回同一个位置），收起在页面主按钮的位置，三个位置按 _geometry
func _layout() -> void:
	var safe := SafeArea.margins(get_viewport())
	_head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, HitButton.top_inset() + safe.top)
	_head.size = _head.get_combined_minimum_size()
	if is_instance_valid(main):
		var rect := main.get_global_rect()
		fold_button.position = rect.position - global_position
		fold_button.size = rect.size
		fold_button.add_theme_font_size_override("font_size", main.get_theme_font_size("font_size"))
	var geometry := _geometry()
	var r: float = X_RADIUS[global_var.touch]
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var at := Vector2(geometry.xs[i], geometry.top)
		var card_size_ := Vector2(geometry.w, geometry.h)
		if slot.has("card"):
			slot.card.position = at
			slot.card.size = card_size_
		if slot.has("under"):
			slot.under.position = at + Vector2.ONE * UNDER
			slot.under.size = card_size_
		if slot.has("close"):
			slot.close.size = Vector2.ONE * r * 2
			slot.close.position = at + Vector2(geometry.w + X_OUT - r, -X_OUT - r)
	queue_redraw()


## 删掉的那张：套一个烧散的 CanvasGroup，烧完去掉
func _burn(card: TalentCard) -> void:
	var group := Dissolve.group(60.0)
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
