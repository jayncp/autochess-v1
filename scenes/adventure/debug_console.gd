class_name DebugConsole
extends Modal
## 调试控制台（docs/plans/debug-tools.md 第 4 节）：冒险的备战页面里齿轮菜单的"调试"打开，开发模式（GameSettings.dev_mode）开着才有。
## 对话框的框（右上角叉、点框外关闭），一组一行：左边组名，右边一排按钮。
## - 资源：金币 +10、+50，生命 +1（满了灰着）。点了不关，可以连着点；
## - 回合：赢这一回合、输这一回合（不开战，走平常的结算；有天赋、事件、待选的牌没处理完时灰着）；
## - 牌：拿一张牌（角色、装备、衍生卡，按星级筛、可以拿觉醒版）、拿一张效果牌；
## - 天赋和事件：指定下一次天赋、给一条天赋（算额外的天赋，来源是调试；都按品质筛）、指定下一个事件。
## 牌、天赋和事件点开是选的面板（ItemChooser），选了做那一步。
## 别的点了就关（页面要跟着变）。每一项都是一步正常的操作（RunState、AdventureRun 的 debug_*），记进对局记录（文件头记 debug），
## 页面按结果重新摆。

const WIDTH := {false: 1180.0, true: 1500.0}
const LABEL_W := {false: 180.0, true: 230.0}
const BUTTON_H := {false: 64.0, true: 96.0}
const GOLD := Color("ffd98a")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")

## 冒险的备战页面（build.gd）：做完操作交给它的 apply 重新摆
var page: Control
var run: AdventureRun
var state: RunState:
	get:
		return run.player
var _life: UiButton
var _round_buttons: Array[UiButton] = []


static func open(page_: Control) -> DebugConsole:
	var console := DebugConsole.new()
	console.page = page_
	console.run = page_.run
	console._build()
	page_.add_child(console)
	return console


## 资源那一组：加金币（不关）
func add_gold(amount: int) -> void:
	page.apply(state.debug_gold(amount))
	_show_state()


## 资源那一组：加生命（不超过上限，不关）
func add_life() -> void:
	page.apply(state.debug_life(1))
	_show_state()


## 赢、输这一回合：没选对手时选弱的（精英的回合是精英），不开战，直接结算；页面接着走（进下一回合，或者结算页）
func end_round(win: bool) -> void:
	close()
	page.after_round(run.debug_win() if win else run.debug_lose())


## 拿一张牌：角色、装备、衍生卡，按星级筛，"觉醒版"的开关（只对角色）；点了进手牌（牌库里有就从牌库拿，没有就凭空给），凑够三张照常合成。
## 选的面板打开时控制台已经关了：点了之后做的事只用 target（页面），不碰控制台
func open_cards() -> ItemChooser:
	close()
	var target := page
	return ItemChooser.open(target, func(id: String) -> void: target.apply(target.state.debug_card(id)), "ui.debug.card",
		ItemChooser.cards(), {"filters": ItemChooser.card_filters(), "toggle": "ui.debug.awakened", "columns": 5})


## 拿一张效果牌：每种列一个按钮，点了进手牌
func open_items() -> ItemChooser:
	close()
	var target := page
	return ItemChooser.open(target, func(id: String) -> void: target.apply(target.state.debug_item(id)), "ui.debug.item", ItemChooser.items())


## 指定下一个事件：每个事件一个按钮；下一个事件的回合摆出的两个里有它
func open_events() -> ItemChooser:
	close()
	var target := page
	var pick := func(id: String) -> void:
		if target.apply(target.state.debug_event(id)):
			target.toast(target.tr("ui.event.next") % EventDB.event_name(id))
	return ItemChooser.open(target, pick, "ui.debug.next_event", ItemChooser.events())


## 给一条天赋：全部天赋，按品质筛；已经有了、正摆着、删掉了的灰着。拿到的是额外的天赋（来源是调试），飞到牌子的"+N"，拿到时的效果照做
func open_talents() -> ItemChooser:
	close()
	var target := page
	var player := state
	return ItemChooser.open(target, func(id: String) -> void: target.apply(target.state.debug_talent(id)), "ui.debug.talent",
		ItemChooser.talents(func(id): return player.talent_pool.left(id) > 0), {"filters": ItemChooser.talent_filters(), "columns": 2})


## 指定下一次天赋：同上的面板（已经有了、删掉了的灰着）；下一次摆天赋时第一张是它
func open_next_talent() -> ItemChooser:
	close()
	var target := page
	var player := state
	var pick := func(id: String) -> void:
		if target.apply(target.state.debug_next_talent(id)):
			target.toast(target.tr("ui.debug.next_talent_set") % id)
	return ItemChooser.open(target, pick, "ui.debug.next_talent", ItemChooser.talents(player.can_get_talent),
		{"filters": ItemChooser.talent_filters(), "columns": 2})


func _build() -> void:
	var touch: bool = global_var.touch
	var column := Dialog.frame(self, tr("ui.debug.title"), WIDTH[touch])
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = preload("res://assets/ui/icons/debug.png")
	Dialog.add_close_button(box, close)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 26 if touch else 18)
	column.add_child(rows)
	_life = _button("ui.debug.life", add_life)
	rows.add_child(_group("ui.debug.resources", [_button("ui.debug.gold_10", add_gold.bind(10)), _button("ui.debug.gold_50", add_gold.bind(50)),
		_life]))
	_round_buttons = [_button("ui.debug.win", end_round.bind(true)), _button("ui.debug.lose", end_round.bind(false))]
	rows.add_child(_group("ui.debug.round", _round_buttons))
	rows.add_child(_group("ui.debug.cards", [_button("ui.debug.card", open_cards), _button("ui.debug.item", open_items)]))
	rows.add_child(_group("ui.debug.talents", [_button("ui.debug.next_talent", open_next_talent), _button("ui.debug.talent", open_talents),
		_button("ui.debug.next_event", open_events)]))
	_show_state()


## 一组一行：左边组名，右边一排按钮
func _group(key: String, buttons: Array) -> HBoxContainer:
	var touch: bool = global_var.touch
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24 if touch else 16)
	var label := UiLabel.make(tr(key), SERIF_HEAVY, 28 if touch else 24, GOLD)
	label.custom_minimum_size.x = LABEL_W[touch]
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(label)
	for button in buttons:
		row.add_child(button)
	return row


func _button(key: String, action: Callable) -> UiButton:
	var touch: bool = global_var.touch
	var button := UiButton.new()
	button.name = key.get_slice(".", 2).to_pascal_case()
	button.theme_type_variation = &"SmallButton"
	button.text = key
	button.custom_minimum_size = Vector2(0, BUTTON_H[touch])
	button.add_theme_font_size_override("font_size", 28 if touch else 22)
	button.add_theme_constant_override("h_separation", 10)
	button.touch_hit = true
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(action)
	return button


## 按状态灰掉不能用的：生命满了；有天赋、事件、待选的牌没处理完时不能赢、输这一回合
func _show_state() -> void:
	_life.disabled = state.life >= state.max_life
	for button in _round_buttons:
		button.disabled = run.can_debug_result() != ""


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()
