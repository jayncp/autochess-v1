class_name AuctionLayer
extends Control
## 拍卖（样稿 mockups/versus/auction_*，规则 docs/plans/multiplayer.md 2.7）：备战页上盖着的整屏一层，拍卖和看结果的几秒里显示。
## - 上面：标题和拍什么、整场的倒计时（只数到规则的 20 秒；顺延的牌自己有小倒计时）、自己的金币；中间一排牌，每张下面是现价和领先的人；
## - 点一张牌选中（抬起、金框），下面出现"出价"，写要出多少（没人领先是 0，有人领先高 1）；同一张再点一下（双击）直接出；金币不够时"出价"灰着；
## - 领先着一张：这张亮自己的颜色、上面"你领先"，别的压暗、点不了；被顶掉：抖一下、写被谁顶掉，别的又能点；
## - 最后几秒有人出价的牌自己顺延，右上角有自己的倒计时；到了时间的牌变暗，定下来了；
## - 结束：每张牌下面写谁拿到、多少钱，随机分到的写"随机"，下面一个小倒计时，到点回备战页（牌落进手牌在 VersusBuild）；
## - 出价要等房主：等着时牌上转一个圈，这时不能再出。观战的看得到，没有金币和出价。
## 细看同商店牌：PC 悬停快看、右键细看；手机长按快看、松手细看。
## 都从 client.view() 画，页面每帧调 update，哪张牌变了只重画哪张。

const HEAD_H := {false: 150.0, true: 160.0}
const FOOT_H := {false: 120.0, true: 130.0}
const LINE_H := 64.0
const GAPS := {false: [18.0, 44.0], true: [24.0, 60.0]}
const BID_H := {false: 92.0, true: HitButton.PHONE_PRIMARY}
const LIFT := 26.0
## 双击：两下之间最多隔多久（毫秒）；"被顶掉"写多久（秒）
const DOUBLE := 400
const BEATEN_TIME := 2.5

var page: VersusBuild
var timer := VersusTimer.new()
var bid_button := UiButton.make("", &"PrimaryButton", Vector2(360, 92))
var lots: Array[Lot] = []
## 选中的是第几张、自己领先的是第几张，没有是 -1
var selected := -1
var mine := -1
var done := false
var _view := {}
var _title := UiLabel.title("ui.versus.auction", 56, 76.0)
var _kind := UiLabel.make("", UiStyle.SERIF_HEAVY, 30, Color("ffe9b0"))
var _head := VersusLook.row(22)
var _gold := Control.new()
var _ring := Control.new()
var _bid_row := VersusLook.row(10)
var _bid_word := UiLabel.make("ui.versus.bid", UiStyle.SERIF_HEAVY, 38, Color("fff3d0"))
var _bid_price := Control.new()
var _price := 0
## 这一场的牌（换了就全部重建）、自己手里的金币
var _ids := []
var _coins := 0
## 上一下点的是哪张、什么时候
var _tapped := [-1, 0]


static func create(page_: VersusBuild) -> AuctionLayer:
	var layer := AuctionLayer.new()
	layer.page = page_
	return layer


func _init() -> void:
	name = "AuctionLayer"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 40
	visible = false
	add_child(VersusLook.dim(0.97))
	_head.add_child(_title)
	_kind.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(_kind)
	add_child(_head)
	timer.name = "Timer"
	timer.wide = true
	add_child(timer)
	_gold.name = "Gold"
	_gold.mouse_filter = MOUSE_FILTER_IGNORE
	_gold.draw.connect(_draw_gold)
	add_child(_gold)
	bid_button.name = "Bid"
	bid_button.touch_hit = true
	bid_button.focus_mode = FOCUS_NONE
	Audio.quiet(bid_button)
	bid_button.pressed.connect(func(): bid(selected))
	_bid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bid_row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bid_word.size_flags_vertical = SIZE_SHRINK_CENTER
	_bid_row.add_child(_bid_word)
	_bid_price.mouse_filter = MOUSE_FILTER_IGNORE
	_bid_price.custom_minimum_size = Vector2(110, 44)
	_bid_price.size_flags_vertical = SIZE_SHRINK_CENTER
	_bid_price.draw.connect(func(): Coin.draw_amount(_bid_price, Vector2(0, 22), 20, str(_price), 44, Color.WHITE, bid_button.disabled))
	_bid_row.add_child(_bid_price)
	bid_button.add_child(_bid_row)
	add_child(bid_button)
	_ring.name = "Ring"
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_ring.custom_minimum_size = Vector2(84, 84)
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	resized.connect(_layout)


## 点空白处取消选中
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_select(-1)


# ---------- 出价 ----------

## 能不能对第 i 张动手（领先着、看结果、定下来了、观战、在等上一次的结果时都不行）
func open_for(i: int) -> bool:
	return not done and mine < 0 and _view.me >= 0 and not _view.paused and not page.bidding() and i >= 0 and i < lots.size() and not lots[i].closed


## 点了第 i 张：选中；接着再点一下就是出价
func tap(i: int) -> void:
	var now := Time.get_ticks_msec()
	var twice: bool = _tapped[0] == i and now - _tapped[1] <= DOUBLE
	_tapped = [i, now]
	if not open_for(i):
		return
	if twice:
		_tapped = [-1, 0]
		bid(i)
	elif selected != i:
		Audio.play("click")
		_select(i)


func bid(i: int) -> void:
	if not open_for(i):
		return
	var price := next_price(i)
	if price > maxi(_coins, 0):
		UiDraw.shake(lots[i].holder)
		return
	page.send_bid(i, price, lots[i])


func next_price(i: int) -> int:
	var lot: Dictionary = _view.auction[i]
	return 0 if lot.leader < 0 else lot.price + 1


func _select(i: int) -> void:
	selected = i
	if i >= 0:
		lots[i].beaten_until = 0
	update(_view, page.client.seconds())


# ---------- 画 ----------

## view 是现在的状态，seconds 是阶段的第几秒；每帧调
func update(view: Dictionary, seconds: float) -> void:
	visible = view.phase in [VersusRun.AUCTION, VersusRun.RESULT] and not view.auction.is_empty()
	if not visible:
		_ids = []
		return
	_view = view
	var ids: Array = view.auction.map(func(lot): return lot.card)
	if ids != _ids:
		_ids = ids
		_rebuild()
	done = view.phase == VersusRun.RESULT
	var rules: Dictionary = page.state.config.versus.auction
	timer.show_time(rules.seconds - seconds, rules.seconds, rules.seconds - seconds <= rules.extend)
	timer.visible = not done
	_ring.visible = done
	if done:
		_ring.set_meta("left", view.total - seconds)
		_ring.set_meta("total", view.total)
		_ring.queue_redraw()
	_title.text = "ui.versus.auction_done" if done else "ui.versus.auction"
	var me: int = view.me
	_gold.visible = me >= 0
	if _coins != page.state.gold:
		_coins = page.state.gold
		_gold.queue_redraw()
	var was := mine
	mine = view.auction.find_custom(func(lot): return me >= 0 and lot.leader == me)
	if was >= 0 and mine < 0 and not done:
		lots[was].beaten_until = Time.get_ticks_msec() + roundi(BEATEN_TIME * 1000)
		UiDraw.shake(lots[was].holder)
	if mine >= 0 or done or selected >= 0 and seconds >= view.auction[selected].ends:
		selected = -1
	for i in lots.size():
		var lot: Dictionary = view.auction[i]
		var extended: bool = not done and lot.ends > rules.seconds + 0.01 and seconds < lot.ends
		lots[i].show_lot({
			"lot": lot, "who": view.seats[lot.leader].name if lot.leader >= 0 else "", "avatar": view.seats[lot.leader].avatar if lot.leader >= 0 else "",
			"selected": i == selected, "mine": i == mine, "closed": not done and seconds >= lot.ends,
			"dim": mine >= 0 and i != mine and not done and not extended, "left": ceili(lot.ends - seconds) if extended else 0,
			"beaten": Time.get_ticks_msec() < lots[i].beaten_until and lot.leader >= 0 and lot.leader != me and not done, "done": done})
	bid_button.visible = selected >= 0
	if selected >= 0:
		var price := next_price(selected)
		var poor := price > maxi(_coins, 0)
		if price != _price or poor != bid_button.disabled:
			_price = price
			bid_button.disabled = poor
			bid_button.material = VersusFace.gray() if poor else null  # 整个是灰的，不是主题里暗金色的
			_bid_row.modulate = Color(0.7, 0.7, 0.7, 0.85) if poor else Color.WHITE
			_bid_price.custom_minimum_size.x = Coin.amount_width(20, str(price), 44)
			_bid_price.queue_redraw()


func _rebuild() -> void:
	for lot in lots:
		lot.queue_free()
		remove_child(lot)
	lots = []
	selected = -1
	mine = -1
	for i in _ids.size():
		var lot := Lot.new()
		lot.name = "Lot%d" % i
		lot.setup(self, i, _ids[i])
		add_child(lot)
		lots.append(lot)
	if _ids:
		var data := CardDB.card(_ids[0])
		# 拍的是哪一星按这一回合的规则写（不够时补了低一星的，不跟着牌变）
		var stars: Array = page.state.config.versus.auctions.filter(func(a): return a.turn == _view.turn).map(func(a): return int(a.star))
		_kind.text = tr("ui.versus.auction_character" if data.type == "character" else "ui.versus.auction_equipment") % (stars[0] if stars else int(data.star))
	_layout()


func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport()) if is_inside_tree() else {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
	var inset := 24.0 if touch else 40.0
	var x0: float = safe.left + inset
	var x1: float = size.x - safe.right - inset
	var bottom := size.y - maxf(24, safe.bottom)
	var top: float = HitButton.top_inset() + safe.top
	_head.size = _head.get_combined_minimum_size()
	_head.position = Vector2(x0, top + (GameMenu.GEAR_SIZE - _head.size.y) / 2)
	timer.size = Vector2(620 if touch else 480, GameMenu.GEAR_SIZE)
	timer.font_size = 58
	timer.position = Vector2((size.x - timer.size.x) / 2, top)
	_gold.size = Vector2(170, GameMenu.GEAR_SIZE)
	_gold.position = Vector2(size.x - safe.right - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE - 30 - _gold.size.x, top)
	var count := lots.size()
	if count == 0:
		return
	var gap: float = GAPS[touch][1 if count <= 5 else 0]
	var full := BoardLayout.card_height(1, false)
	var head: float = HEAD_H[touch]
	var foot: float = FOOT_H[touch]
	var room := bottom - head - foot - LINE_H - 12 - 40
	var s := minf(0.9 if count <= 5 else 1.0, minf((x1 - x0 - (count - 1) * gap) / count / CardFace.WIDTH, room / full))
	var card := Vector2(CardFace.WIDTH, full) * s
	var left := (size.x - count * card.x - (count - 1) * gap) / 2
	var y := head + 34 + (room - card.y) / 2
	for i in count:
		lots[i].position = Vector2(left + i * (card.x + gap), y)
		lots[i].place(card, s)
	var bid_h: float = BID_H[touch]
	bid_button.size = Vector2(360, bid_h)
	bid_button.position = Vector2((size.x - 360) / 2, bottom - bid_h - 8)
	_ring.size = _ring.custom_minimum_size
	_ring.position = Vector2((size.x - _ring.size.x) / 2, bottom - 110)


func _draw_gold() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.024, 0.063, 0.86)
	box.border_color = Color(UiStyle.GOLD, 0.5)
	box.set_border_width_all(2)
	box.set_corner_radius_all(33)
	var text := EconPanel.gold_text(_coins)
	var width := Coin.amount_width(22, text, 40) + 40
	_gold.draw_style_box(box, Rect2(_gold.size.x - width, 0, width, _gold.size.y))
	Coin.draw_amount(_gold, Vector2(_gold.size.x - width + 14, _gold.size.y / 2), 22, text, 40, Color.WHITE)


## 看结果的几秒：一圈慢慢少掉，中间写还剩几秒
func _draw_ring() -> void:
	var left: float = maxf(_ring.get_meta("left", 0.0), 0.0)
	var c := _ring.size / 2
	_ring.draw_arc(c, 38, 0, TAU, 48, Color(1, 1, 1, 0.14), 6, true)
	var part: float = clampf(left / maxf(_ring.get_meta("total", 1.0), 0.01), 0, 1)
	if part > 0:
		_ring.draw_arc(c, 38, -PI / 2, -PI / 2 + TAU * part, 48, UiStyle.GOLD, 6, true)
	UiDraw.centered(_ring, UiStyle.SANS_BOLD, "%d" % ceili(left - 0.001), c + Vector2(-6, 0), 38, Color.WHITE)
	UiDraw.centered(_ring, UiStyle.SANS_BOLD, "s", c + Vector2(15, 5), 20, Color(1, 1, 1, 0.75))


## 一张牌：卡面、下面的现价和领先的人、上面的几个牌子。自己接点击
class Lot extends Control:
	var layer: AuctionLayer
	var index := 0
	var card := ""
	## 卡面的容器（抬起、抖、转圈都在它上面）
	var holder := Control.new()
	var face := CardFace.new()
	var line := Control.new()
	var look := {}
	var closed := false
	## "被谁顶掉"写到什么时候（毫秒）
	var beaten_until := 0
	var _glow := Control.new()
	var _tags := Control.new()
	var _press := Vector2.INF
	var _size := Vector2.ZERO

	func setup(layer_: AuctionLayer, i: int, id: String) -> void:
		layer = layer_
		index = i
		card = id
		mouse_filter = MOUSE_FILTER_IGNORE
		holder.name = "Card"
		holder.mouse_filter = MOUSE_FILTER_STOP
		holder.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		holder.gui_input.connect(_on_input)
		var ids := _face_ids()
		holder.mouse_entered.connect(func(): layer.page.peek.hover_on(ids[0], ids[1], holder.get_global_rect()))
		holder.mouse_exited.connect(func(): layer.page.peek.cancel())
		add_child(holder)
		_glow.mouse_filter = MOUSE_FILTER_IGNORE
		_glow.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_glow.draw.connect(_draw_glow)
		holder.add_child(_glow)
		face.show_cards(ids[0], ids[1])
		holder.add_child(face)
		_tags.mouse_filter = MOUSE_FILTER_IGNORE
		_tags.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		holder.add_child(_tags)
		line.name = "Line"
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.draw.connect(_draw_line)
		add_child(line)

	func _face_ids() -> Array:
		return [card, ""] if CardDB.card(card).type == "character" else ["", card]

	func place(card_size: Vector2, scale_: float) -> void:
		_size = card_size
		size = Vector2(card_size.x, card_size.y + 12 + LINE_H)
		holder.size = card_size
		holder.position = Vector2(0, -LIFT if look.get("selected", false) else 0.0)
		face.display_scale = scale_
		face.position = card_size / 2
		line.position = Vector2(0, card_size.y + 12)
		line.size = Vector2(card_size.x, LINE_H)
		_fill()

	## 现在的样子（update 里拼的那几项），没变就不动
	func show_lot(now: Dictionary) -> void:
		closed = now.closed
		if now == look:
			return
		var moved: bool = now.selected != look.get("selected", false)
		look = now
		if moved:
			var tween := holder.create_tween()
			tween.tween_property(holder, "position:y", -LIFT if now.selected else 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fill()

	func _fill() -> void:
		if look.is_empty() or _size == Vector2.ZERO:
			return
		modulate = Color(0.42, 0.42, 0.46) if look.dim else (Color(0.6, 0.6, 0.64) if look.closed and not look.mine else Color.WHITE)
		z_index = 1 if look.selected or look.mine or look.beaten else 0
		_glow.queue_redraw()
		for child in _tags.get_children() + line.get_children():
			child.get_parent().remove_child(child)
			child.queue_free()
		line.queue_redraw()
		if look.lot.leader >= 0:
			var fixed := _price_width() + 6 + 46 + 5
			var face_ := VersusFace.make(look.avatar, 46, look.lot.leader)
			var who := VersusLook.name_label(look.who, 20, UiStyle.SEATS[look.lot.leader], maxf(_size.x - fixed - 18, 30))
			var width: float = fixed + who.custom_minimum_size.x
			var x := (_size.x - width) / 2 + _price_width() + 6
			for pair in [[face_, x], [who, x + 51]]:
				line.add_child(pair[0])
				pair[0].size = pair[0].get_combined_minimum_size()
				pair[0].position = Vector2(pair[1], (LINE_H - pair[0].size.y) / 2)
		if look.mine and not look.done:
			_tag(_pill([VersusLook.icon_rect("check", 24, Color("10131f")), UiLabel.make("ui.versus.you_lead", UiStyle.SERIF_HEAVY, 24, Color("10131f"))],
				UiStyle.SEATS[look.lot.leader], 22), "Mine", Vector2(_size.x / 2, -32))
		if look.beaten:
			var words := tr("ui.versus.beaten").split("%s")
			var tag := _pill([UiLabel.make(words[0], UiStyle.SANS_BOLD, 24, Color.WHITE),
				VersusLook.name_label(look.who, 24, UiStyle.SEATS[look.lot.leader], 130), UiLabel.make(words[1], UiStyle.SANS_BOLD, 24, Color.WHITE)], Color("a0202a"), 8)
			_tag(tag, "Beaten", Vector2(_size.x / 2, _size.y * 0.34))
			tag.pivot_offset = tag.size / 2
			tag.rotation_degrees = -4
		if look.left > 0:
			var clock := Control.new()
			clock.mouse_filter = MOUSE_FILTER_IGNORE
			clock.custom_minimum_size = Vector2(64, 64)
			clock.set_meta("left", look.left)
			clock.draw.connect(func():
				clock.draw_circle(Vector2(32, 32), 32, Color("ff8a7a"), true, -1, true)
				clock.draw_circle(Vector2(32, 32), 29, Color("7a1018"), true, -1, true)
				UiDraw.centered(clock, UiStyle.SANS_BOLD, str(clock.get_meta("left")), Vector2(32, 32), 36, Color.WHITE))
			_tag(clock, "Left", Vector2(_size.x - 18, 18))

	func _tag(tag: Control, name_: String, center: Vector2) -> void:
		tag.name = name_
		_tags.add_child(tag)
		tag.size = tag.get_combined_minimum_size()
		tag.position = center - tag.size / 2

	func _pill(parts: Array, color: Color, radius: int) -> PanelContainer:
		var tag := PanelContainer.new()
		tag.mouse_filter = MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.border_color = Color.BLACK
		box.set_border_width_all(2)
		box.set_corner_radius_all(radius)
		box.shadow_color = Color(color, 0.6)
		box.shadow_size = 12
		box.content_margin_left = 18
		box.content_margin_right = 18
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		tag.add_theme_stylebox_override("panel", box)
		var inside := VersusLook.row(8)
		for part in parts:
			inside.add_child(part)
		tag.add_child(inside)
		return tag

	## 牌后面的光：选中是金的，自己领先、拿到的是自己的颜色，刚被顶掉是红的
	func _draw_glow() -> void:
		var color := Color.TRANSPARENT
		if look.is_empty():
			return
		if look.beaten:
			color = Color("ff8a7a")
		elif look.mine:
			color = UiStyle.SEATS[look.lot.leader]
		elif look.selected:
			color = UiStyle.GOLD
		if color.a == 0:
			return
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.set_corner_radius_all(12)
		box.shadow_color = Color(color, 0.55)
		box.shadow_size = 26
		_glow.draw_style_box(box, Rect2(Vector2.ZERO, _glow.size).grow(5))

	## 现价那一段的字："免费""随机"，或者金币和数；宽多少
	func _price_text() -> String:
		if look.lot.random:
			return tr("ui.versus.random")
		return tr("ui.versus.free") if look.lot.price == 0 else ""

	func _price_width() -> float:
		var word := _price_text()
		if word:
			return UiStyle.SERIF_HEAVY.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 20 if look.lot.random else 26).x + (24 if look.lot.random else 0)
		return Coin.amount_width(17, str(look.lot.price), 34)

	func _draw_line() -> void:
		if look.is_empty():
			return
		var led: bool = look.lot.leader >= 0
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.016, 0.024, 0.063, 0.86)
		box.border_color = UiStyle.SEATS[look.lot.leader] if led else Color(1, 1, 1, 0.16)
		box.set_border_width_all(2)
		box.set_corner_radius_all(roundi(LINE_H / 2))
		line.draw_style_box(box, Rect2(Vector2.ZERO, line.size))
		var width := _price_width()
		var y := LINE_H / 2
		# 有领先的人时整段（价、头像、名字）居中，左边是价
		var x := (line.size.x - width) / 2
		if led and line.get_child_count():
			x = line.get_child(0).position.x - 6 - width
		var word := _price_text()
		if look.lot.random:
			var tag := StyleBoxFlat.new()
			tag.bg_color = Color("263451")
			tag.border_color = Color("9fb2d6")
			tag.set_border_width_all(2)
			tag.set_corner_radius_all(17)
			line.draw_style_box(tag, Rect2(x, y - 17, width, 34))
			UiDraw.centered(line, UiStyle.SERIF_HEAVY, word, Vector2(x + width / 2, y), 20, Color("d4e0f6"))
		elif word:
			UiDraw.centered(line, UiStyle.SERIF_HEAVY, word, Vector2(x + width / 2, y), 26, Color("9fe0a8"))
		else:
			Coin.draw_amount(line, Vector2(x, y), 17, str(look.lot.price), 34, Color.WHITE)

	## 左键点一下是选中（再点是出价），右键、长按之后松手是细看
	func _on_input(event: InputEvent) -> void:
		var peek := layer.page.peek
		var ids := _face_ids()
		if event is InputEventMouseMotion:
			if _press != Vector2.INF and event.global_position.distance_to(_press) > CardPeek.TAP_DISTANCE:
				_press = Vector2.INF
				peek.cancel()
			return
		if not event is InputEventMouseButton:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			peek.cancel()
			CardDetail.open(layer.page, ids[0], ids[1])
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_press = event.global_position
			peek.press_on(ids[0], ids[1], holder.get_global_rect())
		elif event.button_index == MOUSE_BUTTON_LEFT and _press != Vector2.INF:
			_press = Vector2.INF
			if peek.press_off():
				CardDetail.open(layer.page, ids[0], ids[1])
			else:
				layer.tap(index)
