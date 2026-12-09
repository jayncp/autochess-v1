class_name BuildBoard
extends BoardDrag
## 冒险模式备战页面的卡牌和拖放（docs/plans/shop-build-ui.md 第 4 节、adventure-mvp-ui.md 4.1、4.3）。拖动的公共部分见 BoardDrag。
## 状态只在 RunState：这里按它摆卡（sync），每个拖放、点击翻译成 RunState 的一个操作，结果交给页面（page.apply）。
## 手牌、队列里的卡牌节点和 RunState 里的那一项（字典）一一对应（搬动时整个字典搬，所以节点跟着它走、有移动的动画）。
## - 商店的牌：点一下就买（进手牌）；买不起的点了不买、拖不动，抖一下；拖到手牌区进手牌，拖到卡位上场 / 替换 / 装备；
##   PC 右键、手机长按出快看后原地松开打开细看面板（没有按钮）。
## - 手牌、场上的牌：点一下打开细看面板（上场、卖出、拆开 / 回手牌、卸下装备、卖出）；双击手牌的角色上场到第一个空卡位，没有空位抖一下；
##   拖到卡位、手牌区（按松手的位置排进去，等于整理顺序）、右下角的卖出。手牌区和卖出之间的空带算放回手牌。
##   手牌里带装备的角色拖起来，松手后还在手牌里（手牌区、空带、别处弹回、原位置）就拆成两张，装备紧跟在后面。
## - 效果牌（卡包、快速升级、清仓，在手牌最后）：点一下抬起、发光，卡图上出"打开 / 使用"（不能用时灰着，问 RunState.can_use），
##   点别处收回；拖动只能在手牌里挪，拖到卡位上那一格变红写"放不了"，松手弹回；不能卖（拖的时候没有卖出那一条）。
## - 待选的牌（打开的卡包、天赋给的几张里选 1 张）：占着商店的位置（中心由页面给），下面写"已有 N"；点一下就是选它，
##   长按、PC 右键细看（同商店的牌）；拿不起来。
## 拖动时能放的区域和动作名都问 RunState.can_drop。

## 卡位、手牌之间移动的时长（放回原处用 BoardDrag.MOVE_TIME）
const SETTLE_TIME := 0.14
## PC 悬停在商店的牌上抬起多少
const HOVER_LIFT := 6.0
## 一次得到几张牌：依次飞进手牌的间隔、每张飞多久
const GAIN_STAGGER := 0.1
const GAIN_FLY := 0.25
## 点了的效果牌抬起多少；"打开 / 使用"按钮的高（PC、手机）
const ITEM_LIFT := 22.0
const VERB_HEIGHT := {false: 64.0, true: 84.0}
const SPARK := preload("res://assets/ui/icons/spark.png")

var page
var state: RunState:
	get:
		return page.state
## 商店每一格的卡牌节点（空格是 null）
var shop_cards: Array = []
## 手牌、队列里的卡牌节点：[RunState 里的那一项, 节点]
var _pairs: Array = []
## 队列的卡位（CardSlot），由页面建好
var slots: Array = []
var hand_node
## 页面给的位置：商店每一格的中心、卡牌的样子
var shop_centers: Array = []
var shop_scale := 0.68
var lineup_scale := 0.7
## 拖动时的大图放在商店那一排
var preview := Rect2()
## 手牌区（拖动时"放回手牌"）、两边的空带、右下角卖出（判定范围、底色）
var hand_zone := Rect2()
var band_zones: Array = []
var sell_rect := Rect2()
var sell_paint := Rect2()
## PC 上鼠标悬停的牌（卡牌节点）；没有为 null
var hovered = null
## 商店展开着（收起成细栏时没有商店牌的节点，买在细栏的简写上）
var show_shop := true
## 得到的牌从这里亮出来（屏幕中间；卡包里选的是那张牌的位置）
var gain_origin := Vector2(960, 540)
## 这一次操作的那张牌在哪（拆开、卖出时卸下来的装备从这里出来）；没有为 null，用手牌那一排的右端
var _spawn = null
## 待选的牌（队首是卡包或天赋给的几张里选 1 张时）：节点、每张的中心（页面给）；打开卡包的动画播着时藏着
var pending_cards: Array = []
var pending_centers: Array = []
var pending_hidden := false:
	set(value):
		pending_hidden = value
		for card in pending_cards:
			if is_instance_valid(card):
				card.visible = not value
## 点了的效果牌（抬起着，卡图上是"打开 / 使用"）；没有为 null
var lifted = null
var verb := UiButton.new()
## 这一下按在别处收回了哪张（紧接着的点一下落在它上面时不再抬起）
var _lowered = null


func _ready() -> void:
	verb.theme_type_variation = &"PrimaryButton"
	verb.visible = false
	verb.focus_mode = Control.FOCUS_NONE
	verb.touch_hit = true
	verb.z_index = 900
	verb.icon = SPARK
	verb.add_theme_font_size_override("font_size", 30)
	verb.pressed.connect(func():
		var card = lifted
		lower_item()
		if card and is_instance_valid(card):
			page.use_item(card))
	add_child(verb)


# ---------- 按状态摆卡 ----------

## 按 RunState 摆好商店、队列、手牌的卡牌节点：已有的节点移过去，新的生成（从商店买来的从那一格飞过去），没了的去掉。
## events 是刚做完的操作发生了什么：找买来的牌从哪一格来；得到的牌（不是买的：赢到的卡包、天赋给的、卡包里选的）从 gain_origin
## （画面中间，卡包里选的是那张牌的位置）依次飞进手牌，间隔 GAIN_STAGGER；有合成（awaken）时，合掉的两张不马上去掉，交给 MergeFx 飞到落点再去掉（触发合成的那张到位后才开始）
func sync(events: Array = [], speed := SETTLE_TIME) -> void:
	var bought := {}  # 得到的牌落在哪 -> 从商店第几格来
	var bought_slots := []
	var last_buy := -1
	var gains := 0  # 不是买来的、得到的牌
	var gain_order := {}  # 得到的牌落在哪 -> 第几张
	for e in events:
		if e.type == "buy":
			last_buy = e.slot
			bought_slots.append(e.slot)
		elif e.type == "gain" and last_buy >= 0:
			bought[str(e.to)] = last_buy
			last_buy = -1
		elif e.type == "gain":
			gain_order[str(e.to)] = gains
			gains += 1
	var staggered := {}  # 新生成、要依次飞进来的节点 -> 第几张
	var kept := []
	var new_pairs := []
	var hand_cards := []
	for i in state.hand.size():
		var pair := _pair_for(state.hand[i], bought.get(str([RunState.HAND, i]), -1))
		new_pairs.append(pair)
		hand_cards.append(pair[1])
		if gains > 0 and not _has_node(state.hand[i]) and gain_order.has(str([RunState.HAND, i])):
			staggered[pair[1]] = gain_order[str([RunState.HAND, i])]
	for k in RunState.LINEUP_SIZE:
		var slot: CardSlot = slots[k]
		slot.card_in_slot = null
		var item: Dictionary = state.lineup_slots[k]
		if item.is_empty():
			continue
		var pair := _pair_for(item, bought.get(str([RunState.LINEUP, k]), -1))
		new_pairs.append(pair)
		var card = pair[1]
		card.face.shadow = false
		card.set_behind(false)
		card.set_look(lineup_scale, false)
		card.card_slot_card_is_in = slot
		slot.card_in_slot = card
		card.z_index = 0
		card.old_z_index = 0
		card.move_to(slot.position, speed)
	for pair in new_pairs:
		kept.append(pair[1])
	var leaving := []
	for pair in _pairs:
		if not pair[1] in kept and is_instance_valid(pair[1]):
			leaving.append(pair[1])
	_pairs = new_pairs
	for card in hand_cards:
		card.card_slot_card_is_in = null
		card.face.shadow = true
		card.set_behind(true)
	hand_node.player_hand = hand_cards
	hand_node.update_hand_positions(speed)
	for card in staggered:
		_fly_in(card, staggered[card])
	for e in events:
		if e.type == "awaken":
			_merge(e, leaving, bought_slots, gain_order, gains)
	for card in leaving:
		card.queue_free()
	lower_item()
	_sync_shop()
	_sync_pending()


## 状态整个换了（重来读回选定对手那一刻，手牌、队列都是新的对象）：去掉所有卡牌节点，下次 sync 按新的状态重新生成
func reset() -> void:
	for pair in _pairs:
		if is_instance_valid(pair[1]):
			pair[1].queue_free()
	_pairs = []
	for card in shop_cards:
		if card and is_instance_valid(card):
			card.queue_free()
	shop_cards = []
	hovered = null


## 一次得到几张牌：第 k 张从屏幕中间亮出来，等 k × GAIN_STAGGER 秒再飞进手牌
func _fly_in(card, k: int) -> void:
	card.stop_moving()
	card.position = gain_origin
	var tween: Tween = card.create_tween()
	tween.tween_interval(k * GAIN_STAGGER)
	tween.tween_property(card, "position", card.starting_position, GAIN_FLY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	card.set_meta("tween", tween)


## 一次合成：飞的两张从刚去掉的节点里找（同一张原卡的），不够的是买来的那张（商店那一格的节点）、
## 或者刚得到就合掉的那张（从屏幕中间生成一张）；落点是合成后的那一项的节点
func _merge(e: Dictionary, leaving: Array, bought_slots: Array, gain_order: Dictionary, gains: int) -> void:
	var base := CardDB.base_id(e.card)
	var flyers := []
	var delay := 0.0
	for card in leaving.duplicate():
		if flyers.size() < 2 and CardDB.base_id(card.card_id) == base:
			flyers.append(card)
			leaving.erase(card)
	for s in bought_slots:
		var shop_card = shop_cards[s] if s < shop_cards.size() else null
		if flyers.size() < 2 and shop_card and is_instance_valid(shop_card) and CardDB.base_id(shop_card.get_meta("shop_id")) == base:
			flyers.append(shop_card)
			shop_card.remove_meta("shop")
			shop_card.set_meta("bought", true)
			shop_card.get_meta("offer").queue_free()
			shop_card.face.hide_stars = false
			shop_card.face.modulate = Color.WHITE
			shop_cards[s] = null
	for from in e.from:
		if flyers.size() < 2 and gain_order.has(str(from)):
			var card = load_card.generate(base)
			card.position = gain_origin
			card.set_look(hand_node.shown_scale, false)
			add_child(card)
			flyers.append(card)
			if gains > 0:
				delay = maxf(delay, gain_order[str(from)] * GAIN_STAGGER + GAIN_FLY)
	MergeFx.play(self, card_at(e.at), flyers, e.card, delay)


func _has_node(item: Dictionary) -> bool:
	for pair in _pairs:
		if is_same(pair[0], item):
			return true
	return false


## 一项对应的卡牌节点：有就沿用（卡面跟着这一项换），没有就生成（from_shop 是从商店第几格买来的，-1 是别处来的）
func _pair_for(item: Dictionary, from_shop: int) -> Array:
	var ids := ids_of(item)
	for pair in _pairs:
		if is_same(pair[0], item):
			var card = pair[1]
			if card.card_id != ids[0] or card.equip_id != ids[1]:
				load_card.show_cards(card, ids[0], ids[1])
				if card.behind:
					card.set_behind(true)
			return [item, card]
	var card = load_card.generate(ids[0], ids[1])
	if from_shop >= 0 and shop_cards[from_shop]:
		card.position = shop_cards[from_shop].position
		card.set_look(shop_scale, false)
	elif from_shop >= 0:
		card.position = shop_centers[from_shop]
	else:
		card.position = _new_card_position()
	add_child(card)
	return [item, card]


## 新出现的牌（拆开的装备、合成后回手牌的装备）从哪里飞过去：操作的那张牌所在的地方，没有就是手牌那一排的右端
func _new_card_position() -> Vector2:
	return _spawn if _spawn != null else Vector2(hand_zone.end.x, hand_zone.get_center().y)


## 对一张牌做了操作（拖放、细看面板的按钮）：交给页面，卸下来的装备从这张牌的位置出来
func _apply_from(card, out: RunState.Outcome) -> void:
	_spawn = card.position
	page.apply(out, card)
	_spawn = null


## 商店：每格的牌（买走、刷不出的格子没有牌）；标注问 RunState
func _sync_shop() -> void:
	while shop_cards.size() < state.shop.size():
		shop_cards.append(null)
	for i in shop_cards.size():
		var id: String = state.shop[i] if i < state.shop.size() and show_shop else ""
		var card = shop_cards[i]
		if card and (not is_instance_valid(card) or card.get_meta("shop_id") != id):
			if is_instance_valid(card):
				card.queue_free()
			card = null
		if card == null and id != "":
			var ids := ids_of({"card": id, "equip": ""})
			card = load_card.generate(ids[0], ids[1])
			card.set_meta("shop_id", id)
			card.set_meta("shop", i)
			var offer := ShopOffer.new()
			card.set_meta("offer", offer)
			card.add_child(offer)
			add_child(card)
			card.set_look(shop_scale, false)
		shop_cards[i] = card
		if card:
			card.set_look(shop_scale, false)
			card.starting_position = shop_centers[i]
			card.move_to(shop_centers[i], 0)
			card.z_index = 0
			card.old_z_index = 0
			_label_offer(card, i)


## 待选的牌：队首是卡包或天赋给的几张里选 1 张时，在商店的位置摆出来（同商店的牌一样大），下面写"已有 N"；
## 角色已有 2 张（选它就合成）的带一圈金光。换了一批就重新生成
func _sync_pending() -> void:
	var head: Dictionary = state.pending[0] if state.pending else {}
	var ids: Array = head.cards if head.get("kind", "") in ["pack", "pick"] else []
	var shown := pending_cards.map(func(c): return c.get_meta("pending_id") if is_instance_valid(c) else "")
	if shown != ids or pending_cards.size() != pending_centers.size():
		for card in pending_cards:
			if is_instance_valid(card):
				card.queue_free()
		pending_cards = []
		for i in ids.size():
			var card = load_card.generate(ids_of({"card": ids[i]})[0], ids_of({"card": ids[i]})[1])
			card.set_meta("pending", i)
			card.set_meta("pending_id", ids[i])
			var offer := ShopOffer.new()
			card.set_meta("offer", offer)
			card.add_child(offer)
			add_child(card)
			card.visible = not pending_hidden
			pending_cards.append(card)
	for i in pending_cards.size():
		var card = pending_cards[i]
		var id: String = ids[i]
		card.set_look(shop_scale, false)
		if i < pending_centers.size():
			card.starting_position = pending_centers[i]
			card.move_to(pending_centers[i], 0)
		card.z_index = 0
		card.old_z_index = 0
		var near: bool = CardDB.card(id).type == "character" and not CardDB.is_awakened(id) and state.owned(id) == 2
		card.set_meta("near", near)
		card.face.glow = near
		card.get_meta("offer").set_owned(state.owned(id), near)


## 卡包里选的那张牌在画布上的范围（选了之后新的手牌从这里飞过去）
func pending_rect(i: int) -> Rect2:
	var card = pending_cards[i]
	return _rect(card)


func _label_offer(card, i: int) -> void:
	var id: String = state.shop[i]
	var near: bool = CardDB.card(id).type == "character" and state.owned(id) == 2
	card.get_meta("offer").set_info(state.buy_cost(id), state.owned(id), state.shop_stock[i], state.total_copies(id), state.can_buy(i) in ["no_gold", "blocked"], near)


## 一项的卡牌节点要的 [角色 id, 装备 id]：装备牌是 ["", 装备 id]；效果牌放在角色那一格
static func ids_of(item: Dictionary) -> Array:
	var id: String = item.get("card", "")
	if CardDB.has(id) and CardDB.card(id).type == "equipment":
		return ["", id]
	return [id, item.get("equip", "")]


## 卡牌节点在 RunState 里的位置 [区域, 下标]；找不到是 []（拖动时卡位已经不记着它，所以按对应的那一项在状态里找）
func place_of(card) -> Array:
	if card.has_meta("shop"):
		return [RunState.SHOP, card.get_meta("shop")]
	for pair in _pairs:
		if pair[1] != card:
			continue
		for i in state.hand.size():
			if is_same(state.hand[i], pair[0]):
				return [RunState.HAND, i]
		for k in RunState.LINEUP_SIZE:
			if is_same(state.lineup_slots[k], pair[0]):
				return [RunState.LINEUP, k]
	return []


## 某个位置上的卡牌节点（手牌、队列）
func card_at(at: Array):
	var item := state.item_at(at)
	for pair in _pairs:
		if is_same(pair[0], item):
			return pair[1]
	return shop_cards[at[1]] if at[0] == RunState.SHOP else null


# ---------- 点击 ----------

func can_pick(card) -> bool:
	if card.has_meta("pending"):
		return false
	if card.has_meta("shop"):
		return state.can_buy(card.get_meta("shop")) == ""
	return true


func tap_card(card) -> void:
	if card.has_meta("pending"):
		page.choose_pending(card.get_meta("pending"))
		return
	if card.has_meta("shop"):
		return_card(card)
		page.apply(state.buy(card.get_meta("shop")), card)
		return
	if ItemDB.has(card.card_id):
		# 抬着的那张再点一下是收回（按下时已经收回了的也算）
		var was_lifted: bool = card == lifted or card == _lowered
		_lowered = null
		return_card(card)
		if not was_lifted:
			lift_item(card)
		return
	super.tap_card(card)


# ---------- 效果牌 ----------

## 点了一张效果牌：抬起、发光，卡图上出"打开 / 使用"（不能用时灰着）
func lift_item(card) -> void:
	var at := place_of(card)
	if at.is_empty():
		return
	lifted = card
	card.face.glow = true
	card.z_index = 100
	card.move_to(card.starting_position - Vector2(0, ITEM_LIFT), MOVE_TIME)
	var size: Vector2 = card.face.get_size()
	verb.text = CardFace.item_verb(card.card_id)
	verb.disabled = state.can_use(at[1]) != ""
	verb.custom_minimum_size = Vector2(minf(size.x * 0.9, 220), VERB_HEIGHT[global_var.touch])
	verb.size = verb.custom_minimum_size
	verb.position = card.starting_position - Vector2(0, ITEM_LIFT + size.y * 0.16) - verb.size / 2
	verb.visible = true


## 收回抬起的效果牌
func lower_item() -> void:
	verb.visible = false
	if lifted and is_instance_valid(lifted):
		lifted.face.glow = false
		lifted.z_index = lifted.old_z_index if lifted.old_z_index != null else 0
		lifted.move_to(lifted.starting_position, MOVE_TIME)
	lifted = null


## 抬着效果牌时按在别处（不是"打开 / 使用"）：先收回
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_lowered = null
		if lifted:
			var hit := HitButton.hit_rect(verb, true)
			if not Rect2(verb.global_position + hit.position, hit.size).has_point(event.position):
				_lowered = lifted
				lower_item()
	super._input(event)


## 商店的牌、待选的牌：长按出快看后原地松开，固定成细看面板
func long_press_release(card) -> void:
	super.long_press_release(card)
	if card.has_meta("shop") or card.has_meta("pending"):
		open_detail(card)


func open_detail(card) -> CardDetail:
	var detail := CardDetail.open(page, card.card_id, card.equip_id, {"actions": detail_actions(card), "default": default_action(card),
		"status": func(id: String) -> Dictionary: return {"owned": state.owned(id), "stock": state.stock(id), "total": state.total_copies(id)}})
	if detail == null:
		CardDetail.shake(card)
	return detail


## 手牌：上场（角色；没有空位时灰掉）、卖出 +N（带装备的下面写"装备回手牌"）、拆开（带装备的角色）；
## 场上：回手牌、卖出、卸下装备（带装备的角色：装备回手牌末尾，角色留在场上）；
## 效果牌：打开 / 使用（不能用时灰掉）；商店的牌、待选的牌没有按钮
func detail_actions(card) -> Array:
	var at := place_of(card)
	if at.is_empty() or at[0] == RunState.SHOP:
		return []
	var item := state.item_at(at)
	if ItemDB.has(item.card):
		return [CardDetail.Action.new(CardFace.item_verb(item.card), func(): page.use_item(card), state.can_use(at[1]) != "", true)]
	var sell_text := tr("ui.shop.sell_action") % state.sell_price(item.card)
	var note := tr("ui.shop.equip_back") if item.get("equip", "") else ""
	var sell := CardDetail.Action.new(sell_text, func(): _apply_from(card, state.sell(place_of(card))), state.can_sell(at) != "", false, note)
	if at[0] == RunState.LINEUP:
		var actions := [CardDetail.Action.new("ui.level_setup.to_hand", func(): _apply_from(card, state.drop(place_of(card), [RunState.HAND, state.hand.size()]))), sell]
		if item.get("equip", ""):
			actions.append(CardDetail.Action.new("ui.sandbox.unequip", func(): _apply_from(card, state.unequip(place_of(card)[1]))))
		return actions
	var actions := []
	if card.card_id:
		actions.append(CardDetail.Action.new("ui.level_setup.deploy", deploy.bind(card), state.first_empty_slot() < 0, true))
	actions.append(sell)
	if card.card_id and card.equip_id:
		actions.append(CardDetail.Action.new("ui.level_setup.split", func(): _apply_from(card, state.split(place_of(card)[1]))))
	return actions


func default_action(card) -> Callable:
	var at := place_of(card)
	if at.is_empty() or at[0] != RunState.HAND or card.card_id == "" or ItemDB.has(card.card_id):
		return Callable()
	return deploy.bind(card)


## 手牌的角色上场到第一个空卡位；没有空位时牌抖一下
func deploy(card) -> void:
	var at := place_of(card)
	if not at.is_empty():
		page.apply(state.drop(at, [RunState.LINEUP, state.first_empty_slot()]), card)


## PC 悬停在商店的牌上：抬起一点、金框（买得起的才有，表示点一下就买）；快看照常。悬停的牌记在 hovered（快捷键 F、E 用）
func on_hovered_over_card(card) -> void:
	super.on_hovered_over_card(card)
	if card_being_dragged == null:
		hovered = card
		page.hover_changed()
	if card.has_meta("shop") and card_being_dragged == null and not global_var.touch and can_pick(card):
		card.face.glow = true
		card.position.y = card.starting_position.y - HOVER_LIFT
	elif card.has_meta("pending") and card_being_dragged == null and not global_var.touch:
		card.face.glow = true
		card.position.y = card.starting_position.y - HOVER_LIFT


func on_hovered_off_card(card) -> void:
	if hovered == card:
		hovered = null
	super.on_hovered_off_card(card)
	page.hover_changed()
	if card.has_meta("shop") and is_instance_valid(card):
		card.face.glow = false
		card.position.y = card.starting_position.y
	elif card.has_meta("pending") and is_instance_valid(card):
		card.face.glow = card.get_meta("near", false)
		card.position.y = card.starting_position.y


# ---------- 拖动 ----------

func drag_price(card) -> int:
	return state.buy_cost(card.get_meta("shop_id")) if card.has_meta("shop") else 0


func begin_drag() -> void:
	lower_item()
	if card_being_dragged and card_being_dragged.has_meta("shop"):
		card_being_dragged.face.glow = false
	super.begin_drag()
	page.set_dragging(true)


func end_drag() -> void:
	super.end_drag()
	page.set_dragging(false)


func preview_band() -> Rect2:
	return preview


## 这次能放的区域：解锁了的卡位（问 can_drop，动作名按那一格有没有人）、手牌区和两边的空带、右下角卖出（从商店拖的没有）
func drop_zones(card) -> Array:
	var from := place_of(card)
	var zones := []
	if ItemDB.has(card.card_id):
		# 效果牌：只能在手牌里挪；卡位上写"放不了"（指针在上面时才画），松手弹回
		for k in state.slots():
			zones.append({"rect": slot_rect(slots[k]), "label": "ui.drop.cannot", "target": null, "style": "refuse"})
		zones.append({"rect": hand_zone, "label": "ui.drop.hand", "target": "hand", "style": "hand"})
		for band in band_zones:
			zones.append({"rect": band, "label": "", "target": "hand", "style": ""})
		return zones
	var kind: String = "equipment" if card.card_id == "" else "character"
	for k in state.slots():
		var to := [RunState.LINEUP, k]
		if to == from or state.can_drop(from, to) != "":
			continue
		var filled: bool = not state.lineup_slots[k].is_empty()
		var label := "ui.drop.equip"
		if from[0] == RunState.LINEUP:
			label = "ui.drop.swap" if filled else "ui.drop.move"
		elif kind == "character":
			label = "ui.drop.replace" if filled else "ui.drop.deploy"
		zones.append({"rect": slot_rect(slots[k]), "label": label, "target": slots[k], "style": "slot", "empty": not filled})
	if from[0] != RunState.SHOP and state.can_sell(from) == "":
		zones.append({"rect": sell_rect, "paint": sell_paint, "label": "ui.shop.sell", "target": "sell", "style": "sell",
			"price": state.sell_price(state.item_at(from).card)})
	var hand_label := "ui.drop.into_hand" if from[0] == RunState.SHOP else "ui.drop.hand"
	zones.append({"rect": hand_zone, "label": hand_label, "target": "hand", "style": "hand"})
	for band in band_zones:
		zones.append({"rect": band, "label": "", "target": "hand", "style": ""})
	return zones


## 放下：卡位、手牌区（按松手的位置排进去）、卖出；松在别处放回原处。
## 手牌的牌松在别处也按"放回手牌原来的位置"交给 RunState（带装备的角色拖起来又留在手牌里就拆开）
func drop_card(target) -> void:
	var card = card_being_dragged
	var from := place_of(card)
	var pointer: Vector2 = layer.pointer if layer else card.position
	end_drag()
	var out: RunState.Outcome = null
	if target is CardSlot:
		out = state.drop(from, [RunState.LINEUP, slots.find(target)])
	elif target is String and target == "hand":
		out = state.drop(from, [RunState.HAND, _hand_index(pointer.x, card)])
	elif target is String and target == "sell":
		out = state.sell(from)
	elif from[0] == RunState.HAND:
		out = state.drop(from, from)
	if out == null or out.reason == "same":
		return_card(card)
		return
	_apply_from(card, out)


## 松在手牌区：排在指针左边的几张后面（不算拖着的这张）
func _hand_index(x: float, dragged) -> int:
	var count := 0
	for card in hand_node.player_hand:
		if card != dragged and card.position.x < x:
			count += 1
	return count


## 放回原处（点一下、取消、放不下）：按状态重新摆
func return_card(card) -> void:
	if card.has_meta("shop"):
		card.move_to(card.starting_position, MOVE_TIME)
		return
	sync([], MOVE_TIME)
