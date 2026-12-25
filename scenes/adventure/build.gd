class_name AdventureBuild
extends Control
## 冒险模式的备战页面（docs/design/ui.md 6.8，
## 样稿 design-workspace/mockups/shop/、mockups/adventure/）：
## 三条横带：上排商店（4 张角色、2 件装备）和右边的经济区，中间我方队列（7 格，按等级解锁），下排左下角的牌子（RunPlaque：回合、生命、
## 天赋的座）、手牌和右边的战斗区（这一回合的对手 FoeRow；查看对手、特殊事件（有事件没处理完时亮，打开事件的弹窗）、整理手牌；
## 选对手 / 开始战斗）。
## 齿轮在右上角（统一交互的约定），下面是收起商店、开发模式开着时的"调试"（打开调试控制台），经济区让开这一竖条。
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
## 重新载入这一页（调试的代打之后：状态整个变了，不演动画）；note 不为空时载入之后提示一句
signal reload(note: String)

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
const SAVE_ICON := preload("res://assets/ui/icons/save.png")
const DEBUG_ICON := preload("res://assets/ui/icons/debug.png")
const PLAY_ICON := preload("res://assets/ui/icons/play.png")
const RETRY_ICON := preload("res://assets/ui/icons/refresh.png")
const REWIND_ICON := preload("res://assets/ui/icons/back.png")
const CROWN := preload("res://assets/ui/adventure/crown.png")
const BROKEN_HEART := preload("res://assets/ui/adventure/life_sealed.png")

## 队列、手牌离两边多远；牌子比卖出那一条窄多少（PC、手机）
const SIDE := {false: 40.0, true: 20.0}
const PLAQUE_INSET := {false: 20.0, true: 16.0}
var run: AdventureRun
var state: RunState:
	get:
		return run.player

@onready var board: BuildBoard = $cards
@onready var hand = $hand
var econ := EconPanel.new()
## 商店的底板和收起后的细栏
var shop_frame := ShopFrame.new()
## 战斗区：这一回合的对手、查看对手、特殊事件、整理手牌，主按钮
var battle := BattleColumn.new()
## 左下角的牌子：回合、生命、天赋的座
var plaque := RunPlaque.new()
## 待选的牌（打开的卡包、天赋给的几张里选 1 张）占着商店的位置
var pending_panel := PendingPanel.new()
## 选天赋、特殊事件的两个弹窗和它们的流程
var flow: TalentEventFlow
var front_mark := UiLabel.front_mark("ui.board.front")
## 收起商店后细栏下面的对方一排（设置"收起商店后显示"是"对手"时）
var foe_strip := FoeStrip.new()
var peek := CardPeek.new()
var fold_button: HitButton
## 收起下面的"调试"（开发模式开着时才有，打开调试控制台）
var debug_button: HitButton
## 按住 Tab 显示的快捷键（PC）
var keys := KeyHints.new()
var slots: Array[CardSlot] = []
## 开战了还没回来
var _in_battle := false
## 战斗页面里点了结束的按钮之后（结算、重来）发生了什么：回到这一页时按它重新摆
var _after_battle: RunState.Outcome


func _ready() -> void:
	run = AdventureRun.current
	flow = TalentEventFlow.new(self)
	shop_frame.setup(run, board, econ)
	for button in [econ.refresh_button, econ.upgrade] + shop_frame.minis:
		Audio.quiet(button)  # 按下去放刷新、升级、买的声音（apply）
	add_child(shop_frame)
	move_child(shop_frame, $Shade.get_index() + 1)
	foe_strip.name = "FoeStrip"
	foe_strip.setup(run, self, peek)
	foe_strip.chose.connect(func(i: int, button: UiButton): apply(run.pick_opponent(i), button))
	add_child(foe_strip)
	move_child(foe_strip, shop_frame.get_index() + 1)
	add_child(econ)
	move_child(econ, foe_strip.get_index() + 1)
	add_child(pending_panel)
	move_child(pending_panel, econ.get_index())
	econ.buy_level_pressed.connect(func(): apply(state.buy_level(), econ.upgrade))
	econ.refresh_pressed.connect(func(): apply(state.refresh(), econ.refresh_button))
	econ.lock_pressed.connect(func(): apply(state.set_locked(not state.locked), econ.lock_button))
	econ.level_pressed.connect(open_odds)
	add_child(front_mark)
	battle.build(RIGHT_W[global_var.touch] - 10)
	battle.foe_row.pressed.connect(func(): open_view() if run.picked >= 0 else open_pick())
	battle.view_button.pressed.connect(open_view)
	battle.event_button.pressed.connect(flow.open_event)
	battle.sort_button.pressed.connect(func(): apply(state.sort_hand()))
	battle.start_button.pressed.connect(_on_start_pressed)
	add_child(battle)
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
	keys.buttons = [[econ.refresh_button, OS.get_keycode_string(KeyHints.KEYS.refresh)], [econ.upgrade, OS.get_keycode_string(KeyHints.KEYS.level)],
		[econ.lock_button, OS.get_keycode_string(KeyHints.KEYS.lock)]]
	add_child(keys)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility_changed)
	_layout()
	refresh()
	_auto_open.call_deferred()


## 齿轮菜单：继续、阵容码（我方场上的，只能导出）、设置、保存并退出（不再确认：存档已经是最近的存档点那一刻的，不另存）。
## 在盖着的设置里改了开发模式、"收起商店后显示"：关掉设置时"调试"跟着出现、消失，页面按新的值重新布局
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.adventure.save_quit", SAVE_ICON)
	menu.add_lineup_code(state.lineup())
	menu.back_pressed.connect(func(): back_to_menu.emit())
	menu.settings_closed.connect(func():
		debug_button.visible = GameSettings.dev_mode
		_layout())
	return menu


## 这一局的概况：挂在左下角的牌子上面（牌子亮着，关掉时恢复）
func open_status() -> RunStatus:
	var status := RunStatus.open(self, run, plaque.get_global_rect())
	plaque.open = true
	status.tree_exited.connect(func():
		if is_instance_valid(plaque):
			plaque.open = false)
	return status


## 调试控制台（开发模式，docs/design/ui.md 6.8；收起下面的"调试"打开）：每一项都是一步记进对局记录的操作，做完按结果重新摆
func open_console() -> DebugConsole:
	return DebugConsole.open(self)


## 代打完了（RunBot.take_over 的结果）：这一局结束了去结算页，否则重新载入这一页；中途没做成的一步（比如场上没有角色、开不了战）
## 载入之后提示一句
func after_bot(out: RunState.Outcome) -> void:
	if run.end:
		run_over.emit()
		return
	reload.emit("" if out.ok() else tr("ui.debug.bot_stopped") % [state.turn, out.reason])


## 不开战就结算了这一回合（调试的赢、输）：这一局结束了去结算页，否则按发生了什么重新摆（赢到的卡包飞进手牌）
func after_round(out: RunState.Outcome) -> void:
	if out.ok() and run.end:
		run_over.emit()
		return
	apply(out)


# ---------- 操作的结果 ----------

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


## 按状态重画整页。待选的牌（打开的卡包、天赋给的）来了而商店收着时自动展开，没选完时收起商店灰着；
## 选天赋、事件的弹窗开着时跟着重画（删除的动画），选完了、办完了关掉；来了天赋、事件时打开在等的那一层（_waiting）
func refresh(events: Array = []) -> void:
	var cards := not state.card_offer().is_empty()
	if shop_frame.collapsed and cards:
		_set_fold(false)
	fold_button.disabled = cards
	_show_pending()
	flow.sync(events)
	if events.any(func(e): return e.type == "offer" and (e.kind == "talent" or e.kind == "event" and e.has("events"))):
		_open_waiting()
	var open := state.slots()
	for i in slots.size():
		slots[i].locked = i >= open
		var level := state.unlock_level(i)
		slots[i].lock_text = tr("ui.shop.unlock_at") % level if level else ""
	board.sync(events)
	board.play_effects(events)
	econ.show_state(state)
	shop_frame.show_state()
	plaque.show_run(run)
	_fly_extras(events)
	battle.foe_row.show_run(run)
	foe_strip.show_run()
	show_buttons()


## 拿到额外的天赋（有来源的）：徽章从给它的天赋的座（不是天赋给的就是屏幕中间）冒出来，飞到牌子的"+N"，落下时"+N"才加上
func _fly_extras(events: Array) -> void:
	var extras: Array = events.filter(func(e): return e.type == "talent" and not e.source.is_empty())
	for k in extras.size():
		var e: Dictionary = extras[k]
		var from_seat: int = run.talent_seats().find(e.source.id) + 1 if e.source.kind == "talent" else 0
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


## 现在在等什么，按先后：talent 有天赋没选、event 有事件没处理完、pick 还没选对手、battle 能开战。
## 主按钮写什么、点了做什么、进这一页时自动打开哪一层都从这里分；以后再加一种待处理的东西只改这里和 BattleColumn.START_TEXT
func _waiting() -> String:
	if state.talent_offer():
		return "talent"
	if state.event_offer():
		return "event"
	return "pick" if run.picked < 0 else "battle"


## 打开在等的那一层（选天赋、事件的弹窗，已经开着就是它）；等的是别的时不打开
func _open_waiting() -> void:
	match _waiting():
		"talent":
			flow.open_talent()
		"event":
			flow.open_event()


## 战斗区的按钮按在等什么重画（选了天赋之后，飞到牌子上的动画播着时就先变）
func show_buttons() -> void:
	battle.show_state(run, _waiting())
	foe_strip.show_buttons()


# ---------- 快捷键（PC，docs/design/ui.md 6.8）----------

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
	if Modal.top(get_tree()) or board.card_being_dragged or board.picker != null:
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
	shop_frame.collapsed = on
	fold_button.icon = load("res://assets/ui/icons/%s.png" % ("fold_down" if on else "fold_up"))
	_layout()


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


## 用手牌里的一张效果牌（细看面板的"打开 / 使用"、双击、拖出手牌那一排）：卡包打开，播打开的动画（逻辑先生效：摆出来的牌由动画带着
## 飞过去；商店的牌和底板跟着暗层淡出，待选的那一块淡入；已经摆着待选的牌时，摆着的那几张淡出，新开的盖在上面；
## 播完牌下面的"已有 N"再淡入）；对着目标用的进入点选目标的状态；别的直接按发生了什么重新摆
func use_item(card) -> void:
	var at := board.place_of(card)
	if at.is_empty() or at[0] != RunState.HAND:
		return
	var id: String = card.card_id
	if ItemDB.item(id).kind == "target":
		board.aim_item(card)
		return
	var from := Rect2(card.global_position - card.face.get_size() / 2, card.face.get_size())
	var out := state.use(at[1])
	if not out.ok():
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
	var out := state.use(at[1], target)
	if not out.ok():
		UiDraw.shake(card)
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
	shop_frame.show_frame()
	for c in cards:
		if is_instance_valid(c):
			c.offer.create_tween().tween_property(c.offer, "modulate:a", 1.0, PackFx.END)


## 选待选的牌里的第 i 张（卡包、天赋给的、事件摆的）：进手牌（从这张牌的位置飞过去），凑够三张接着播合成；
## 给了 to（拖到场上、手牌里）是放到那里（RunState.choose_card 的 to），给了 k 是插到第 k 个卡位前面（RunState.insert）。
## 事件摆的（变化、熔炼）选完了、事件还能接着办时再打开事件的弹窗。返回做成了没有
func choose_pending(i: int, to := [], k := -1) -> bool:
	if i >= board.pending_cards.size():
		return false
	var head := state.card_offer()
	var from_event: bool = head.get("kind", "") == "event" or head.get("kind", "") == "swap" and EventDB.has(head.get("source", ""))
	board.gain_origin = board.pending_cards[i].position
	var done := apply(state.insert([RunState.PENDING, i], k) if k >= 0 else state.choose_card(i, to))
	board.gain_origin = size / 2
	if from_event and state.event_in_progress() and not flow.event_open() and Modal.top(get_tree()) == null:
		flow.open_event()
	return done


## 拖动时战斗区收起来（手牌区一直到卖出那一条）
func set_dragging(on: bool) -> void:
	battle.visible = not on


# ---------- 开战 ----------

## 主按钮：按在等什么打开选天赋的弹窗、事件的弹窗、选对手的一层，或者开始战斗
func _on_start_pressed() -> void:
	match _waiting():
		"talent", "event":
			_open_waiting()
		"pick":
			open_pick()
		"battle":
			_start_battle()


## 开战：双方的阵容和算好的结算交给战斗页面
func _start_battle() -> void:
	var out := run.battle()
	if not out.ok():
		UiDraw.shake(battle.start_button)
		return
	var enemy := run.foe_lineup(run.picked)
	var mine := state.lineup()
	_in_battle = true
	_after_battle = null
	start_battle.emit({"sim": run.fight.sim, "lineups": {1: enemy, 2: mine}, "ending": battle_ending,
		"menu_back": ["ui.adventure.save_quit", SAVE_ICON, func(): back_to_menu.emit()]})


## 战斗结束时战斗页面放什么（battle.gd 的 options.ending，docs/design/ui.md 6.9）。给什么、扣什么都问 AdventureRun.payout：
## - 赢："继续"，原因后面是赢到的卡包和另给的金币（精英是事件的图标：精英的奖励）；
## - 没赢（输了、平了一样）：金色的"调整阵容"（回到开战前）、"重来这回合"（回到选定对手时）和"继续"，"继续"上画扣的生命和给的金币
##   （"♥ −1 金币 +7"）；原因后面是卡包：没赢也给的（弱的）照常，旁边是"+7"的金币；拿不到的（强的、精英）灰掉、划掉；
##   两种重来下面各一句回到哪一刻；次数有限时按钮上面一句这一回合还能重来几次（简单不限，不写），用完了两种重来灰着、
##   那一句换成"这一回合的次数用完了"；
## - 没赢就出局（只剩 1 点生命）："继续"换成红色的"结束这一局"，确认一次；
## - 最后一个回合（首领）没赢：结果上面一个王冠，两种重来、"再战"（生命大于 1 时；同样画扣的生命和给的金币，次数回满、回到选定对手时）
##   和"结束这一局"（止步，不扣生命），结束这一局确认一次。
## 点了之后结算（settle）、重来（rewind、retry）或再战（rematch），回到这一页再按发生了什么重新摆
func battle_ending(_winner: int) -> Dictionary:
	var result: String = run.fight.result
	var foe: Dictionary = run.foes[run.fight.foe]
	var kind := AdventureRun.foe_kind(foe)
	var reward: String = foe.elite if kind == "elite" else foe.pack
	var art: Texture2D = FoeRow.reward_texture(foe) if kind == "elite" else null
	var won := run.payout(foe, "win")
	if result == "win":
		return {"reward": reward, "reward_art": art, "reward_gold": won.gold,
			"buttons": [{"text": "ui.adventure.continue", "icon": PLAY_ICON, "style": "primary", "on_press": _settle}]}
	var pay := run.payout(foe, result)
	var left := run.retries_left()
	var buttons := [{"text": "ui.adventure.rewind", "icon": REWIND_ICON, "style": "primary", "note": tr("ui.adventure.rewind_note"),
		"on_press": _rewind, "disabled": left == 0, "hinted": true}, {"text": "ui.adventure.retry", "icon": RETRY_ICON, "style": "plain",
		"note": tr("ui.adventure.retry_note"), "on_press": _retry, "disabled": left == 0, "hinted": true}]
	var ending := {"buttons": buttons}
	if left >= 0:
		ending.hint = tr("ui.adventure.retries_out") if left == 0 else tr("ui.adventure.retries_left") % left
	if reward != "":
		ending.reward = reward
		ending.reward_art = art
		if pay.pack == "":
			ending.reward_gold = won.gold
			ending.reward_lost = true
	if kind == "boss":
		ending.mark = "round_final"
		if run.can_rematch() == "":
			var again := run.payout(foe, result, true)
			buttons.append({"text": "ui.adventure.rematch", "style": "plain", "life": -again.life, "gold": again.comp, "on_press": _rematch})
		buttons.append({"text": "ui.adventure.end", "icon": CROWN, "style": "danger", "on_press": _settle,
			"confirm": {"title": "ui.adventure.end_title", "ok": "ui.adventure.end", "emblem": CROWN}})
	elif pay.end == "out":
		buttons.append({"text": "ui.adventure.end", "icon": BROKEN_HEART, "style": "danger", "on_press": _settle,
			"confirm": {"title": "ui.adventure.end_title", "ok": "ui.adventure.end", "emblem": BROKEN_HEART}})
	else:
		buttons.append({"text": "ui.adventure.continue", "style": "plain", "life": -pay.life, "gold": pay.comp, "on_press": _settle})
	return ending


func _settle() -> void:
	_after_battle = run.settle()


func _retry() -> void:
	_after_battle = run.retry()


func _rewind() -> void:
	_after_battle = run.rewind()


func _rematch() -> void:
	_after_battle = run.rematch()


## 进这一页（读档回来）、打完回来时天赋还没选、事件没处理完：自动打开在等的那一层（点选目标时不打开事件的）
func _auto_open() -> void:
	if Modal.top(get_tree()) != null or _waiting() == "event" and board.picker != null:
		return
	_open_waiting()


# ---------- 选对手、打完回来 ----------

## 选对手：盖在这一页上的整屏的一层；点"选这个"就是选定，回到这一页
func open_pick() -> PickLayer:
	var layer := PickLayer.open(self, run, peek)
	layer.chose.connect(func(i: int):
		layer.close()
		apply(run.pick_opponent(i), battle.start_button))
	return layer


## 查看对手（选定之后）：同一层只有选定的那一排
func open_view() -> PickLayer:
	return PickLayer.open(self, run, peek, true) if run.picked >= 0 else null


## 打完回来（战斗页面里点了继续、两种重来、再战、结束这一局）：这一局结束了去结算页；重来、再战是整个状态换了，卡牌节点重新生成；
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
	elif out.events and out.events[0].type in ["retry", "rewind", "rematch"]:
		board.reset()
		board.sync([], 0)
		_play_sounds(out.events)
		refresh()
	else:
		apply(out)
	_auto_open()


# ---------- 布局 ----------

## 三条横带（样稿 shop.js 的 renderShopPage）：商店和经济区同高；队列和手牌在剩下的高度里，队列最大 1 倍，
## 多出来的给手牌（最大 1 倍），再多的上下分成三份。都在安全区里面。
## 商店收着、设置里"收起商店后显示"是"对手"时细栏下面多一排对方（FoeStrip，紧凑卡的高），三排同一个缩放、列对齐，多的高度分成四份
func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var x0: float = safe.left
	var x1: float = size.x - safe.right
	var bottom: float = size.y - maxf(MARGIN, safe.bottom)
	var side: float = SIDE[touch]
	var right_w: float = RIGHT_W[touch]

	# 齿轮下面是收起 / 展开商店，再下面是调试
	var gear_top: float = HitButton.top_inset() + safe.top
	fold_button.position = Vector2(x1 - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE, gear_top + GameMenu.GEAR_SIZE + FOLD_GAP[touch])
	fold_button.size = Vector2.ONE * GameMenu.GEAR_SIZE
	debug_button.position = fold_button.position + Vector2(0, GameMenu.GEAR_SIZE + FOLD_GAP[touch])
	debug_button.size = fold_button.size
	var collapsed := shop_frame.collapsed
	shop_frame.show_frame()
	board.show_shop = not collapsed and state.card_offer().is_empty()
	econ.bar = collapsed
	if collapsed:
		shop_frame.layout_bar(x0, x1 - float(GEAR_STRIP[touch]), MARGIN + safe.top, touch)

	# 商店和经济区
	shop_frame.layout(x0, Rect2(x1 - float(GEAR_STRIP[touch]) - right_w + 10, MARGIN + safe.top, right_w - 10, 0), touch)
	pending_panel.position = shop_frame.shop_rect.position
	pending_panel.size = shop_frame.shop_rect.size

	# 队列和手牌（收起时队列让开齿轮那一竖条）
	var queue_top := (shop_frame.bar.get_rect().end.y if collapsed else shop_frame.shop_rect.end.y) + GAP_ROW
	var room_y := bottom - queue_top - GAP_AH
	var queue_right: float = x1 - GEAR_STRIP[touch] if collapsed else x1 - side
	var full := BoardLayout.card_height(1, false)
	var foe_on := collapsed and GameSettings.collapsed_view == "foe"
	var max_scale := (room_y - FoeStrip.TOP_ROOM - GAP_ROW) / (2 * full + FoeStrip.CARD_HEIGHT) if foe_on else room_y / 2 / full
	var columns := BoardLayout.columns(x0 + side, queue_right, minf(1.0, max_scale))
	var row_h := BoardLayout.card_height(columns.scale, false)
	var foe_h: float = FoeStrip.CARD_HEIGHT * columns.scale
	var foe_room := FoeStrip.TOP_ROOM + foe_h + GAP_ROW if foe_on else 0.0
	var hand_scale: float = columns.scale if foe_on else minf(1.0, (room_y - row_h) / full)
	var hand_h := BoardLayout.card_height(hand_scale, false)
	var extra := bottom - (queue_top + foe_room + row_h + GAP_AH + hand_h)
	var share := extra / (4 if foe_on else 3)
	var foe_y := queue_top + FoeStrip.TOP_ROOM + share
	var queue_y := queue_top + foe_room + share * (2 if foe_on else 1)
	var hand_y := queue_y + row_h + GAP_AH + share
	foe_strip.visible = foe_on
	foe_strip.layout(columns, foe_y, foe_h)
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

	# 战斗区：对手那一行、图标按钮、主按钮在手牌那一排的高度里排开
	battle.layout(Vector2(x1 - right_w - 6, hand_y), right_w - 10, hand_h, hand_y - (queue_y + row_h), touch)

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
	var plaque_h := RunPlaque.height_for()
	plaque.size = Vector2(plaque_w, plaque_h)
	plaque.position = Vector2(x0 + (corner - plaque_w) / 2 + 4.0, hand_y + hand_h - plaque_h)
	if is_node_ready():
		board.sync([], 0)


# ---------- 搭界面 ----------

## 齿轮下面的收起 / 展开按钮、开发模式的调试和收起后的细栏（简写按钮；经济区在细栏里时由 econ 自己排）
func _build_bar() -> void:
	fold_button = HitButton.make(load("res://assets/ui/icons/fold_up.png"), GameMenu.GEAR_SIZE)
	fold_button.name = "Fold"
	fold_button.pressed.connect(func(): set_collapsed(not shop_frame.collapsed))
	add_child(fold_button)
	debug_button = HitButton.make(DEBUG_ICON, GameMenu.GEAR_SIZE)
	debug_button.name = "Debug"
	debug_button.visible = GameSettings.dev_mode
	debug_button.pressed.connect(open_console)
	add_child(debug_button)
	add_child(shop_frame.bar)
	move_child(shop_frame.bar, econ.get_index())
	for i in shop_frame.minis.size():
		var mini := shop_frame.minis[i]
		mini.pressed.connect(func(): apply(state.buy(i), mini))
		add_child(mini)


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
