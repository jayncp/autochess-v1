extends Control
## 冒险（试玩）的备战页面（计划 docs/plans/shop-build-dev.md，交互规则 docs/plans/shop-build-ui.md，样稿 design-workspace/mockups/shop/）：
## 三条横带：上排商店（4 张角色、2 件装备）和右边的经济区，中间我方队列（7 格，按等级解锁），下排手牌和右边的战斗区（回合数、
## 查看对手和冒险事件（占位，灰着）、整理手牌、开始战斗）。齿轮在右上角（统一交互的约定），经济区让开它。
## RunState 是唯一的事实：页面不另存金币、商店、手牌、队列，每个操作调它的方法，按 Outcome 给反馈、按事件重新摆卡（apply）；
## 数和"能不能"都问它的查询。卡牌和拖放在 BuildBoard（cards），手牌的排法沿用闯关布阵的 player_hand。
## 这一局（TrialRun.current）在场景之间共用：开战时战斗盖在这一页上面，回来后双方进入下一回合。
## 布局按画布大小算，都在安全区里面（背景、卖出那一条的底色铺到边）；手机上按钮的点击范围不小于 110。

signal back_to_menu
signal start_battle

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
const TOAST_TIME := 1.2

var run: TrialRun
var state: RunState:
	get:
		return run.player

@onready var board: BuildBoard = $cards
@onready var hand = $hand
var econ := EconPanel.new()
var shop_frame := Control.new()
var battle := VBoxContainer.new()
## 回合数：数字单独放大（"第 6 回合"）
var round_label := Label.new()
var sort_button: HitButton
var start_button := UiButton.new()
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
## 商店每一格的中心（布局给出）、商店那一块的范围、分隔线的 x
var _shop_rect := Rect2()
var _separator_x := 0.0
var _bar_separator_x := 0.0


func _ready() -> void:
	run = TrialRun.current if TrialRun.current else TrialRun.start()
	shop_frame.mouse_filter = MOUSE_FILTER_IGNORE
	shop_frame.draw.connect(_draw_shop_frame)
	add_child(shop_frame)
	move_child(shop_frame, $Shade.get_index() + 1)
	add_child(econ)
	move_child(econ, shop_frame.get_index() + 1)
	econ.buy_level_pressed.connect(func(): apply(state.buy_level(), econ.upgrade))
	econ.refresh_pressed.connect(func(): apply(state.refresh(), econ.refresh_button))
	econ.lock_pressed.connect(func(): apply(state.set_locked(not state.locked), econ.lock_button))
	econ.draw.connect(func(): shop_bar.queue_redraw())
	econ.level_pressed.connect(open_odds)
	_build_front_mark()
	_build_battle()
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


## 齿轮菜单：继续、设置、加 50 金币（试玩用）、返回主菜单（确认一次，这一局丢掉）
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, false, false, [["ui.shop.add_gold", null, add_gold]], "ui.shop.quit")
	menu.back_pressed.connect(_confirm_quit)
	return menu


## 试玩用的调试入口：直接加金币（有了正式的冒险模式就去掉）
func add_gold() -> void:
	state.gold += ADD_GOLD
	refresh()


func _confirm_quit() -> void:
	if await Dialog.confirm(self, tr("ui.shop.quit_title"), tr("ui.shop.quit_text"), "ui.shop.quit").closed:
		back_to_menu.emit()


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


## 按状态重画整页
func refresh(events: Array = []) -> void:
	var open := state.slots()
	for i in slots.size():
		slots[i].locked = i >= open
		var level := state.unlock_level(i)
		slots[i].lock_text = tr("ui.shop.unlock_at") % level if level else ""
	board.sync(events)
	econ.show_state(state)
	shop_frame.queue_redraw()
	for i in minis.size():
		minis[i].visible = collapsed and i < state.shop.size()
		if minis[i].visible:
			minis[i].show_offer(state, i)
	round_label.text = str(state.turn)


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
	if Modal.top(get_tree()) or board.card_being_dragged:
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
	collapsed = on
	fold_button.icon = load("res://assets/ui/icons/%s.png" % ("fold_down" if on else "fold_up"))
	_layout()
	refresh()


## 拖动时战斗区收起来（手牌区一直到卖出那一条）
func set_dragging(on: bool) -> void:
	battle.visible = not on


# ---------- 开战 ----------

func _on_start_pressed() -> void:
	var enemy := run.opponent_lineup()
	var mine := state.lineup()
	global_var.battle_card_list_1 = enemy.map(func(u): return u[0])
	global_var.battle_equip_list_1 = enemy.map(func(u): return u[1])
	global_var.battle_card_list_2 = mine.map(func(u): return u[0])
	global_var.battle_equip_list_2 = mine.map(func(u): return u[1])
	global_var.battle_level = ""
	_in_battle = true
	start_battle.emit()


## 打完回来：双方进入下一回合（输赢只在战斗里显示，没有后果）
func _on_visibility_changed() -> void:
	if not visible:
		return
	_layout()
	if _in_battle:
		_in_battle = false
		apply(run.next_round())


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
	shop_frame.visible = not collapsed
	shop_bar.visible = collapsed
	board.show_shop = not collapsed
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

	# 战斗区
	battle.position = Vector2(x1 - right_w - 6, hand_y)
	battle.size = Vector2(right_w - 10, hand_h)

	# 拖动：大图在商店那一排；手牌区一直到卖出那一条前面的空带；卖出在右下角（底色铺到屏幕边）
	board.preview = Rect2(0, safe.top + MARGIN / 2, size.x, queue_y - safe.top - MARGIN)
	board.hand_zone = Rect2(hand_left, hand_y - 12, x1 - corner - BAND - hand_left, size.y - safe.bottom - hand_y + 12)
	board.band_zones = [Rect2(x0 + corner, hand_y - 12, BAND, board.hand_zone.size.y), Rect2(x1 - corner - BAND, hand_y - 12, BAND, board.hand_zone.size.y)]
	board.sell_rect = Rect2(x1 - corner, hand_y - 12, corner, size.y - safe.bottom - hand_y + 12)
	board.sell_paint = Rect2(x1 - corner, hand_y - 12, size.x - x1 + corner, size.y - hand_y + 12)
	board.gain_origin = size / 2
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


## 战斗区：回合数；查看对手、冒险事件（占位，灰着）、整理手牌；开始战斗。手机上图标按钮之间留够空，点击范围各 110 不重叠
func _build_battle() -> void:
	var touch: bool = global_var.touch
	battle.mouse_filter = MOUSE_FILTER_IGNORE
	battle.alignment = BoxContainer.ALIGNMENT_CENTER
	battle.add_theme_constant_override("separation", 22)
	var round_row := HBoxContainer.new()
	round_row.alignment = BoxContainer.ALIGNMENT_CENTER
	round_row.add_theme_constant_override("separation", 8)
	round_row.mouse_filter = MOUSE_FILTER_IGNORE
	var parts := tr("ui.shop.round").split("%d")
	for i in parts.size():
		if i > 0:
			round_label.add_theme_font_override("font", preload("res://assets/fonts/sans_bold.tres"))
			round_label.add_theme_font_size_override("font_size", 38)
			round_label.add_theme_constant_override("outline_size", 6)
			round_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
			round_row.add_child(round_label)
		if parts[i].strip_edges():
			var label := Label.new()
			label.text = parts[i].strip_edges()
			label.theme_type_variation = &"GroupLabel"
			label.add_theme_font_size_override("font_size", 28)
			label.add_theme_color_override("font_color", Color("ffe7a8"))
			round_row.add_child(label)
	battle.add_child(round_row)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24 if touch else 18)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	for icon in ["eye", "compass", "sort"]:
		var button := HitButton.make(load("res://assets/ui/icons/%s.png" % icon), ICON_BUTTON[touch])
		button.name = icon.capitalize()
		button.disabled = icon != "sort"
		row.add_child(button)
		if icon == "sort":
			sort_button = button
			button.pressed.connect(func(): apply(state.sort_hand()))
	battle.add_child(row)
	start_button.text = "ui.battle.start"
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
