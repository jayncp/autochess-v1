class_name BuildBoard
extends BoardDrag
## 备战页面的卡牌和拖放（冒险、多人共用；docs/design/ui.md 6.8、6.9）。拖动的公共部分见 BoardDrag。
## 状态只在 RunState：这里按它摆卡（sync），每个拖放、点击翻译成 RunState 的一个操作，交给页面做（page.act），结果到了再按它摆（page.apply）。
## 手牌、队列里的卡牌节点和 RunState 里的那一项（字典）一一对应（搬动时整个字典搬，所以节点跟着它走、有移动的动画）。
## 状态对象整个换了（多人被房主校正、等房主的那一步做完、换回合）时字典都是新的：先把节点和新的那些项按内容重新对上（_rebind），再照常摆，
## 所以没变的牌还是原来的节点、换了位置的滑过去。
## 页面只能看时（page.readonly，观战）牌拿不起来，点一下都是细看、没有按钮；不能动手时（page.busy）也拿不起来。
## - 商店的牌：点一下就买（进手牌）；买不起的点了不买、拖不动，抖一下；拖到手牌区进手牌，拖到卡位上场 / 替换 / 装备；
##   PC 右键、手机长按出快看后原地松开打开细看面板（没有按钮）。
## - 手牌、场上的牌：点一下打开细看面板（上场、卖出、拆开 / 回手牌、卸下装备、卖出）；双击手牌的角色上场到第一个空卡位，没有空位抖一下；
##   拖到卡位、手牌区（按松手的位置排进去，等于整理顺序）、右下角的卖出。手牌区和卖出之间的空带算放回手牌。
##   手牌里带装备的角色拖起来，松手后还在手牌里（手牌区、空带、别处弹回、原位置）就拆成两张，装备紧跟在后面。
## - 效果牌（卡包、快速升级、清仓，在手牌最后）：点一下和角色、装备一样打开细看面板，里面是"打开 / 使用"（不能用时灰着，
##   问 RunState.can_use）、"卖出 +0"；双击就是用；拖在手牌那一排里是挪位置，拖到右下角的卖出就是丢掉（得 0 金币），拖出这一排
##   别处整屏铺一层淡青、写"松开就打开 / 使用"，松手就是用，不能用时灰色写"现在不能用"，松手弹回。
## - 待选的牌（打开的卡包、天赋给的几张里选 1 张、事件给的、置换）：占着商店的位置（中心由页面给），下面写"已有 N"；点一下就是选它
##   （进手牌末尾），长按、PC 右键细看（同商店的牌）；拖到卡位、手牌区就是选它、放到那里（同从商店拖：上场、替换、装备，排进手牌，
##   没有卖出；问 RunState.can_choose_card）。置换的拿不起来，只能点。
## - 对着目标用的效果牌（docs/design/ui.md 6.9）：拖起来场上和手牌里能用的目标都亮。场上的（卡位写动作名）指上去屏幕上方就写
##   "对 X 使用 Y"，松手就用；手牌里的（不写字）先照常是手牌那一排（挪位置），停够 BoardDrag.INSERT_DELAY 才发光、写那一句，
##   这时松手才是用（dwell）。
##   拖到右下角的卖出是丢掉，拖到别处是放回手牌；没有整屏的"用"。点"使用"、双击是点选目标（aim_item）：压暗、场上和手牌里能用的
##   目标亮，点一个就用；点空白处、右键、Esc 取消，这时别的操作都不响应。用了之后：变掉的牌原地翻一下，打上标签的飘一个加成的数。
##   装备的效果牌对角色身上的装备用：框和动作名画在卡上装备那一小块（box），判定还是整格、整张（拖、点选都是）。
## - 点选目标只有一个入口 start_pick（点选的那一层是 TargetLayer）：能选的目标的区域、提示里的小图由调用的地方给，点一个交给回调。
##   事件的点选目标也走它，能选的目标由页面给（RunState.event_targets）。
##   角色和它身上的装备都能选时（事件的复制、变化、熔炼），装备是卡上装备的那一小块（先找它），角色是整张卡。
## 拖动时能放的区域和动作名都问 RunState.can_drop（待选的牌问 can_choose_card）。
## 插入（docs/design/ui.md 5.1，停顿和滑开在 BoardDrag）：手牌、商店、待选的角色和场上的牌能插到两张牌中间（RunState.can_insert、insert）。
## 场上的牌回手牌（拖到手牌区、细看的"回手牌"）拆不拆装备按设置（GameSettings.split_equip），传给 RunState.drop。

## 卡位、手牌之间移动的时长（放回原处用 BoardDrag.MOVE_TIME）
const SETTLE_TIME := 0.14
## PC 悬停在商店的牌上抬起多少
const HOVER_LIFT := 6.0
## 一次得到几张牌：依次飞进手牌的间隔、每张飞多久
const GAIN_STAGGER := 0.1
const GAIN_FLY := 0.25

## 备战页面：每个操作交给它做（act），结果按 apply 或者这里给的下一步摆
var page: BuildPage
var state: RunState:
	get:
		return page.state
## 商店每一格的卡牌节点（空格是 null）
var shop_cards: Array = []
## 手牌、队列里的卡牌节点：[RunState 里的那一项, 节点, 上次摆的时候在哪（[区域, 下标]）]
var _pairs: Array = []
## 上次按哪个状态对象摆的
var _shown: RunState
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
## 商店展开着（收起成细栏时没有商店牌的节点，买在细栏的简写上）
var show_shop := true
## 得到的牌从这里亮出来（屏幕中间；卡包里选的是那张牌的位置）
var gain_origin := Vector2(960, 540)
## 这一次操作的那张牌在哪（拆开、卖出时卸下来的装备从这里出来）；没有为 null，用手牌那一排的右端
var spawn = null
## 待选的牌（最上面那项摆出来的几张）：节点、每张的中心（页面给）；打开卡包时由动画（PackFx）带着飞过去
var pending_cards: Array = []
var pending_centers: Array = []
## 点选目标的那一层：不在点选时为 null
var picker: TargetLayer
## 点选目标时点了一个目标调 _on_pick(位置)，取消调 _on_cancel（可以没有）
var _on_pick := Callable()
var _on_cancel := Callable()
## 用了效果牌之后的飘字（打上的标签）
var badges := BadgeLayer.new()
## 对着目标用的效果牌的动作名（翻译 key），按效果；没列的是"使用"
const AIM_LABELS := {"copy": "ui.drop.copy", "evolve": "ui.drop.evolve", "reroll": "ui.drop.reroll", "swap": "ui.drop.swap_card"}
## 变掉的牌原地翻一下的时长（收窄、展开各一半）
const FLIP_TIME := 0.24


func _ready() -> void:
	add_child(badges)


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
	if _shown and _shown != state:
		_rebind(events)
	_shown = state
	var staggered := {}  # 新生成、要依次飞进来的节点 -> 第几张
	var kept := []
	var new_pairs := []
	var hand_cards := []
	for i in state.hand.size():
		var pair := _pair_for(state.hand[i], bought.get(str([RunState.HAND, i]), -1), state.tags_at([RunState.HAND, i]))
		pair.append([RunState.HAND, i])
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
		var pair := _pair_for(item, bought.get(str([RunState.LINEUP, k]), -1), state.tags_at([RunState.LINEUP, k]))
		pair.append([RunState.LINEUP, k])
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
	_sync_shop()
	_sync_pending()
	recheck_hover(speed)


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


## 状态对象换了：原来的节点和新的那些项重新对上（把 _pairs 里记的那一项换成新的），对不上的由 sync 照常生成、去掉。按先后：
## 1. 手牌从两头往中间、队列按格子，位置和内容都没变的（少了、多了一张时两边的牌都认得准，两张一样的也不会认反）；
## 2. 合成的（awaken）：合出来的那张认原来的一张同名牌（优先原来就在那里的），别的两张留给合成的动画飞过去；
## 3. 内容一样、换了地方的：滑过去；
## 4. 只是装备或标签变了的（同一张角色、同一件装备）；
## 5. 原地换了的（replace）：认原来的那张，翻一下
func _rebind(events: Array) -> void:
	var old := _pairs.filter(func(pair): return is_instance_valid(pair[1]))
	var fresh := []
	for i in state.hand.size():
		fresh.append([state.hand[i], [RunState.HAND, i]])
	for k in RunState.LINEUP_SIZE:
		if state.lineup_slots[k]:
			fresh.append([state.lineup_slots[k], [RunState.LINEUP, k]])
	var bound := []
	# 对上 fresh 的一项和 old 的一对
	var bind_pair := func(now: Array, pair: Array) -> void:
		fresh.erase(now)
		old.erase(pair)
		bound.append([now[0], pair[1], now[1]])
	var in_hand := func(list: Array) -> Array: return list.filter(func(x): return x[-1][0] == RunState.HAND)
	for from_end in [false, true]:
		var before: Array = in_hand.call(old)
		var after: Array = in_hand.call(fresh)
		if from_end:
			before.reverse()
			after.reverse()
		for i in mini(before.size(), after.size()):
			if before[i][0] != after[i][0]:
				break
			bind_pair.call(after[i], before[i])
	# 剩下的每一项找第一对说得上的
	var find := func(list: Array, same: Callable) -> void:
		for now in list:
			for pair in old:
				if same.call(now, pair):
					bind_pair.call(now, pair)
					break
	find.call(fresh.duplicate(), func(now, pair): return now[1] == pair[2] and now[0] == pair[0])
	for e in events:
		if e.type == "awaken":
			var made := fresh.filter(func(now): return now[1] == e.at)
			var base := CardDB.base_id(e.card)
			var alike := func(_now, pair): return pair[0].get("card", "") == base
			find.call(made, func(now, pair): return alike.call(now, pair) and pair[2] == e.at)
			find.call(made.filter(func(now): return now in fresh), alike)
	find.call(fresh.duplicate(), func(now, pair): return now[0] == pair[0])
	find.call(fresh.duplicate(), func(now, pair): return now[0].card == pair[0].card)
	for e in events:
		if e.type == "replace":
			find.call(fresh.filter(func(now): return now[1] == e.at.slice(0, 2)), func(_now, pair): return pair[0].card == e.old)
	_pairs = bound + old


## 松开正在拖的、按住的牌，不放回也不算点一下（状态换了，接着就按新的摆）；点选目标、快看也收掉
func let_go() -> void:
	_held = null
	if card_being_dragged:
		if layer:
			card_being_dragged.position = layer.follow_position()
		end_drag()
	if picker:
		end_pick()
	if peek:
		peek.cancel()


## 一次得到几张牌：第 k 张从屏幕中间亮出来，等 k × GAIN_STAGGER 秒再飞进手牌
func _fly_in(card, k: int) -> void:
	card.stop_moving()
	card.position = gain_origin
	var tween: Tween = card.create_tween()
	tween.tween_interval(k * GAIN_STAGGER)
	tween.tween_property(card, "position", card.starting_position, GAIN_FLY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	card.tween = tween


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
		if flyers.size() < 2 and shop_card and is_instance_valid(shop_card) and CardDB.base_id(shop_card.shop_id) == base:
			flyers.append(shop_card)
			shop_card.shop = -1
			shop_card.bought = true
			shop_card.offer.queue_free()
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


## 一项对应的卡牌节点：有就沿用（卡面跟着这一项、它现在的标签 tags 换），没有就生成（from_shop 是从商店第几格买来的，-1 是别处来的）
func _pair_for(item: Dictionary, from_shop: int, tags: Dictionary) -> Array:
	var ids := ids_of(item)
	for pair in _pairs:
		if is_same(pair[0], item):
			var card = pair[1]
			if card.card_id != ids[0] or card.equip_id != ids[1] or card.tags != tags:
				load_card.show_cards(card, ids[0], ids[1], tags)
				if card.behind:
					card.set_behind(true)
			return [item, card]
	var card = load_card.generate(ids[0], ids[1], tags)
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
	return spawn if spawn != null else Vector2(hand_zone.end.x, hand_zone.get_center().y)


## 对一张牌做一步（拖放、细看面板的按钮）：卸下来的装备从这张牌的位置出来
func _act_from(card, op: String, args: Array) -> void:
	page.act(op, args, card, _acted_from.bind(card, card.position))


func _acted_from(out: RunState.Outcome, card, at: Vector2) -> void:
	spawn = at
	page.apply(out, card if is_instance_valid(card) else null)
	spawn = null


## 细看面板的按钮：按这张牌现在的位置做一步，args 由位置给（面板开着时状态换了、牌没了，就什么都不做）
func _press_detail(card, op: String, args: Callable) -> void:
	var at := place_of(card) if is_instance_valid(card) else []
	if at:
		_act_from(card, op, args.call(at))


## 商店：每格的牌（买走、刷不出的格子没有牌）；标注问 RunState
func _sync_shop() -> void:
	while shop_cards.size() < state.shop.size():
		shop_cards.append(null)
	for i in shop_cards.size():
		var id: String = state.shop[i] if i < state.shop.size() and show_shop else ""
		var card = shop_cards[i]
		if card and (not is_instance_valid(card) or card.shop_id != id):
			if is_instance_valid(card):
				card.queue_free()
			card = null
		if card == null and id != "":
			var ids := ids_of({"card": id})
			card = load_card.generate(ids[0], ids[1])
			card.shop_id = id
			card.shop = i
			var offer := ShopOffer.new()
			card.offer = offer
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


## 待选的牌：最上面那项（卡包或天赋给的几张里选 1 张）在商店的位置摆出来（同商店的牌一样大），下面写"已有 N"；
## 角色已有 2 张（选它就合成）的带一圈金光。换了一批就重新生成
func _sync_pending() -> void:
	var ids: Array = state.card_offer().get("cards", [])
	var shown := pending_cards.map(func(c): return c.pending_id if is_instance_valid(c) else "")
	if shown != ids or pending_cards.size() != pending_centers.size():
		for card in pending_cards:
			if is_instance_valid(card):
				card.queue_free()
		pending_cards = []
		for i in ids.size():
			var card = load_card.generate(ids_of({"card": ids[i]})[0], ids_of({"card": ids[i]})[1])
			card.pending = i
			card.pending_id = ids[i]
			var offer := ShopOffer.new()
			card.offer = offer
			card.add_child(offer)
			add_child(card)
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
		card.near = near
		card.face.glow = near
		card.offer.set_owned(state.owned(id), near)


## 打开卡包时商店的牌交给动画跟着暗层淡出：返回还在的商店牌节点，之后不再按状态管它们（动画播完由页面去掉）
func release_shop() -> Array:
	var cards := shop_cards.filter(func(c): return c != null and is_instance_valid(c))
	for card in cards:
		card.shop = -1
	shop_cards = []
	return cards


## 已经摆着待选的牌时又打开一个卡包：摆着的那几张交给动画跟着暗层淡出（新开的盖在上面），同 release_shop
func release_pending() -> Array:
	var cards := pending_cards.filter(func(c): return is_instance_valid(c))
	for card in cards:
		card.pending = -1
	pending_cards = []
	return cards


## 牌库还剩几张变了（多人里别人买卖）：商店牌下面那一行重写，别的不动
func show_stock() -> void:
	for i in mini(shop_cards.size(), state.shop.size()):
		var card = shop_cards[i]
		if card and is_instance_valid(card) and card.shop_id == state.shop[i] and card.offer.stock != state.stock(state.shop[i]):
			_label_offer(card, i)


func _label_offer(card, i: int) -> void:
	var id: String = state.shop[i]
	var near: bool = CardDB.card(id).type == "character" and state.owned(id) == 2
	card.offer.set_info(state.buy_cost(id), state.owned(id), state.stock(id), state.total_copies(id), state.can_buy(i) in ["no_gold", "blocked"], near)


## 一项的卡牌节点要的 [角色 id, 装备 id]：装备牌是 ["", 装备 id]；效果牌放在角色那一格
static func ids_of(item: Dictionary) -> Array:
	var id: String = item.get("card", "")
	if CardDB.has(id) and CardDB.card(id).type == "equipment":
		return ["", id]
	return [id, RunState.equip_id(item)]


## 卡牌节点在 RunState 里的位置 [区域, 下标]；找不到是 []（拖动时卡位已经不记着它，所以按对应的那一项在状态里找）
func place_of(card) -> Array:
	if card.shop >= 0:
		return [RunState.SHOP, card.shop]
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
	if page.readonly() or page.busy():
		return false
	if card.pending >= 0:
		return state.card_offer().get("kind", "") != "swap"
	if card.shop >= 0:
		return state.can_buy(card.shop) == ""
	return true


func tap_card(card) -> void:
	if page.readonly():
		open_detail(card)
		return
	if card.pending >= 0:
		page.choose_pending(card.pending)
		return
	if card.shop >= 0:
		return_card(card)
		page.act("buy", [card.shop], card)
		return
	super.tap_card(card)


## 商店的牌、待选的牌：长按出快看后原地松开，固定成细看面板（待选的牌拿起来过的先放回原处）
func long_press_release(card) -> void:
	super.long_press_release(card)
	if card.shop >= 0 or card.pending >= 0:
		open_detail(card)


func open_detail(card) -> CardDetail:
	var detail := CardDetail.open(page, card.card_id, card.equip_id, {"actions": detail_actions(card), "default": default_action(card), "tags": card.tags,
		"status": func(id: String) -> Dictionary: return {"owned": state.owned(id), "stock": state.stock(id), "total": state.total_copies(id)}})
	if detail == null:
		UiDraw.shake(card)
	return detail


## 手牌：上场（角色；没有空位时灰掉）、卖出 +N（带装备的下面写"装备回手牌"）、拆开（带装备的角色）；
## 场上：回手牌、卖出、卸下装备（带装备的角色：装备回手牌末尾，角色留在场上）；
## 效果牌：打开 / 使用（不能用时灰掉）、卖出 +0；商店的牌、待选的牌没有按钮
func detail_actions(card) -> Array:
	var at := place_of(card)
	if at.is_empty() or at[0] == RunState.SHOP or page.readonly():
		return []
	var item := state.item_at(at)
	var sell_text := tr("ui.shop.sell_action") % state.sell_price(item.card)
	var note := tr("ui.shop.equip_back") if RunState.equip_id(item) else ""
	var sell := CardDetail.Action.new(sell_text, _press_detail.bind(card, "sell", func(at_): return [at_]), state.can_sell(at) != "", false, note)
	if ItemDB.has(item.card):
		return [CardDetail.Action.new(CardFace.item_verb(item.card), func(): page.use_item(card), state.can_use(at[1]) != "", true), sell]
	if at[0] == RunState.LINEUP:
		var actions := [CardDetail.Action.new("ui.level_setup.to_hand", _press_detail.bind(card, "drop",
			func(at_): return [at_, [RunState.HAND, state.hand.size()], GameSettings.split_equip])), sell]
		if RunState.equip_id(item):
			actions.append(CardDetail.Action.new("ui.sandbox.unequip", _press_detail.bind(card, "unequip", func(at_): return [at_[1]])))
		return actions
	var actions := []
	if card.card_id:
		actions.append(CardDetail.Action.new("ui.level_setup.deploy", deploy.bind(card), state.first_empty_slot() < 0, true))
	actions.append(sell)
	if card.card_id and card.equip_id:
		actions.append(CardDetail.Action.new("ui.level_setup.split", _press_detail.bind(card, "split", func(at_): return [at_[1]])))
	return actions


## 双击：手牌的角色上场，效果牌用掉
func default_action(card) -> Callable:
	var at := place_of(card)
	if at.is_empty() or at[0] != RunState.HAND or card.card_id == "" or page.readonly():
		return Callable()
	return page.use_item.bind(card) if ItemDB.has(card.card_id) else deploy.bind(card)


## 手牌的角色上场到第一个空卡位；没有空位时牌抖一下
func deploy(card) -> void:
	var at := place_of(card) if is_instance_valid(card) else []
	if not at.is_empty():
		page.act("drop", [at, [RunState.LINEUP, state.first_empty_slot()]], card)


## PC 悬停在商店的牌上：抬起一点、金框（买得起的才有，表示点一下就买）；快看照常。悬停的牌（指针下最上面那张）记在 hovered（快捷键 F、E 用）
func on_hovered_over_card(card) -> void:
	super.on_hovered_over_card(card)
	page.hover_changed()
	if card.shop >= 0 and card_being_dragged == null and not global_var.touch and can_pick(card):
		card.face.glow = true
		card.position.y = card.starting_position.y - HOVER_LIFT
	elif card.pending >= 0 and card_being_dragged == null and not global_var.touch:
		card.face.glow = true
		card.position.y = card.starting_position.y - HOVER_LIFT


## 离开一张牌（可能已经卖掉、删掉了）：商店的牌、待选的牌放下来
func on_hovered_off_card(card) -> void:
	super.on_hovered_off_card(card)
	page.hover_changed()
	if not is_instance_valid(card):
		return
	if card.shop >= 0:
		card.face.glow = false
		card.position.y = card.starting_position.y
	elif card.pending >= 0:
		card.face.glow = card.near
		card.position.y = card.starting_position.y


# ---------- 拖动 ----------

func drag_price(card) -> int:
	return state.buy_cost(card.shop_id) if card.shop >= 0 else 0


func begin_drag() -> void:
	if card_being_dragged and card_being_dragged.shop >= 0:
		card_being_dragged.face.glow = false
	elif card_being_dragged and card_being_dragged.pending >= 0:
		card_being_dragged.face.glow = card_being_dragged.near
	super.begin_drag()
	page.set_dragging(true)


func end_drag() -> void:
	super.end_drag()
	page.set_dragging(false)


func preview_band() -> Rect2:
	return preview


## 这次能放的区域：解锁了的卡位（问 can_drop，待选的牌问 can_choose_card；动作名按那一格有没有人）、手牌区和两边的空带、
## 右下角卖出（从商店拖的、待选的牌没有）；
## 效果牌是卖出（+0）、手牌区、空带和整屏的"用"（排在最后，手牌那一排以外都是它；不能用时松手弹回）；
## 对着目标用的是能用的目标（手牌里的要停够）、卖出、手牌区和空带
func drop_zones(card) -> Array:
	var from := _from(card)
	var zones := []
	if ItemDB.has(card.card_id) and ItemDB.item(card.card_id).kind == "target":
		zones = target_zones(from[1], true)
		zones.append_array(_sell_zone(from))
		zones.append({"rect": hand_zone, "label": "ui.drop.hand", "target": "hand", "style": "hand"})
		for band in band_zones:
			zones.append({"rect": band, "label": "", "target": "hand", "style": ""})
		return zones
	if ItemDB.has(card.card_id):
		zones.append_array(_sell_zone(from))
		zones.append({"rect": hand_zone, "label": "ui.drop.hand", "target": "hand", "style": "hand"})
		for band in band_zones:
			zones.append({"rect": band, "label": "", "target": "hand", "style": ""})
		var usable: bool = state.can_use(from[1]) == ""
		var label := ("ui.drop.open" if ItemDB.item(card.card_id).kind == "pack" else "ui.drop.use") if usable else "ui.drop.cannot_use"
		zones.append({"rect": Rect2(Vector2(-1e4, -1e4), Vector2(2e4, 2e4)), "label": label, "target": "use" if usable else null,
			"style": "use" if usable else "use_off", "label_at": Vector2(page.size.x / 2, hand_zone.position.y / 2)})
		return zones
	var kind: String = "equipment" if card.card_id == "" else "character"
	for k in state.slots():
		var to := [RunState.LINEUP, k]
		if to == from or _can_drop(from, to) != "":
			continue
		var filled: bool = not state.lineup_slots[k].is_empty()
		var label := "ui.drop.equip"
		if from[0] == RunState.LINEUP:
			label = "ui.drop.swap" if filled else "ui.drop.move"
		elif kind == "character":
			label = "ui.drop.replace" if filled else "ui.drop.deploy"
		zones.append({"rect": slot_rect(slots[k]), "label": label, "target": slots[k], "style": "slot", "empty": not filled})
	zones.append_array(_sell_zone(from))
	var to_hand := "ui.drop.into_hand" if from[0] in [RunState.SHOP, RunState.PENDING] else hand_label(card)
	zones.append({"rect": hand_zone, "label": to_hand, "target": "hand", "style": "hand"})
	for band in band_zones:
		zones.append({"rect": band, "label": "", "target": "hand", "style": ""})
	return zones


## 能插入的队列：解锁了的卡位，有一条缝能插时才有（问 RunState.can_insert：角色，场上的牌，别处来的要有空卡位）
func insert_rows(card) -> Array:
	var from := _from(card)
	if from.is_empty() or not range(state.slots()).any(func(k): return state.can_insert(from, k) == ""):
		return []
	var row_from: int = from[1] if from[0] == RunState.LINEUP and from[1] < state.slots() else -1
	return [{"slots": slots.slice(0, state.slots()), "from": row_from}]


## 一张牌从哪里拿起来：待选的牌是 [PENDING, 第几张]，别的同 place_of
func _from(card) -> Array:
	return [RunState.PENDING, card.pending] if card.pending >= 0 else place_of(card)


## 能不能把 from 的牌放到 to：待选的牌问 can_choose_card，别的问 can_drop
func _can_drop(from: Array, to: Array) -> String:
	return state.can_choose_card(from[1], to) if from[0] == RunState.PENDING else state.can_drop(from, to)


## 右下角的卖出区（写卖出价格）：从商店拖的、待选的牌、卖不了的（被置换的、禁止卖出时）没有
func _sell_zone(from: Array) -> Array:
	if from[0] in [RunState.SHOP, RunState.PENDING] or state.can_sell(from) != "":
		return []
	return [{"rect": sell_rect, "paint": sell_paint, "label": "ui.shop.sell", "target": "sell", "style": "sell",
		"price": state.sell_price(state.item_at(from).card)}]


## 放下：卡位、手牌区（按松手的位置排进去）、两张牌中间（插入）、卖出；松在别处放回原处。
## 手牌的牌松在别处也按"放回手牌原来的位置"交给 RunState（带装备的角色拖起来又留在手牌里就拆开）；场上的牌回手牌拆不拆装备看设置。
## 待选的牌放到卡位、手牌区、两张牌中间是选它、放在那里（交给页面的 choose_pending，放到场上的新牌从松手的地方过去）
func drop_card(target) -> void:
	var card = card_being_dragged
	var from := _from(card)
	var pointer: Vector2 = layer.pointer if layer else card.position
	end_drag()
	var to := []
	var k := -1
	if target is CardSlot:
		to = [RunState.LINEUP, slots.find(target)]
	elif target is String and target == "hand":
		to = [RunState.HAND, _hand_index(pointer.x, card)]
	elif target is Dictionary:
		k = target.insert
	if from[0] == RunState.PENDING:
		spawn = card.position
		var done: bool = (to or k >= 0) and page.choose_pending(from[1], to, k)
		spawn = null
		if not done:
			return_card(card)
		return
	var step := []
	if k >= 0:
		step = ["insert", [from, k]]
	elif to:
		step = ["drop", [from, to] if from[0] != RunState.LINEUP or to[0] != RunState.HAND else [from, to, GameSettings.split_equip]]
	elif target is String and target == "sell":
		step = ["sell", [from]]
	elif target is String and target == "use":
		page.use_item(card)
		return
	elif target is Array:
		page.use_target(card, target)
		return
	elif from[0] == RunState.HAND:
		step = ["drop", [from, from]]
	if step.is_empty():
		return_card(card)
		return
	page.act(step[0], step[1], card, _dropped.bind(card, card.position, from[0] == RunState.HAND and to and to[0] == RunState.HAND))


## 放下的结果：什么都没变（same）就放回原处，手牌拿起来又放回手牌里的放一声；别的照常摆
func _dropped(out: RunState.Outcome, card, at: Vector2, in_hand: bool) -> void:
	if out.reason != "same" or not is_instance_valid(card):
		_acted_from(out, card, at)
		return
	if in_hand:
		Audio.play("drop")
	return_card(card)


# ---------- 对着目标用的效果牌 ----------

## 手牌第 i 张效果牌能用的目标的区域（zones_for，动作名按效果）。drag 为真时是拖着它：每个目标带 caption"对 <目标> 使用 <这张效果牌>"
## （use_on；目标是角色身上的装备时写装备的名字），亮着时屏幕上方写出来；手牌里的目标不写字、要停够才算（dwell）
func target_zones(i: int, drag := false) -> Array:
	var id: String = state.hand[i].card
	var zones := zones_for(state.targets(i), AIM_LABELS.get(ItemDB.item(id).do, "ui.drop.apply"))
	if drag:
		for zone in zones:
			zone["caption"] = use_on(CardDB.card_name(state.item_at(zone.target).card), ItemDB.item_name(id))
			if zone.target[0] == RunState.HAND:
				zone.merge({"label": "", "dwell": true}, true)
	return zones


## "对 <目标> 使用 <效果牌>"拆成几段 [字, 哪一种]（DragLayer 按种画）：plain 是"对""使用"，target 是目标的名字，item 是效果牌的名字；
## 两个名字的先后按翻译（ui.drop.use_on 里的 {target}、{item}）
static func use_on(target: String, item: String) -> Array:
	var text := TranslationServer.translate("ui.drop.use_on")
	var parts := []
	var at := 0
	for found in RegEx.create_from_string("\\{(target|item)\\}").search_all(text):
		var plain := text.substr(at, found.get_start() - at).strip_edges()
		if plain:
			parts.append([plain, "plain"])
		var role := found.get_string(1)
		parts.append([target if role == "target" else item, role])
		at = found.get_end()
	if text.substr(at).strip_edges():
		parts.append([text.substr(at).strip_edges(), "plain"])
	return parts


## 这些目标的区域（label 是动作名）：场上的是卡位，手牌里的是卡牌露出来的那一部分（叠压时右边被下一张压住的裁掉，
## 框和点的判定都按它；叠压着的后面那张在上面，先找它）。角色身上的装备：判定也是那一格、那张，框和动作名画在卡上装备的那一小块（box）；
## 只有角色和它身上的装备都在里面时（事件），装备的判定也是那一小块、不写字（排在最前面，先找它）。区域的 target 是目标的位置
func zones_for(targets: Array, label: String) -> Array:
	var insets := []
	var zones := []
	var hand_zones := []
	for at in targets:
		var inset: bool = at.size() > 2 and at.slice(0, 2) in targets
		var rect := _target_rect(at, inset)
		if not rect.has_area():
			continue
		var zone := {"rect": rect, "label": "" if inset else label, "target": at, "style": "slot"}
		if at.size() > 2 and not inset:
			zone["box"] = _target_rect(at, true)
		if inset:
			insets.append(zone)
		elif at[0] == RunState.LINEUP:
			zones.append(zone)
		else:
			hand_zones.push_front(zone)
	return insets + zones + hand_zones


## 已经选了的牌的区域（熔炼选第二张时的第一张）：style chosen（青色的实线框、不写字），角色身上的装备是卡上装备的那一小块；
## 排在能选的目标前面。区域的 target 是它的位置
func chosen_zones(chosen: Array) -> Array:
	var zones := []
	for at in chosen:
		var rect := _target_rect(at, at.size() > 2)
		if rect.has_area():
			zones.append({"rect": rect, "label": "", "target": at, "style": "chosen"})
	return zones


## 一个位置的牌的范围：场上的是卡位，手牌里的是卡牌露出来的那一部分（右边被下一张压住的裁掉；带装备的角色后面错开的那张不算）；
## inset 为真时是角色卡上装备的那一小块。没有这张牌时是空的
func _target_rect(at: Array, inset: bool) -> Rect2:
	var node = card_at(at.slice(0, 2))
	if inset:
		if node == null:
			return Rect2()
		var box: Rect2 = node.face.equip_rect()
		return Rect2(_rect(node).position + box.position, box.size)
	if at[0] == RunState.LINEUP:
		return slot_rect(slots[at[1]])
	if node == null:
		return Rect2()
	var rect := _rect(node)
	var next = card_at([RunState.HAND, at[1] + 1])
	if next:
		rect.size.x = clampf(_rect(next).position.x - rect.position.x, 0, rect.size.x)
	return rect


## 用对着目标的效果牌（细看面板的"使用"、双击）：进入点选目标，手牌和场上能用的目标亮，点一个就对它用；一个能用的目标都没有时牌抖一下
func aim_item(card) -> void:
	var at := place_of(card)
	if at.is_empty() or at[0] != RunState.HAND or card_being_dragged:
		return
	var zones := target_zones(at[1])
	if zones.is_empty():
		UiDraw.shake(card)
		return
	start_pick(zones, TargetLayer.card_icon(card.card_id), "ui.pick.target", func(to: Array) -> void: page.use_target(card, to))


## 进入点选目标的状态：压暗，zones（zones_for 给的区域，target 是位置）亮；上面一行提示：icon（调用的地方给的小图，
## TargetLayer.card_icon、texture_icon）、hint（翻译 key）、叉。点一个目标调 on_pick(位置)；点提示上的叉、空白处、右键、Esc
## 调 on_cancel（可以没有）。正拖着牌、一个能选的都没有时不进入（icon 丢掉），直接调 on_cancel，返回 false
func start_pick(zones: Array, icon: Control, hint: String, on_pick: Callable, on_cancel := Callable()) -> bool:
	if card_being_dragged or zones.is_empty():
		icon.free()
		if on_cancel.is_valid():
			on_cancel.call()
		return false
	_on_pick = on_pick
	_on_cancel = on_cancel
	if peek:
		peek.cancel()
	picker = TargetLayer.open(get_parent(), zones, safe_rect(), icon, hint)
	picker.cancelled.connect(end_pick)
	picker.point(get_global_mouse_position())
	return true


## 退出点选目标的状态（取消了调 on_cancel）
func end_pick(cancelled := true) -> void:
	var cancel := _on_cancel if cancelled else Callable()
	_on_pick = Callable()
	_on_cancel = Callable()
	if picker:
		picker.queue_free()
		picker = null
	if cancel.is_valid():
		cancel.call()


## 点选目标时：指针下的目标发光；点一个目标就用，点提示上的叉、空白处、右键取消；别的输入都不往下传（指针移动照传，叉有悬停的样子）
func _input(event: InputEvent) -> void:
	if picker == null:
		super._input(event)
		return
	if event is InputEventMouseMotion:
		picker.point(get_global_mouse_position())
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		if event.button_index == MOUSE_BUTTON_LEFT and not picker.on_close(get_global_mouse_position()):
			pick_at(get_global_mouse_position())
		else:
			end_pick()


## 点选目标时点了 p：在一个目标上就交给 on_pick，不在就取消
func pick_at(p: Vector2) -> void:
	var zone: Dictionary = picker.zone_at(p) if picker else {}
	var done := _on_pick
	end_pick(zone.is_empty())
	if not zone.is_empty():
		done.call(zone.target)


## Esc（SceneManager 先问它）：点选目标时取消点选
func cancel_drag() -> bool:
	if picker != null:
		end_pick()
		return true
	return super.cancel_drag()


## 做完一个操作之后的表现：原地换了的牌翻一下（收窄再展开），打上标签的牌上飘一个加成的数
func play_effects(events: Array) -> void:
	for e in events:
		match e.type:
			"replace":
				var node = card_at(e.at.slice(0, 2))
				if node:
					var tween: Tween = node.create_tween()
					tween.tween_property(node, "scale:x", 0.0, FLIP_TIME / 2).set_trans(Tween.TRANS_SINE)
					tween.tween_property(node, "scale:x", 1.0, FLIP_TIME / 2).set_trans(Tween.TRANS_SINE)
			"tag":
				var node = card_at(e.at.slice(0, 2))
				if node:
					badges.add(node, tag_badge(e.tag), 1.0)


## 一条标签的飘字：战斗力加绿，基础技能、词条的白字写数，别的写这条标签的文字
static func tag_badge(tag: Dictionary) -> FloatBadge:
	var n: int = tag.get("amount", 0) * tag.get("count", 1) if tag.get("amount") is int else 0
	match tag.kind:
		"strength":
			return FloatBadge.phrase(UiLabel.translate("ui.detail.strength"), n)
		"skills":
			return FloatBadge.skill(tag.skill, n, true) if tag.has("skill") else FloatBadge.phrase(UiLabel.translate("keyword.any"), n, true)
		"keyword":
			return FloatBadge.keyword(tag.keyword, n if tag.amount != null else null, true)
	return FloatBadge.phrase(CardTags.text(tag))


## 松在手牌区：排在指针左边的几张后面（不算拖着的这张）
func _hand_index(x: float, dragged) -> int:
	var count := 0
	for card in hand_node.player_hand:
		if card != dragged and card.position.x < x:
			count += 1
	return count


## 放回原处（点一下、取消、放不下）：按状态重新摆
func return_card(card) -> void:
	if card.shop >= 0 or card.pending >= 0:
		card.move_to(card.starting_position, MOVE_TIME)
		return
	sync([], MOVE_TIME)
