class_name BuildPage
extends Control
## 备战页面共用的一半（冒险的 AdventureBuild、多人的 VersusBuild 各继承一份；docs/design/ui.md 6.8、6.12）：三条横带的布局、商店和经济区、
## 队列和手牌、待选的牌、开卡包、拖放接到 BuildBoard、快捷键、收起商店、概率表、一句提示。
## 上排商店（4 张角色、2 件装备）和右边的经济区，中间我方队列（7 格，按等级解锁），下排左下角的牌子（plaque）、手牌和右下的一列（side）。
## 齿轮在右上角（统一交互的约定），下面是收起商店，经济区让开这一竖条。收起商店后可以多一排对方的牌（strip）：
## 在细栏下面，或者细栏也没有、画成完整的卡（shop_frame.bare，这时买、刷新、升级、锁定都不行，右上一小块只读的金币和等级 econ_tag）。
##
## 子类给的：
## - 状态在哪（_get_state）：这里和共用的部件每次用到都现取，不拿着，因为多人的状态对象会整个换掉；
## - 一步操作怎么做（_perform）：冒险当场改 RunState，多人交给 VersusClient（可能要等房主，结果晚一点才到）；
##   所以做完之后的事都写成"拿到结果之后做什么"（act 的 then），不接着往下写；
## - plaque、side、strip 三个控件（_init 里建好），和按状态重画整页（refresh）；
## - 现在能不能动手（readonly、busy）。
## 布局按画布大小算，都在安全区里面（背景、卖出那一条的底色铺到边）；手机上按钮的点击范围不小于 110。

signal back_to_menu
## 开战：options 交给战斗页面（battle.gd 的 options）
signal start_battle(options: Dictionary)

const MARGIN := 14.0
const GAP_ROW := 32.0
## 队列和手牌之间
const GAP_AH := 24.0
## 齿轮那一竖条的宽（齿轮在安全区的右上角，下面是收起商店、开发模式的调试；经济区、收起时的队列让开它；手机上让开点击范围）
const GEAR_STRIP := {false: GameMenu.GEAR_INSET.x + GameMenu.GEAR_SIZE + 12, true: GameMenu.GEAR_INSET.x + (GameMenu.GEAR_SIZE + HitButton.HIT) / 2 + 8}
## 经济区、战斗区的宽：PC、手机
const RIGHT_W := {false: 352.0, true: 420.0}
## 卖出那一条的宽（安全区里面）、和手牌区之间的空带
const CORNER_W := {false: 140.0, true: 150.0}
const BAND := 60.0
## 齿轮下面的收起 / 展开按钮离齿轮多远、调试离收起多远（手机上点击范围各 110、不重叠）
const FOLD_GAP := {false: 12.0, true: 44.0}
## 拿到额外的天赋时飞的徽章多大（落到"+N"时缩到它的高）
const EXTRA_FLY := 96.0
const TOAST_TIME := 1.2
## 队列、手牌离两边多远；牌子比卖出那一条窄多少（PC、手机）
const SIDE := {false: 40.0, true: 20.0}
const PLAQUE_INSET := {false: 20.0, true: 16.0}

var state: RunState:
	get:
		return _get_state()

@onready var board: BuildBoard = $cards
@onready var hand = $hand
var econ := EconPanel.new()
## 商店的底板和收起后的细栏
var shop_frame := ShopFrame.new()
## 右下的一列；要有 layout(左上角, 宽, 手牌那一排的高, 上面到队列空多少, 是不是手机)
var side: Control
## 左下角的牌子：回合、生命、天赋的座
var plaque: RunPlaque
## 收起商店后的对方一排；要有 layout(列, 上边, 高, 是不是完整的卡)
var strip: Control
## 细栏也没有时，对方那一排上面右边的金币和等级（只看，不能点）
var econ_tag := EconTag.new()
## 待选的牌（打开的卡包、天赋给的几张里选 1 张）占着商店的位置
var pending_panel := PendingPanel.new()
var front_mark := UiLabel.front_mark("ui.board.front")
var peek := CardPeek.new()
var fold_button: HitButton
## 按住 Tab 显示的快捷键（PC）
var keys := KeyHints.new()
var slots: Array[CardSlot] = []


# ---------- 子类给的 ----------

func _get_state() -> RunState:
	return null


## 做一步（RunState 的操作名和参数）
func _perform(_op: String, _args: Array) -> RunState.Outcome:
	return null


## 按状态重画整页；events 是刚做完的操作发生了什么
func refresh(_events: Array = []) -> void:
	pass


func open_menu() -> GameMenu:
	return null


## 只能看（观战）：牌拿不起来，点了是细看
func readonly() -> bool:
	return false


## 这时候不能动手（多人在等房主的结果、不在备战阶段、暂停着）：牌拿不起来，按钮没反应
func busy() -> bool:
	return false


## 齿轮下面那一竖条一直占着（多人的玩家的一列）：展开商店时队列也让开它
func _strip_taken() -> bool:
	return false


## 收起商店时，对方那一排上面比别的排多留的空；full 是细栏也没有
func _strip_room(full: bool) -> float:
	return FoeStrip.FULL_ROOM if full else FoeStrip.TOP_ROOM


## 对方那一排和队列之间
func _strip_gap(_full: bool) -> float:
	return GAP_ROW


## 盖着一层不是 Modal 的（多人的拍卖）：收起商店的快捷键不响应
func _covered() -> bool:
	return false


# ---------- 搭起来 ----------

func _build() -> void:
	shop_frame.setup(self, board, econ)
	for button in [econ.refresh_button, econ.upgrade] + shop_frame.minis:
		Audio.quiet(button)  # 按下去放刷新、升级、买的声音（apply）
	add_child(shop_frame)
	move_child(shop_frame, $Shade.get_index() + 1)
	add_child(strip)
	move_child(strip, shop_frame.get_index() + 1)
	add_child(econ)
	move_child(econ, strip.get_index() + 1)
	add_child(econ_tag)
	move_child(econ_tag, strip.get_index() + 1)
	add_child(pending_panel)
	move_child(pending_panel, econ.get_index())
	econ.buy_level_pressed.connect(func(): act("buy_level", [], econ.upgrade))
	econ.refresh_pressed.connect(func(): act("refresh", [], econ.refresh_button))
	econ.lock_pressed.connect(func(): act("set_locked", [not state.locked], econ.lock_button))
	econ.level_pressed.connect(open_odds)
	add_child(front_mark)
	add_child(side)
	add_child(plaque)
	plaque.name = "Plaque"
	for i in RunState.LINEUP_SIZE:
		var slot: CardSlot = preload("res://scenes/components/card_slot.tscn").instantiate()
		$slots.add_child(slot)
		slots.append(slot)
	board.page = self
	board.slots = slots
	board.hand_node = hand
	board.peek = peek
	add_child(peek)
	GameMenu.add_gear(self, open_menu)
	_build_bar()
	keys.buttons = [[econ.refresh_button, OS.get_keycode_string(KeyHints.KEYS.refresh)], [econ.upgrade, OS.get_keycode_string(KeyHints.KEYS.level)],
		[econ.lock_button, OS.get_keycode_string(KeyHints.KEYS.lock)], [fold_button, OS.get_keycode_string(KeyHints.KEYS.fold)]]
	add_child(keys)
	resized.connect(_layout)


## 齿轮下面的收起 / 展开按钮和收起后的细栏（简写按钮；经济区在细栏里时由 econ 自己排）
func _build_bar() -> void:
	fold_button = HitButton.make(load("res://assets/ui/icons/fold_up.png"), GameMenu.GEAR_SIZE)
	fold_button.name = "Fold"
	fold_button.pressed.connect(func(): set_collapsed(not shop_frame.collapsed))
	add_child(fold_button)
	add_child(shop_frame.bar)
	move_child(shop_frame.bar, econ.get_index())
	for i in shop_frame.minis.size():
		var mini := shop_frame.minis[i]
		mini.pressed.connect(func(): act("buy", [i], mini))
		add_child(mini)


# ---------- 操作 ----------

## 做一步，拿到结果之后调 then(结果)，不给就是 apply。结果可能不是马上到（多人等房主），所以要接着做的都放进 then。
## source 是这一步对着的东西（没做成时抖它，在等时它上面转一个圈）。返回当场知道的结果（在等房主时原因是 VersusClient.WAIT）
func act(op: String, args := [], source: CanvasItem = null, then := Callable()) -> RunState.Outcome:
	var out := _perform(op, args)
	_finish_act(out, source, then)
	return out


func _finish_act(out: RunState.Outcome, source: CanvasItem, then: Callable) -> void:
	if then.is_valid():
		then.call(out)
	else:
		apply(out, source)


## 一个操作的结果：没做成按原因给反馈（抖一下，没有空位时再提示一句）；做成了按"发生了什么"放声音（SoundRules.run）、重新摆。返回做成了没有
func apply(out: RunState.Outcome, source: CanvasItem = null) -> bool:
	if not out.ok():
		if out.reason in ["no_gold", "no_slot", "blocked", "max_level", "no_target"] and source and is_instance_valid(source):
			UiDraw.shake(source)
		if out.reason == "no_slot":
			toast(tr("ui.shop.no_slot"))
		board.sync()
		return false
	_play_sounds(out.events)
	refresh(out.events)
	return true


func _play_sounds(events: Array) -> void:
	for id in SoundRules.run(events):
		Audio.play(id)


## refresh 的前一半：待选的牌（打开的卡包、天赋给的）来了而商店收着时自动展开，没选完时收起商店灰着
func _show_offers() -> void:
	var cards := not state.card_offer().is_empty()
	if shop_frame.collapsed and cards:
		_set_fold(false)
	fold_button.disabled = cards
	_show_pending()


## refresh 的后一半：卡位、牌、经济区、商店的底板
func _show_board(events: Array) -> void:
	var open := state.slots()
	for i in slots.size():
		slots[i].locked = i >= open
		var level := state.unlock_level(i)
		slots[i].lock_text = tr("ui.shop.unlock_at") % level if level else ""
	board.sync(events)
	board.play_effects(events)
	econ.show_state(state)
	econ_tag.show_state(state)
	shop_frame.show_state()


## 拿到额外的天赋（有来源的）：徽章从给它的天赋的座（不是天赋给的就是屏幕中间）冒出来，飞到牌子的"+N"，落下时"+N"才加上
func _fly_extras(events: Array) -> void:
	var extras: Array = events.filter(func(e): return e.type == "talent" and not e.source.is_empty())
	for k in extras.size():
		var e: Dictionary = extras[k]
		var from_seat: int = plaque.info.seats.find(e.source.id) + 1 if e.source.kind == "talent" else 0
		var origin: Vector2 = plaque.seat_rect(from_seat).get_center() if from_seat > 0 else get_global_rect().get_center()
		var target := plaque.extra_rect()
		var badge := TalentBadge.make(e.talent, EXTRA_FLY)
		badge.size = Vector2.ONE * EXTRA_FLY
		badge.pivot_offset = badge.size / 2
		badge.position = origin - global_position - badge.pivot_offset
		badge.scale = Vector2.ONE * 0.3
		badge.z_index = 100
		add_child(badge)
		plaque.landing += 1
		var tween := badge.create_tween()
		tween.tween_interval(k * 0.25)
		tween.tween_property(badge, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.35)
		tween.tween_property(badge, "position", target.get_center() - global_position - badge.pivot_offset, 0.5) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(badge, "scale", Vector2.ONE * target.size.y / EXTRA_FLY, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(func():
			badge.queue_free()
			if is_instance_valid(plaque):
				plaque.landing -= 1)


# ---------- 快捷键（PC，docs/design/ui.md 6.8）----------

## 按住 Tab 显示快捷键、松开收起（不让 Tab 切换焦点）
func _input(event: InputEvent) -> void:
	if global_var.touch or not (event is InputEventKey and event.keycode == KEY_TAB):
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	_place_keys()
	keys.set_shown(event.pressed and Modal.top(get_tree()) == null)
	keys.set_card(board.hovered, board.place_of(board.hovered) if board.hovered else [])


## 快捷键的总表放在队列中间
func _place_keys() -> void:
	keys.table_center = Vector2(size.x / 2, slots[0].position.y)


## F 买悬停的商店牌，E 卖悬停的牌，D 刷新，R 升级，Q 锁定，W 收起 / 展开商店；有盖着的一层、拖动中不响应。
## 完全收起时（shop_frame.bare）没有经济区，刷新、升级、锁定也不响应（商店的牌没有，本来就买不了）
func _unhandled_key_input(event: InputEvent) -> void:
	if global_var.touch or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if Modal.top(get_tree()) or board.card_being_dragged or board.picker != null:
		return
	var card = board.hovered if board.hovered and is_instance_valid(board.hovered) else null
	var at: Array = board.place_of(card) if card else []
	if shop_frame.bare and event.keycode in [KeyHints.KEYS.refresh, KeyHints.KEYS.level, KeyHints.KEYS.lock]:
		return
	match event.keycode:
		KeyHints.KEYS.buy:
			if at and at[0] == RunState.SHOP:
				board.return_card(card)
				act("buy", [at[1]], card)
		KeyHints.KEYS.sell:
			if at and at[0] != RunState.SHOP:
				if at[0] == RunState.HAND:
					hand.hold()  # 手牌先不重新居中：下一张挪到指针下，接着按 E 就卖它
				act("sell", [at], card)
		KeyHints.KEYS.refresh:
			act("refresh", [], econ.refresh_button)
		KeyHints.KEYS.level:
			act("buy_level", [], econ.upgrade)
		KeyHints.KEYS.lock:
			act("set_locked", [not state.locked], econ.lock_button)
		KeyHints.KEYS.fold:
			if fold_button.disabled or _covered():
				return
			Audio.play("click")
			set_collapsed(not shop_frame.collapsed)
			if keys.visible:  # 按住 Tab 时按的：按钮和队列挪了，键帽、总表跟着
				_place_keys()
				keys.redraw()
		_:
			return
	get_viewport().set_input_as_handled()


## 悬停的牌换了（按住 Tab 时跟着换提示）
func hover_changed() -> void:
	if keys.visible:
		keys.set_card(board.hovered, board.place_of(board.hovered) if board.hovered else [])


## 概率表：挂在"等级 + 经验条"那一块下面；已经开着就关掉
func open_odds() -> OddsTable:
	for table in find_children("*", "OddsTable", true, false):
		table.close()
		return null
	return OddsTable.open(self, state, econ.level_block)


# ---------- 收起商店 ----------

## 收起商店 / 展开：队列和手牌跟着变大 / 变小
func set_collapsed(on: bool) -> void:
	_set_fold(on)
	refresh()


func _set_fold(on: bool) -> void:
	shop_frame.collapsed = on
	fold_button.icon = load("res://assets/ui/icons/%s.png" % ("fold_down" if on else "fold_up"))
	_layout()


# ---------- 待选的牌、效果牌 ----------

## 待选的牌占着商店的位置：商店的牌藏起来，换成待选的那一块；牌按张数在这一块里居中
func _show_pending() -> void:
	var head := state.card_offer()
	board.show_shop = not shop_frame.collapsed and head.is_empty()
	shop_frame.show_frame()
	pending_panel.show_state(state)
	var count: int = head.get("cards", []).size()
	var card_w := CardFace.WIDTH * board.shop_scale
	var y := shop_frame.card_y()
	board.pending_centers = pending_panel.card_xs(count, card_w).map(func(x): return Vector2(x, y))


## 用手牌里的一张效果牌（细看面板的"打开 / 使用"、双击、拖出手牌那一排）：对着目标用的进入点选目标的状态，别的直接用（_used）
func use_item(card) -> void:
	var at := board.place_of(card)
	if at.is_empty() or at[0] != RunState.HAND:
		return
	var id: String = card.card_id
	if ItemDB.item(id).kind == "target":
		board.aim_item(card)
		return
	var from := Rect2(card.global_position - card.face.get_size() / 2, card.face.get_size())
	act("use", [at[1]], card, _used.bind(card, id, from))


## 用掉了一张效果牌：卡包打开，播打开的动画（逻辑先生效：摆出来的牌由动画带着
## 飞过去；商店的牌和底板跟着暗层淡出，待选的那一块淡入；已经摆着待选的牌时，摆着的那几张淡出，新开的盖在上面；
## 播完牌下面的"已有 N"再淡入）；别的直接按发生了什么重新摆。from 是这张牌原来的范围
func _used(out: RunState.Outcome, card, id: String, from: Rect2) -> void:
	if not out.ok():
		if is_instance_valid(card):
			UiDraw.shake(card)
		return
	if ItemDB.item(id).kind != "pack":
		apply(out)
		return
	var covered := state.pending_cards.size() > 1
	var leaving: Array = board.release_pending() if covered else board.release_shop()
	var frame_shown := shop_frame.visible
	apply(out)
	var cards: Array = board.pending_cards.duplicate()
	var fade_out := leaving.duplicate()
	if frame_shown:
		shop_frame.visible = true
		fade_out.append(shop_frame)
	for c in cards:
		c.offer.modulate.a = 0.0
	PackFx.play(self, id, from, cards, board.pending_centers.duplicate(), _pack_opened.bind(leaving, cards), fade_out,
		[] if covered else [pending_panel])


## 对着目标用的效果牌用在 target（目标的位置）上：复制出来的牌从目标那里飞进手牌；变掉的、打上标签的表现在 BuildBoard.play_effects；
## 置换摆出来的几张占商店的位置（同卡包，选一张）
func use_target(card, target: Array) -> void:
	var at := board.place_of(card)
	if at.is_empty() or at[0] != RunState.HAND:
		return
	var node = board.card_at(target.slice(0, 2))
	act("use", [at[1], target], card, _used_on.bind(card, node.position if node else size / 2))


func _used_on(out: RunState.Outcome, card, origin: Vector2) -> void:
	if not out.ok():
		if is_instance_valid(card):
			UiDraw.shake(card)
		board.sync()
		return
	board.gain_origin = origin
	apply(out)
	board.gain_origin = size / 2


## 开卡包的动画播完：淡出的商店牌去掉、底板按状态藏起来，待选的牌下面的"已有 N"淡入
func _pack_opened(leaving: Array, cards: Array) -> void:
	for c in leaving:
		if is_instance_valid(c):
			c.queue_free()
	shop_frame.modulate.a = 1.0
	shop_frame.show_frame()
	for c in cards:
		if is_instance_valid(c):
			c.offer.create_tween().tween_property(c.offer, "modulate:a", 1.0, PackFx.END)


## 选待选的牌里的第 i 张（卡包、天赋给的、事件摆的）：进手牌（从这张牌的位置飞过去），凑够三张接着播合成；
## 给了 to（拖到场上、手牌里）是放到那里（RunState.choose_card 的 to），给了 k 是插到第 k 个卡位前面（RunState.insert）。
## 返回 false 是没做成，牌要放回原处（在等房主的不算）
func choose_pending(i: int, to := [], k := -1) -> bool:
	if i >= board.pending_cards.size():
		return false
	var card = board.pending_cards[i]
	var then := _chosen.bind(card.position, board.spawn)
	var out := act("insert", [[RunState.PENDING, i], k], card, then) if k >= 0 else act("choose_card", [i, to] if to else [i], card, then)
	return out.ok() or out.reason == VersusClient.WAIT


func _chosen(out: RunState.Outcome, origin: Vector2, spawn: Variant) -> void:
	board.gain_origin = origin
	board.spawn = spawn
	apply(out)
	board.gain_origin = size / 2
	board.spawn = null


## 拖动时右下那一列收起来（手牌区一直到卖出那一条）
func set_dragging(on: bool) -> void:
	side.visible = not on


# ---------- 布局 ----------

## 三条横带（样稿 shop.js 的 renderShopPage）：商店和经济区同高；队列和手牌在剩下的高度里，队列最大 1 倍，
## 多出来的给手牌（最大 1 倍），再多的上下分成三份。都在安全区里面。
## 商店收着、设置里"收起商店后显示"不是"更大的牌"时多一排对方（strip），三排同一个缩放、列对齐，多的高度分成四份：
## "商店和对手"在细栏下面、紧凑卡的高；"完整对手"没有细栏、和队列一样高（样稿 build_foe.html、versus/build.html 的 full）
func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var x0: float = safe.left
	var x1: float = size.x - safe.right
	var bottom: float = size.y - maxf(MARGIN, safe.bottom)
	var edge: float = SIDE[touch]
	var right_w: float = RIGHT_W[touch]

	# 齿轮下面是收起 / 展开商店
	var gear_top: float = HitButton.top_inset() + safe.top
	fold_button.position = Vector2(x1 - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE, gear_top + GameMenu.GEAR_SIZE + FOLD_GAP[touch])
	fold_button.size = Vector2.ONE * GameMenu.GEAR_SIZE
	var collapsed := shop_frame.collapsed
	var bare := shop_frame.bare
	shop_frame.show_frame()
	board.show_shop = not collapsed and state.card_offer().is_empty()
	econ.bar = collapsed
	if collapsed:
		shop_frame.layout_bar(x0, x1 - float(GEAR_STRIP[touch]), MARGIN + safe.top, touch)

	# 商店和经济区
	shop_frame.layout(x0, Rect2(x1 - float(GEAR_STRIP[touch]) - right_w + 10, MARGIN + safe.top, right_w - 10, 0), touch)
	pending_panel.position = shop_frame.shop_rect.position
	pending_panel.size = shop_frame.shop_rect.size

	# 队列和手牌（收起时、那一竖条一直占着时，队列让开它）
	var queue_top := MARGIN + float(safe.top) if bare else (shop_frame.bar.get_rect().end.y if collapsed else shop_frame.shop_rect.end.y) + GAP_ROW
	var room_y := bottom - queue_top - GAP_AH
	var queue_right: float = x1 - GEAR_STRIP[touch] if collapsed or _strip_taken() else x1 - edge
	var full := BoardLayout.card_height(1, false)
	var foe_on := collapsed and GameSettings.collapsed_view != "cards"
	var strip_top := _strip_room(bare)
	var strip_gap := _strip_gap(bare)
	var foe_full := full if bare else FoeStrip.CARD_HEIGHT
	var max_scale := (room_y - strip_top - strip_gap) / (2 * full + foe_full) if foe_on else room_y / 2 / full
	var columns := BoardLayout.columns(x0 + edge, queue_right, minf(1.0, max_scale))
	var row_h := BoardLayout.card_height(columns.scale, false)
	var foe_h: float = foe_full * columns.scale
	var foe_room := strip_top + foe_h + strip_gap if foe_on else 0.0
	var hand_scale: float = columns.scale if foe_on else minf(1.0, (room_y - row_h) / full)
	var hand_h := BoardLayout.card_height(hand_scale, false)
	var extra := bottom - (queue_top + foe_room + row_h + GAP_AH + hand_h)
	var share := extra / (4 if foe_on else 3)
	var foe_y := queue_top + strip_top + share
	var queue_y := queue_top + foe_room + share * (2 if foe_on else 1)
	var hand_y := queue_y + row_h + GAP_AH + share
	strip.visible = foe_on
	strip.layout(columns, foe_y, foe_h, bare)
	econ_tag.visible = bare
	econ_tag.place(columns.right, foe_y)
	for i in slots.size():
		slots[i].size = Vector2(columns.width, row_h)
		slots[i].position = Vector2(columns.center.call(i), queue_y + row_h / 2)
	board.lineup_scale = columns.scale
	front_mark.size = front_mark.get_combined_minimum_size()
	front_mark.position = Vector2(columns.x.call(0) + 4, queue_y - 16 - front_mark.size.y / 2)
	var corner: float = CORNER_W[touch]
	var hand_left := x0 + corner + BAND
	var hand_right := x1 - right_w - 30
	hand.layout(hand_y, hand_left, hand_right, hand_scale)

	# 右下的一列：在手牌那一排的高度里排开
	side.layout(Vector2(x1 - right_w - 6, hand_y), right_w - 10, hand_h, hand_y - (queue_y + row_h), touch)

	# 拖动：大图在商店那一排；手牌区一直到卖出那一条前面的空带；卖出在右下角。牌和字在安全区里面，
	# 松手的范围和画出来的一样铺到屏幕边：手牌区、两边的空带到下边，卖出的底色到右边和下边
	board.preview = Rect2(0, safe.top + MARGIN / 2, size.x, queue_y - safe.top - MARGIN)
	board.hand_zone = Rect2(hand_left, hand_y - 12, x1 - corner - BAND - hand_left, size.y - hand_y + 12)
	board.band_zones = [Rect2(x0 + corner, hand_y - 12, BAND, board.hand_zone.size.y), Rect2(x1 - corner - BAND, hand_y - 12, BAND, board.hand_zone.size.y)]
	board.sell_rect = Rect2(x1 - corner, hand_y - 12, corner, size.y - safe.bottom - hand_y + 12)
	board.sell_paint = Rect2(x1 - corner, hand_y - 12, size.x - x1 + corner, size.y - hand_y + 12)
	board.gain_origin = size / 2

	# 左下角的牌子：贴着手牌这一排的底
	var plaque_w: float = corner - PLAQUE_INSET[touch]
	var plaque_h := plaque.full_height()
	plaque.size = Vector2(plaque_w, plaque_h)
	plaque.position = Vector2(x0 + (corner - plaque_w) / 2 + 4.0, hand_y + hand_h - plaque_h)
	if is_node_ready():
		board.sync([], 0)


## 一句很快消失的提示（没有空位）：在屏幕中间偏下
func toast(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"GroupLabel"
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", Color("ffe7a8"))
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.z_index = 1600
	add_child(label)
	label.size = label.get_combined_minimum_size()
	label.position = Vector2((size.x - label.size.x) / 2, size.y * 0.55)
	var tween := label.create_tween()
	tween.tween_interval(TOAST_TIME * 0.6)
	tween.tween_property(label, "modulate:a", 0.0, TOAST_TIME * 0.4)
	tween.tween_callback(label.queue_free)
