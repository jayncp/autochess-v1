extends Control
## 冒险模式的备战页面（计划 docs/plans/shop-build-dev.md、adventure-ui-dev.md，交互规则 docs/plans/shop-build-ui.md、adventure-mvp-ui.md，
## 样稿 design-workspace/mockups/shop/、mockups/adventure/）：
## 三条横带：上排商店（4 张角色、2 件装备）和右边的经济区，中间我方队列（7 格，按等级解锁），下排左下角的牌子（RunPlaque：回合、生命、
## 天赋的座）、手牌和右边的战斗区（这一回合的对手 FoeRow；查看对手、特殊事件（有事件没处理完时亮，打开事件的弹窗）、整理手牌；
## 选对手 / 开始战斗）。
## 齿轮在右上角（统一交互的约定），经济区让开它。
## 状态是唯一的事实：备战那一半问 RunState，一局的流程问 AdventureRun；页面不另存金币、商店、手牌、队列、对手，每个操作调它们的方法，
## 按 Outcome 给反馈、按事件重新摆卡（apply）；数和"能不能"都问它们的查询。存不存档是 AdventureRun 的事。
## 卡牌和拖放在 BuildBoard（cards），手牌的排法沿用闯关布阵的 player_hand。
## 这一局（AdventureRun.current）在场景之间共用：开战时战斗盖在这一页上面，打完回来。
## 布局按画布大小算，都在安全区里面（背景、卖出那一条的底色铺到边）；手机上按钮的点击范围不小于 110。

signal back_to_menu
## 开战：options 交给战斗页面（battle.gd 的 options：算好的结算、结束时的按钮、菜单里的保存并退出）
signal start_battle(options: Dictionary)
## 这一局结束了（出局、止步、通关）：去结算页
signal run_over

const MARGIN := 14.0
const GAP_ROW := 32.0
## 队列和手牌之间
const GAP_AH := 24.0
## 齿轮那一竖条的宽（齿轮在安全区的右上角，经济区、收起时的队列让开它；手机上让开点击范围）
const GEAR_STRIP := {false: GameMenu.GEAR_INSET.x + GameMenu.GEAR_SIZE + 12, true: GameMenu.GEAR_INSET.x + (GameMenu.GEAR_SIZE + HitButton.HIT) / 2 + 8}
## 经济区、战斗区的宽：PC、手机
const RIGHT_W := {false: 352.0, true: 420.0}
## 商店：上下左右的空、角色和装备之间多出来的空、相邻两张最少空多少；经济区最矮多少
const SHOP_PAD := {"top": 12.0, "bottom": 10.0, "x": 22.0}
const SHOP_SEP := 40.0
const SHOP_MIN_GAP := 30.0
const SHOP_MAX_GAP := {false: 40.0, true: 56.0}
const SHOP_SCALE := 0.68
const ECON_MIN := 316.0
## 卖出那一条的宽（安全区里面）、和手牌区之间的空带
const CORNER_W := {false: 140.0, true: 150.0}
const BAND := 60.0
## 收起后的细栏：高（手机上点击范围 110，PC 100）、里面的边距和简写之间的空
const BAR_HEIGHT := {false: 100.0, true: 110.0}
const BAR_PAD := 14.0
const MINI_GAP := 10.0
## 齿轮下面的收起 / 展开按钮离齿轮多远（手机上两个的点击范围各 110、不重叠）
const FOLD_GAP := {false: 12.0, true: 44.0}
## 战斗区：图标按钮的图形边长、开始战斗的高
const ICON_BUTTON := {false: 66.0, true: 96.0}
const START_HEIGHT := {false: 84.0, true: 104.0}
const ADD_GOLD := 50
## 拿到额外的天赋时飞的徽章多大（落到"+N"时缩到它的高）
const EXTRA_FLY := 96.0
const TOAST_TIME := 1.2
const SAVE_ICON := preload("res://assets/ui/icons/save.png")
const PLAY_ICON := preload("res://assets/ui/icons/play.png")
const RETRY_ICON := preload("res://assets/ui/icons/refresh.png")
const REWIND_ICON := preload("res://assets/ui/icons/back.png")
const CROWN := preload("res://assets/ui/adventure/crown.png")
const BROKEN_HEART := preload("res://assets/ui/adventure/life_sealed.png")

var run: AdventureRun
var state: RunState:
	get:
		return run.player

@onready var board: BuildBoard = $cards
@onready var hand = $hand
var econ := EconPanel.new()
var shop_frame := Control.new()
var battle := VBoxContainer.new()
## 这一回合的对手（战斗区上面一行）、查看对手
var foe_row := FoeRow.new()
var view_button: HitButton
var sort_button: HitButton
var start_button := UiButton.new()
## 左下角的牌子：回合、生命、天赋的座
var plaque := RunPlaque.new()
## 待选的牌（打开的卡包、天赋给的几张里选 1 张）占着商店的位置
var pending_panel := PendingPanel.new()
## 选天赋的弹窗（开着时；收起了是 null 或已经关掉的）
var talent_layer: TalentLayer
## 特殊事件的弹窗（同上）
var event_layer: EventLayer
## 特殊事件的图标按钮（战斗区中间那一排，有事件没处理完时亮）
var event_button: HitButton
var front_mark := HBoxContainer.new()
var peek := CardPeek.new()
## 商店收起成细栏（这一页里记着，不存档）
var collapsed := false
var fold_button: HitButton
var shop_bar := Control.new()
var minis: Array[ShopMini] = []
## 按住 Tab 显示的快捷键（PC）
var keys := KeyHints.new()
var slots: Array[CardSlot] = []
## 开战了还没回来
var _in_battle := false
## 战斗页面里点了结束的按钮之后（结算、重来）发生了什么：回到这一页时按它重新摆
var _after_battle: RunState.Outcome
## 商店每一格的中心（布局给出）、商店那一块的范围、分隔线的 x
var _shop_rect := Rect2()
var _separator_x := 0.0
var _bar_separator_x := 0.0


func _ready() -> void:
	run = AdventureRun.current
	shop_frame.mouse_filter = MOUSE_FILTER_IGNORE
	shop_frame.draw.connect(_draw_shop_frame)
	add_child(shop_frame)
	move_child(shop_frame, $Shade.get_index() + 1)
	add_child(econ)
	move_child(econ, shop_frame.get_index() + 1)
	add_child(pending_panel)
	move_child(pending_panel, econ.get_index())
	econ.buy_level_pressed.connect(func(): apply(state.buy_level(), econ.upgrade))
	econ.refresh_pressed.connect(func(): apply(state.refresh(), econ.refresh_button))
	econ.lock_pressed.connect(func(): apply(state.set_locked(not state.locked), econ.lock_button))
	econ.draw.connect(func(): shop_bar.queue_redraw())
	econ.level_pressed.connect(open_odds)
	_build_front_mark()
	_build_battle()
	add_child(plaque)
	plaque.name = "Plaque"
	plaque.pressed.connect(open_status)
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
	keys.buttons = [[econ.refresh_button, KeyHints.key_name(KeyHints.KEYS.refresh)], [econ.upgrade, KeyHints.key_name(KeyHints.KEYS.level)],
		[econ.lock_button, KeyHints.key_name(KeyHints.KEYS.lock)]]
	add_child(keys)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility_changed)
	_layout()
	refresh()
	_auto_open_talent.call_deferred()


## 齿轮菜单：继续、设置、（调试版）加 50 金币、拿一张效果牌、指定下一个事件、拿一条事件给的天赋，保存并退出
## （不再确认：存档已经是最近的存档点那一刻的，不另存）
func open_menu() -> GameMenu:
	var extra := [["ui.shop.add_gold", null, add_gold], ["ui.adventure.debug_item", null, open_item_chooser],
		["ui.adventure.debug_event", null, open_event_chooser], ["ui.adventure.debug_talent", null, open_talent_chooser]] if OS.is_debug_build() else []
	var menu := GameMenu.open(self, false, false, extra, "ui.adventure.save_quit", SAVE_ICON)
	menu.back_pressed.connect(func(): back_to_menu.emit())
	return menu


## 这一局的概况：挂在左下角的牌子上面（牌子亮着，关掉时恢复）
func open_status() -> RunStatus:
	var status := RunStatus.open(self, run, plaque.get_global_rect())
	plaque.open = true
	status.tree_exited.connect(func():
		if is_instance_valid(plaque):
			plaque.open = false)
	return status


## 调试版的入口：直接加金币（和别的备战操作一样，到下一个存档点才存进去，重来会退回；对局记录里记成调试的操作）
func add_gold() -> void:
	state.debug_gold(ADD_GOLD)
	refresh()


## 调试版的入口：拿一张效果牌（每种列一个按钮，点了进手牌；同 add_gold，记成调试的操作）
func open_item_chooser() -> ItemChooser:
	return ItemChooser.open(self, func(id: String) -> void: apply(state.debug_item(id)))


## 调试版的入口：指定下一个事件（每个事件一个按钮；下一个事件的回合摆出的两个里有它；同 add_gold，记成调试的操作）
func open_event_chooser() -> ItemChooser:
	var entries := EventDB.all().keys().map(func(id): return [id, EventDB.event_name(id)])
	var pick := func(id: String) -> void:
		if apply(state.debug_event(id)):
			_toast(tr("ui.event.next") % EventDB.event_name(id))
	return ItemChooser.open(self, pick, "ui.adventure.debug_event", entries)


## 调试版的入口：拿一条事件给的天赋（每个事件一个按钮，点的是算作哪个事件给的；从天赋池里随机拿一条，是额外的天赋，飞到牌子的"+N"；
## 同 add_gold，记成调试的操作）
func open_talent_chooser() -> ItemChooser:
	var entries := EventDB.all().keys().map(func(id): return [id, EventDB.event_name(id)])
	return ItemChooser.open(self, func(id: String) -> void: apply(state.debug_talent(id)), "ui.adventure.debug_talent", entries)


# ---------- 操作的结果 ----------

## 一个操作的结果：没做成按原因给反馈（抖一下，没有空位时再提示一句）；做成了按"发生了什么"重新摆。返回做成了没有
func apply(out: RunState.Outcome, source: CanvasItem = null) -> bool:
	if not out.ok():
		if out.reason in ["no_gold", "no_slot", "blocked", "max_level", "no_target"] and source and is_instance_valid(source):
			CardDetail.shake(source)
		if out.reason == "no_slot":
			_toast(tr("ui.shop.no_slot"))
		board.sync()
		return false
	refresh(out.events)
	return true


## 按状态重画整页。待选的牌（打开的卡包、天赋给的）来了而商店收着时自动展开，没选完时收起商店灰着；
## 来了天赋时打开选天赋的弹窗，弹窗开着时跟着重画（删除的动画），选完了关掉；事件的弹窗同样（来了事件、天赋的弹窗没开着时打开）
func refresh(events: Array = []) -> void:
	var cards := not state.card_offer().is_empty()
	if collapsed and cards:
		_set_fold(false)
	fold_button.disabled = cards
	_show_pending()
	if talent_open():
		if state.talent_offer().is_empty():
			talent_layer.close()
		else:
			talent_layer.show_state(state, events)
	elif events.any(func(e): return e.type == "offer" and e.kind == "talent"):
		open_talent()
	if event_open():
		if state.event_offer().is_empty():
			event_layer.close()
		else:
			event_layer.show_state(state)
	elif events.any(func(e): return e.type == "offer" and e.kind == "event" and e.has("events")) and not talent_open():
		open_event()
	var open := state.slots()
	for i in slots.size():
		slots[i].locked = i >= open
		var level := state.unlock_level(i)
		slots[i].lock_text = tr("ui.shop.unlock_at") % level if level else ""
	board.sync(events)
	board.play_effects(events)
	econ.show_state(state)
	shop_frame.queue_redraw()
	for i in minis.size():
		minis[i].visible = collapsed and i < state.shop.size()
		if minis[i].visible:
			minis[i].show_offer(state, i)
	plaque.show_run(run)
	_fly_extras(events)
	var foe_key := [state.turn, run.picked, run.foes.map(func(f): return f.code)]
	if foe_row.get_meta("key", []) != foe_key:
		foe_row.set_meta("key", foe_key)
		foe_row.show_run(run)
	_show_buttons()


## 拿到额外的天赋（别的天赋给的、事件给的）：徽章从给它的天赋的座（没有就是屏幕中间）冒出来，飞到牌子的"+N"，落下时"+N"才加上
func _fly_extras(events: Array) -> void:
	var extras: Array = events.filter(func(e): return e.type == "talent" and (e.from != "" or e.event != ""))
	for k in extras.size():
		var e: Dictionary = extras[k]
		var from_seat: int = run.talent_seats().find(e.from) + 1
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


## 战斗区的按钮按状态重画
func _show_buttons() -> void:
	# 主按钮按先后：有天赋没选是"选择天赋"、有事件没处理完是"处理事件"（都一直能点），没选对手是"选对手"，选了是"开始战斗"；
	# 灰不灰问 AdventureRun。对手那一行一直能点（没选对手时打开选对手的那一层，有东西没选完时那一层只能看）
	var picked := run.picked >= 0
	if state.talent_offer():
		start_button.text = "ui.adventure.choose_talent"
		start_button.disabled = false
	elif state.event_offer():
		start_button.text = "ui.event.handle"
		start_button.disabled = false
	else:
		start_button.text = "ui.battle.start" if picked else "ui.adventure.pick"
		start_button.disabled = run.can_battle() != "" if picked else run.can_pick(0) != ""
	view_button.disabled = not picked
	event_button.disabled = state.event_offer().is_empty()
	foe_row.disabled = run.end != ""


# ---------- 快捷键（PC，docs/plans/shop-build-ui.md 4.6）----------

## 按住 Tab 显示快捷键、松开收起（不让 Tab 切换焦点）
func _input(event: InputEvent) -> void:
	if global_var.touch or not (event is InputEventKey and event.keycode == KEY_TAB):
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	keys.table_center = Vector2(size.x / 2, slots[0].position.y)
	keys.set_shown(event.pressed and Modal.top(get_tree()) == null)
	keys.set_card(board.hovered, board.place_of(board.hovered) if board.hovered else [])


## F 买悬停的商店牌，E 卖悬停的牌，D 刷新，R 升级，Q 锁定；有盖着的一层、拖动中不响应
func _unhandled_key_input(event: InputEvent) -> void:
	if global_var.touch or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if Modal.top(get_tree()) or board.card_being_dragged or board.picking != null:
		return
	var card = board.hovered if board.hovered and is_instance_valid(board.hovered) else null
	var at: Array = board.place_of(card) if card else []
	match event.keycode:
		KeyHints.KEYS.buy:
			if at and at[0] == RunState.SHOP:
				board.return_card(card)
				apply(state.buy(at[1]), card)
		KeyHints.KEYS.sell:
			if at and at[0] != RunState.SHOP:
				if at[0] == RunState.HAND:
					hand.hold()  # 手牌先不重新居中：下一张挪到指针下，接着按 E 就卖它
				apply(state.sell(at), card)
		KeyHints.KEYS.refresh:
			apply(state.refresh(), econ.refresh_button)
		KeyHints.KEYS.level:
			apply(state.buy_level(), econ.upgrade)
		KeyHints.KEYS.lock:
			apply(state.set_locked(not state.locked), econ.lock_button)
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


## 商店收起成细栏 / 展开：队列和手牌跟着变大 / 变小
func set_collapsed(on: bool) -> void:
	_set_fold(on)
	refresh()


func _set_fold(on: bool) -> void:
	collapsed = on
	fold_button.icon = load("res://assets/ui/icons/%s.png" % ("fold_down" if on else "fold_up"))
	_layout()


## 待选的牌占着商店的位置：商店的牌藏起来，换成待选的那一块；牌按张数在这一块里居中
func _show_pending() -> void:
	var head := state.card_offer()
	board.show_shop = not collapsed and head.is_empty()
	shop_frame.visible = not collapsed and head.is_empty()
	var key := var_to_str(head)
	if pending_panel.get_meta("key", "") != key:
		pending_panel.set_meta("key", key)
		pending_panel.show_state(state)
	var count: int = head.get("cards", []).size()
	var card_w := CardFace.WIDTH * board.shop_scale
	var y := _shop_rect.position.y + SHOP_PAD.top + (_shop_rect.size.y - SHOP_PAD.top - SHOP_PAD.bottom - ShopOffer.height(board.shop_scale)) / 2 \
		+ BoardLayout.card_height(board.shop_scale, false) / 2
	board.pending_centers = pending_panel.card_xs(count, card_w).map(func(x): return Vector2(x, y))


## 用手牌里的一张效果牌（细看面板的"打开 / 使用"、双击、拖出手牌那一排）：卡包打开，播打开的动画（逻辑先生效：摆出来的牌由动画带着
## 飞过去；商店的牌和底板跟着暗层淡出，待选的那一块淡入；已经摆着待选的牌时，摆着的那几张淡出，新开的盖在上面；
## 播完牌下面的"已有 N"再淡入）；对着目标用的进入点选目标的状态；别的直接按发生了什么重新摆
func use_item(card) -> void:
	var at := board.place_of(card)
	if at.is_empty() or at[0] != RunState.HAND:
		return
	var id: String = card.card_id
	if ItemDB.item(id).kind == "target":
		board.start_pick(card)
		return
	var from := Rect2(card.global_position - card.face.get_size() / 2, card.face.get_size())
	var out := state.use(at[1])
	if not out.ok():
		CardDetail.shake(card)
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
		c.get_meta("offer").modulate.a = 0.0
	PackFx.play(self, id, from, cards, board.pending_centers.duplicate(), _pack_opened.bind(leaving, cards), fade_out,
		[] if covered else [pending_panel])


## 对着目标用的效果牌用在 target（目标的位置）上：复制出来的牌从目标那里飞进手牌；变掉的、打上标签的表现在 BuildBoard.play_effects；
## 置换摆出来的几张占商店的位置（同卡包，选一张）
func use_target(card, target: Array) -> void:
	var at := board.place_of(card)
	if at.is_empty() or at[0] != RunState.HAND:
		return
	var node = board.card_at(target.slice(0, 2))
	var out := state.use(at[1], target)
	if not out.ok():
		CardDetail.shake(card)
		board.sync()
		return
	board.gain_origin = node.position if node else size / 2
	apply(out)
	board.gain_origin = size / 2


## 开卡包的动画播完：淡出的商店牌去掉、底板按状态藏起来，待选的牌下面的"已有 N"淡入
func _pack_opened(leaving: Array, cards: Array) -> void:
	for c in leaving:
		if is_instance_valid(c):
			c.queue_free()
	shop_frame.modulate.a = 1.0
	shop_frame.visible = not collapsed and state.card_offer().is_empty()
	for c in cards:
		if is_instance_valid(c):
			c.get_meta("offer").create_tween().tween_property(c.get_meta("offer"), "modulate:a", 1.0, PackFx.END)


## 选待选的牌里的第 i 张（卡包、天赋给的、事件摆的）：进手牌（从这张牌的位置飞过去），凑够三张接着播合成；
## 事件摆的（变化、熔炼）选完了、事件还能接着办时再打开事件的弹窗
func choose_pending(i: int) -> void:
	if i >= board.pending_cards.size():
		return
	var head := state.card_offer()
	var from_event: bool = head.get("kind", "") == "event" or head.get("kind", "") == "swap" and EventDB.has(head.get("item", ""))
	board.gain_origin = board.pending_cards[i].position
	apply(state.choose_card(i))
	board.gain_origin = size / 2
	if from_event and state.event_in_progress() and not event_open() and Modal.top(get_tree()) == null:
		open_event()


## 拖动时战斗区收起来（手牌区一直到卖出那一条）
func set_dragging(on: bool) -> void:
	battle.visible = not on


# ---------- 开战 ----------

## 主按钮：有天赋没选是"选择天赋"（打开选天赋的弹窗），有事件没处理完是"处理事件"（打开事件的弹窗），
## 还没选对手是"选对手"（打开选对手的一层），选了是"开始战斗"
func _on_start_pressed() -> void:
	if state.talent_offer():
		open_talent()
		return
	if state.event_offer():
		open_event()
		return
	if run.picked < 0:
		open_pick()
		return
	var out := run.battle()
	if not out.ok():
		CardDetail.shake(start_button)
		return
	var enemy := run.foe_lineup(run.picked)
	var mine := state.lineup()
	global_var.battle_card_list_1 = enemy.map(func(u): return u[0])
	global_var.battle_equip_list_1 = enemy.map(func(u): return u[1])
	global_var.battle_card_list_2 = mine.map(func(u): return u[0])
	global_var.battle_equip_list_2 = mine.map(func(u): return u[1])
	global_var.battle_level = ""
	_in_battle = true
	_after_battle = null
	start_battle.emit({"sim": run.fight.sim, "lineups": {1: enemy, 2: mine}, "ending": battle_ending,
		"menu_back": ["ui.adventure.save_quit", SAVE_ICON, func(): back_to_menu.emit()]})


## 战斗结束时战斗页面放什么（battle.gd 的 options.ending，docs/plans/adventure-mvp-ui.md 4.5）：
## - 赢："继续"，原因后面是赢到的卡包（精英是事件的图标：精英的奖励）；
## - 输：金色的"调整阵容"（回到开战前）、"重来这回合"（回到选定对手时）和"继续 ♥−1"；平：同样，卡包灰掉、划掉，"继续"不扣生命；
##   两种重来下面各一句回到哪一刻；
## - 只剩 1 点生命时输了："继续"换成红色的"结束这一局"，确认一次；
## - 最后一个回合输了、平了：结果上面一个王冠，两种重来和"结束这一局"，确认一次。
## 点了之后结算（settle）或重来（rewind、retry），回到这一页再按发生了什么重新摆
func battle_ending(_winner: int) -> Dictionary:
	var result: String = run.fight.result
	var foe: Dictionary = run.foes[run.fight.foe]
	var pack: String = foe.get("elite", "") if foe.get("elite", "") else foe.pack
	var art: Texture2D = EventCard.icon(pack) if foe.get("elite", "") else null
	if result == "win":
		return {"reward": pack, "reward_art": art, "buttons": [{"text": "ui.adventure.continue", "icon": PLAY_ICON, "style": "primary", "on_press": _settle}]}
	var buttons := [{"text": "ui.adventure.rewind", "icon": REWIND_ICON, "style": "primary", "note": tr("ui.adventure.rewind_note"),
		"on_press": _rewind}, {"text": "ui.adventure.retry", "icon": RETRY_ICON, "style": "plain", "note": tr("ui.adventure.retry_note"),
		"on_press": _retry}]
	var ending := {"buttons": buttons}
	if result == "draw":
		ending.reward = pack
		ending.reward_art = art
		ending.reward_lost = true
	if run.final_round():
		ending.mark = "round_final"
		buttons.append({"text": "ui.adventure.end", "icon": CROWN, "style": "danger", "on_press": _settle,
			"confirm": {"title": "ui.adventure.end_title", "ok": "ui.adventure.end", "emblem": CROWN}})
	elif result == "loss" and state.life <= 1:
		buttons.append({"text": "ui.adventure.end", "icon": BROKEN_HEART, "style": "danger", "on_press": _settle,
			"confirm": {"title": "ui.adventure.end_title", "ok": "ui.adventure.end", "emblem": BROKEN_HEART}})
	else:
		buttons.append({"text": "ui.adventure.continue", "style": "plain", "life": -1 if result == "loss" else 0, "on_press": _settle})
	return ending


func _settle() -> void:
	_after_battle = run.settle()


func _retry() -> void:
	_after_battle = run.retry()


func _rewind() -> void:
	_after_battle = run.rewind()


## 选天赋的弹窗（已经开着就是它）：点一张就是选它，叉是删掉；收起就是关掉这一层。没有天赋要选时是 null
func open_talent() -> TalentLayer:
	if talent_open():
		return talent_layer
	if state.talent_offer().is_empty():
		return null
	talent_layer = TalentLayer.open(self, state, start_button, open_menu)
	talent_layer.chose.connect(_choose_talent)
	talent_layer.discarded.connect(func(i: int): apply(state.discard_talent(i)))
	return talent_layer


## 选第 i 个位置的天赋：逻辑立刻生效、主按钮跟着变；那张飞到左下角牌子上这一次的座，弹窗退掉，播完再按发生了什么重新摆
## （天赋给的牌飞进手牌、金币变了）
func _choose_talent(i: int) -> void:
	var stage := int(state.talent_offer().get("stage", 0))
	var out := state.choose_talent(i)
	if not out.ok():
		apply(out)
		return
	_show_buttons()
	talent_layer.play_chosen(i, plaque.seat_rect(stage), apply.bind(out))


func talent_open() -> bool:
	return is_instance_valid(talent_layer) and not talent_layer.is_queued_for_deletion()


## 进这一页（读档回来）、打完回来时天赋还没选：自动打开选天赋的弹窗；天赋选了、事件没处理完时打开事件的弹窗
func _auto_open_talent() -> void:
	if Modal.top(get_tree()) != null:
		return
	if state.talent_offer():
		open_talent()
	elif state.event_offer() and board.picking == null:
		open_event()


# ---------- 特殊事件（docs/plans/events.md 第 6 节）----------

## 事件的弹窗（已经开着就是它）：还没选时点一张就是选它（魔鬼交易、精英先确认一次），选了之后点选项办一步（对着牌做的先选目标），
## 右上角放弃（确认一次）或完成；收起就是关掉这一层。没有事件时是 null
func open_event() -> EventLayer:
	if event_open():
		return event_layer
	if state.event_offer().is_empty():
		return null
	event_layer = EventLayer.open(self, state, start_button, open_menu)
	event_layer.chose.connect(_choose_event)
	event_layer.stepped.connect(_event_step)
	event_layer.finished.connect(_finish_event)
	return event_layer


func event_open() -> bool:
	return is_instance_valid(event_layer) and not event_layer.is_queued_for_deletion()


## 选摆出来的第 i 个事件：主动选的风险（选了就成交：魔鬼交易、精英）先确认一次，红色的确定
func _choose_event(i: int) -> void:
	var id: String = state.event_offer().offer[i]
	var def := state.event_def(id)
	if EventCard.is_risky(def):
		var text := "\n".join(EventCard.lines(def).map(func(line): return line[0]))
		var ok: bool = await Dialog.confirm(self, "%s：%s" % [EventDB.event_name(id), tr("ui.event.deal_title")], text, "ui.dialog.confirm", true,
			EventCard.icon(id)).closed
		if not ok:
			return
	apply(state.choose_event(i))


## 办选了的事件的第 option 个选项：不对着牌做的直接办；对着牌做的收起弹窗、进入点选目标的状态（熔炼选两张）
func _event_step(option: int) -> void:
	var opt: Dictionary = state.event_options()[option]
	if not opt.has("act"):
		apply(state.event_step(option), event_layer.options[option] if event_open() else null)
		return
	event_layer.close()
	_pick_event_target(option, [])


## 点选事件的目标：已经选了 chosen（青色的框包着）；够了（熔炼两张，别的一张）就办。再点已选的那张是不要它、重新选第一张；
## 取消（提示上的叉、空白处、右键、Esc）是整个不办：回到事件的弹窗，选了的清掉，状态没动过（选够了才办这一步、付钱）
func _pick_event_target(option: int, chosen: Array) -> void:
	var id: String = state.event_offer().event
	var act: Dictionary = state.event_options()[option].act
	var zones := board.chosen_zones(chosen) + board.zones_for(state.event_targets(option, chosen), BuildBoard.AIM_LABELS.get(act.do, "ui.drop.apply"))
	var need := 2 if state.event_def().get("pair", false) else 1
	var on_pick := func(at: Array) -> void:
		if at in chosen:
			_pick_event_target.call_deferred(option, [])
			return
		var picked := chosen + [at]
		if picked.size() < need:
			_pick_event_target.call_deferred(option, picked)
		else:
			_do_event_step(option, picked)
	board.start_event_pick(id, zones, "ui.pick.second" if chosen else "ui.pick.target", on_pick, open_event)


## 对着选好的目标办一步：复制出来的牌从目标那里飞进手牌（同 use_target）
func _do_event_step(option: int, targets: Array) -> void:
	var node = board.card_at(targets[0].slice(0, 2))
	board.gain_origin = node.position if node else size / 2
	var out := state.event_step(option, targets)
	board.gain_origin = size / 2
	if not apply(out):
		open_event()


## 放弃（一步都没办，确认一次：这一次就没了）或完成（办过一步之后）
func _finish_event() -> void:
	if state.event_offer().get("steps", 0) == 0:
		var ok: bool = await Dialog.confirm(self, tr("ui.event.skip_title"), tr("ui.event.skip_text"), "ui.event.skip", true).closed
		if not ok:
			return
	apply(state.skip_event())


## 选对手：盖在这一页上的整屏的一层；点"选这个"就是选定，回到这一页
func open_pick() -> PickLayer:
	var layer := PickLayer.open(self, run, peek)
	layer.chose.connect(func(i: int):
		layer.close()
		apply(run.pick_opponent(i), start_button))
	return layer


## 查看对手（选定之后）：同一层只有选定的那一排
func open_view() -> PickLayer:
	return PickLayer.open(self, run, peek, true) if run.picked >= 0 else null


## 打完回来（战斗页面里点了继续、两种重来、结束这一局）：这一局结束了去结算页；重来是整个状态换了，卡牌节点重新生成；
## 结算了按发生了什么重新摆（赢到的卡包从画面中间飞进手牌）
func _on_visibility_changed() -> void:
	if not visible:
		return
	_layout()
	if not _in_battle:
		return
	_in_battle = false
	var out := _after_battle
	_after_battle = null
	if run.end:
		run_over.emit()
		return
	if out == null:
		refresh()
	elif out.events and out.events[0].type in ["retry", "rewind"]:
		board.reset()
		board.sync([], 0)
		refresh()
	else:
		apply(out)
	_auto_open_talent()


# ---------- 布局 ----------

## 三条横带（样稿 shop.js 的 renderShopPage）：商店和经济区同高；队列和手牌在剩下的高度里，队列最大 1 倍，
## 多出来的给手牌（最大 1 倍），再多的上下分成三份。都在安全区里面
func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var x0: float = safe.left
	var x1: float = size.x - safe.right
	var bottom: float = size.y - maxf(MARGIN, safe.bottom)
	var side := 20.0 if touch else 40.0
	var right_w: float = RIGHT_W[touch]

	# 齿轮下面是收起 / 展开商店
	var gear_top: float = HitButton.top_inset() + safe.top
	fold_button.position = Vector2(x1 - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE, gear_top + GameMenu.GEAR_SIZE + FOLD_GAP[touch])
	fold_button.size = Vector2.ONE * GameMenu.GEAR_SIZE
	shop_frame.visible = not collapsed and state.card_offer().is_empty()
	shop_bar.visible = collapsed
	board.show_shop = not collapsed and state.card_offer().is_empty()
	econ.bar = collapsed
	if collapsed:
		_layout_bar(x0, x1, safe)

	# 商店和经济区
	var econ_rect := Rect2(x1 - float(GEAR_STRIP[touch]) - right_w + 10, MARGIN + safe.top, right_w - 10, 0)
	var shop_left := x0 + (8.0 if touch else 16.0)
	var shop_w := econ_rect.position.x - 22 - shop_left
	var room := shop_w - 2 * SHOP_PAD.x - SHOP_SEP
	var count := state.shop.size()
	var card_w := minf(CardFace.WIDTH * SHOP_SCALE, (room - (count - 1) * SHOP_MIN_GAP) / count)
	var card_scale := card_w / CardFace.WIDTH
	var card_h := BoardLayout.card_height(card_scale, false)
	var offer_h := ShopOffer.height(card_scale)
	var shop_h := maxf(SHOP_PAD.top + offer_h + SHOP_PAD.bottom, ECON_MIN)
	shop_h = maxf(shop_h, 2 * econ.row_height() + 2 * EconPanel.PAD.y + 2 * EconPanel.GAP + 70)
	var gap := minf(SHOP_MAX_GAP[touch], (room - count * card_w) / (count - 1))
	_shop_rect = Rect2(shop_left, econ_rect.position.y, shop_w, shop_h)
	econ_rect.size.y = shop_h
	if not collapsed:
		econ.position = econ_rect.position
		econ.size = econ_rect.size
	var x := shop_left + SHOP_PAD.x + (room - count * card_w - (count - 1) * gap) / 2
	var top := _shop_rect.position.y + SHOP_PAD.top + (shop_h - SHOP_PAD.top - SHOP_PAD.bottom - offer_h) / 2
	var centers := []
	var characters := int(state.economy.shop.character)
	for i in count:
		if i == characters:
			_separator_x = x - gap + (SHOP_SEP + gap) / 2
			x += SHOP_SEP
		centers.append(Vector2(x + card_w / 2, top + card_h / 2))
		x += card_w + gap
	board.shop_centers = centers
	board.shop_scale = card_scale
	shop_frame.position = _shop_rect.position
	shop_frame.size = _shop_rect.size
	pending_panel.position = _shop_rect.position
	pending_panel.size = _shop_rect.size

	# 队列和手牌（收起时队列让开齿轮那一竖条）
	var queue_top := (shop_bar.get_rect().end.y if collapsed else _shop_rect.end.y) + GAP_ROW
	var room_y := bottom - queue_top - GAP_AH
	var queue_right: float = x1 - GEAR_STRIP[touch] if collapsed else x1 - side
	var columns := BoardLayout.columns(x0 + side, queue_right, minf(1.0, room_y / 2 / BoardLayout.card_height(1, false)))
	var row_h := BoardLayout.card_height(columns.scale, false)
	var hand_scale := minf(1.0, (bottom - queue_top - row_h - GAP_AH) / BoardLayout.card_height(1, false))
	var hand_h := BoardLayout.card_height(hand_scale, false)
	var extra := bottom - (queue_top + row_h + GAP_AH + hand_h)
	var queue_y := queue_top + extra / 3
	var hand_y := queue_y + row_h + GAP_AH + extra / 3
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

	# 战斗区：对手那一行、图标按钮、主按钮在手牌那一排的高度里排开（间距按高度定）；手机上主按钮的点击范围不伸出安全区
	var battle_h: float = hand_h - (HitButton.HIT - START_HEIGHT[touch]) / 2 if touch else hand_h
	var content: float = FoeRow.PACK[touch] + ICON_BUTTON[touch] + START_HEIGHT[touch]
	var separation := int(clampf((battle_h - content) / 2, 8, 22))
	battle.add_theme_constant_override("separation", separation)
	# 对手那一行的点击范围（手机上往 110 高扩）：往下伸到图标按钮的点击范围为止，往上伸到卡位为止；
	# 战斗区夹在队列和安全区的下边之间，三行都扩到 110 差一点放不下，就扩到碰上为止
	var stretch := maxf(0, HitButton.HIT - FoeRow.PACK[touch]) if touch else 0.0
	var down_room := maxf(0, separation - maxf(0, HitButton.HIT - ICON_BUTTON[touch]) / 2)
	var up_room := maxf(0, hand_y - (queue_y + row_h) + maxf(0, (battle_h - content - 2 * separation) / 2) - 2)
	foe_row.hit_down = minf(down_room, stretch / 2)
	foe_row.hit_up = minf(up_room, stretch - foe_row.hit_down)
	foe_row.hit_down = minf(down_room, stretch - foe_row.hit_up)
	battle.position = Vector2(x1 - right_w - 6, hand_y)
	battle.size = Vector2(right_w - 10, battle_h)

	# 拖动：大图在商店那一排；手牌区一直到卖出那一条前面的空带；卖出在右下角（底色铺到屏幕边）
	board.preview = Rect2(0, safe.top + MARGIN / 2, size.x, queue_y - safe.top - MARGIN)
	board.hand_zone = Rect2(hand_left, hand_y - 12, x1 - corner - BAND - hand_left, size.y - safe.bottom - hand_y + 12)
	board.band_zones = [Rect2(x0 + corner, hand_y - 12, BAND, board.hand_zone.size.y), Rect2(x1 - corner - BAND, hand_y - 12, BAND, board.hand_zone.size.y)]
	board.sell_rect = Rect2(x1 - corner, hand_y - 12, corner, size.y - safe.bottom - hand_y + 12)
	board.sell_paint = Rect2(x1 - corner, hand_y - 12, size.x - x1 + corner, size.y - hand_y + 12)
	board.gain_origin = size / 2

	# 左下角的牌子：贴着手牌这一排的底
	var plaque_w := corner - (16.0 if touch else 20.0)
	var plaque_h := RunPlaque.height_for()
	plaque.size = Vector2(plaque_w, plaque_h)
	plaque.position = Vector2(x0 + (corner - plaque_w) / 2 + (4.0 if touch else 4.0), hand_y + hand_h - plaque_h)
	if is_node_ready():
		board.sync([], 0)


## 商店的底板：金边（锁定后蓝边），角色和装备之间一道竖的分隔线
func _draw_shop_frame() -> void:
	var rect := Rect2(Vector2.ZERO, shop_frame.size)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.065, 0.16, 0.84)
	box.set_corner_radius_all(8)
	var locked := state.locked
	box.border_color = Color("9fd0ff") if locked else Color(1, 0.851, 0.541, 0.5)
	box.set_border_width_all(2 if locked else 1)
	box.shadow_color = Color(0.47, 0.7, 1, 0.35) if locked else Color(0, 0, 0, 0.55)
	box.shadow_size = 22 if locked else 18
	box.shadow_offset = Vector2.ZERO if locked else Vector2(0, 8)
	shop_frame.draw_style_box(box, rect)
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = Color(0.62, 0.82, 1, 0.25) if locked else Color(1, 0.851, 0.541, 0.14)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(6)
	shop_frame.draw_style_box(inner, rect.grow(-5))
	# 买走的格子：只留虚线框（不写字），到下次刷新
	var card_size := Vector2(CardFace.WIDTH, BoardLayout.card_height(1, false)) * board.shop_scale
	for i in state.shop.size():
		if state.shop[i] == "" and i < board.shop_centers.size():
			var sold := Rect2(board.shop_centers[i] - card_size / 2 - shop_frame.position, card_size)
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(0.04, 0.055, 0.13, 0.35)
			fill.set_corner_radius_all(12)
			shop_frame.draw_style_box(fill, sold)
			DragLayer.dashed_rect(shop_frame, sold.grow(-1), Color(1, 0.851, 0.541, 0.3), 1.5, 12)
	var x := _separator_x - shop_frame.position.x
	var gold := Color(1, 0.851, 0.541, 0.55)
	shop_frame.draw_line(Vector2(x, 24), Vector2(x, rect.size.y - 24), gold, 2)
	var c := Vector2(x, rect.size.y / 2)
	var d := 5.0
	shop_frame.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), Color("ffd98a"))


## 收起后的细栏（样稿 collapsed_*.png）：左边这批牌的简写（点一下就买，角色和装备之间一道分隔），右边经济区排成一行
func _layout_bar(x0: float, x1: float, safe: Dictionary) -> void:
	var touch: bool = global_var.touch
	var left := x0 + (8.0 if touch else 16.0)
	shop_bar.position = Vector2(left, MARGIN + safe.top)
	shop_bar.size = Vector2(x1 - float(GEAR_STRIP[touch]) - left, BAR_HEIGHT[touch])
	var econ_w := EconPanel.bar_width()
	econ.size = Vector2(econ_w, shop_bar.size.y)
	econ.position = Vector2(shop_bar.get_rect().end.x - BAR_PAD - econ_w, shop_bar.position.y)
	var count := minis.size()
	var characters := int(state.economy.shop.character)
	var room := econ.position.x - MINI_GAP - shop_bar.position.x - BAR_PAD - (count - 1) * MINI_GAP - ShopMini.SEPARATOR
	var width := room / count
	var height: float = EconPanel.BAR_BUTTON[touch]
	var x := shop_bar.position.x + BAR_PAD
	for i in count:
		if i == characters:
			_bar_separator_x = x + ShopMini.SEPARATOR / 2 - MINI_GAP / 2
			x += ShopMini.SEPARATOR
		minis[i].position = Vector2(x, shop_bar.position.y + (shop_bar.size.y - height) / 2)
		minis[i].size = Vector2(width, height)
		x += width + MINI_GAP


func _draw_bar() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.065, 0.16, 0.9)
	box.set_corner_radius_all(8)
	var locked := state.locked
	box.border_color = Color("9fd0ff") if locked else Color(1, 0.851, 0.541, 0.5)
	box.set_border_width_all(2 if locked else 1)
	box.shadow_color = Color(0.47, 0.7, 1, 0.35) if locked else Color(0, 0, 0, 0.55)
	box.shadow_size = 22 if locked else 16
	shop_bar.draw_style_box(box, Rect2(Vector2.ZERO, shop_bar.size))
	var x := _bar_separator_x - shop_bar.position.x
	var c := Vector2(x, shop_bar.size.y / 2)
	shop_bar.draw_line(c - Vector2(0, 28), c + Vector2(0, 28), Color(1, 0.851, 0.541, 0.6), 2)
	var d := 4.0
	shop_bar.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), Color("ffd98a"))


# ---------- 搭界面 ----------

## 齿轮下面的收起 / 展开按钮和收起后的细栏（简写按钮；经济区在细栏里时由 econ 自己排）
func _build_bar() -> void:
	fold_button = HitButton.make(load("res://assets/ui/icons/fold_up.png"), GameMenu.GEAR_SIZE)
	fold_button.name = "Fold"
	fold_button.pressed.connect(func(): set_collapsed(not collapsed))
	add_child(fold_button)
	shop_bar.mouse_filter = MOUSE_FILTER_IGNORE
	shop_bar.draw.connect(_draw_bar)
	shop_bar.visible = false
	add_child(shop_bar)
	move_child(shop_bar, econ.get_index())
	for i in state.shop.size():
		var mini := ShopMini.new()
		mini.name = "Mini%d" % i
		mini.visible = false
		mini.pressed.connect(func(): apply(state.buy(i), mini))
		add_child(mini)
		minis.append(mini)


func _build_front_mark() -> void:
	front_mark.mouse_filter = MOUSE_FILTER_IGNORE
	front_mark.add_theme_constant_override("separation", 6)
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/icons/on_engage.png")
	icon.self_modulate = Color("ff7a62")
	icon.custom_minimum_size = Vector2(26, 26)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	front_mark.add_child(icon)
	var label := Label.new()
	label.text = "ui.board.front"
	label.theme_type_variation = &"GroupLabel"
	label.add_theme_color_override("font_color", Color("ffb3a6"))
	label.add_theme_font_size_override("font_size", 20)
	front_mark.add_child(label)
	add_child(front_mark)


## 战斗区：这一回合的对手（整行能点：选了之后是查看对手，没选时打开选对手的那一层，有东西没选完时只能看）；查看对手、特殊事件
## （有事件没处理完时亮，打开事件的弹窗）、整理手牌；选对手 / 开始战斗。
## 手机上图标按钮之间留够空，点击范围各 110 不重叠
func _build_battle() -> void:
	var touch: bool = global_var.touch
	battle.mouse_filter = MOUSE_FILTER_IGNORE
	battle.alignment = BoxContainer.ALIGNMENT_CENTER
	battle.add_theme_constant_override("separation", 22)
	foe_row.room = RIGHT_W[touch] - 10
	foe_row.name = "FoeRow"
	foe_row.pressed.connect(func(): open_view() if run.picked >= 0 else open_pick())
	battle.add_child(foe_row)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24 if touch else 18)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	for icon in ["eye", "compass", "sort"]:
		var button := HitButton.make(load("res://assets/ui/icons/%s.png" % icon), ICON_BUTTON[touch])
		button.name = icon.capitalize()
		row.add_child(button)
		if icon == "sort":
			sort_button = button
			button.pressed.connect(func(): apply(state.sort_hand()))
		elif icon == "eye":
			view_button = button
			button.pressed.connect(open_view)
		else:
			event_button = button
			button.pressed.connect(open_event)
	battle.add_child(row)
	start_button.text = "ui.adventure.pick"
	start_button.theme_type_variation = &"PrimaryButton"
	start_button.custom_minimum_size = Vector2(320 if touch else 290, START_HEIGHT[touch])
	start_button.add_theme_font_size_override("font_size", 34 if touch else 32)
	start_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	start_button.touch_hit = true
	start_button.pressed.connect(_on_start_pressed)
	battle.add_child(start_button)
	add_child(battle)


## 一句很快消失的提示（没有空位）：在屏幕中间偏下
func _toast(text: String) -> void:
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
