class_name DebugConsole
extends Modal
## 调试控制台（docs/plans/debug-tools.md 第 4 节）：冒险的备战页面右上角收起商店下面的"调试"打开，开发模式（GameSettings.dev_mode）开着才有。
## 对话框的框（右上角叉、点框外关闭），一组一行：左边组名，右边一排按钮。
## - 资源：金币 +10、+50，生命 +1（满了灰着）。点了不关，可以连着点；
## - 回合：赢这一回合、输这一回合（不开战，走平常的结算；有天赋、事件、待选的牌没处理完时灰着）；
## - 代打：代打这一回合、代打到第 N 回合（N 用加减号选，默认是后面第一个天赋或事件的回合）：机器人（RunBot.take_over，一直选弱的）
##   打到第 N 回合刚开始，天赋、事件自己处理，输了继续；做完重新载入备战页面（不演动画），中途这一局结束了进结算页；
## - 牌：拿一张牌（角色、装备、衍生卡，按星级筛、可以拿觉醒版）、拿一张效果牌；
## - 天赋和事件：指定下一次天赋、给一条天赋（算额外的天赋，来源是调试；都按品质筛）、指定下一个事件。
## 牌、天赋和事件点开是选的面板（ItemChooser），选了做那一步。
## 别的点了就关（页面要跟着变）。每一项都是一步正常的操作（RunState、AdventureRun 的 debug_*），记进对局记录（文件头记 debug），
## 页面按结果重新摆。

const WIDTH := {false: 1180.0, true: 1500.0}
const LABEL_W := {false: 180.0, true: 230.0}
const BUTTON_H := {false: 64.0, true: 96.0}

## 组之间的空、加减号的宽、一组里的空、组名和按钮的字号（PC、手机）
const ROWS_GAP := {false: 18, true: 26}
const SMALL_W := {false: 64, true: 96}
const ROW_GAP := {false: 16, true: 24}
const LABEL_FONT := {false: 24, true: 28}
const BUTTON_FONT := {false: 22, true: 28}

## 冒险的备战页面：做完操作交给它的 apply 重新摆
var page: AdventureBuild
var run: AdventureRun
var state: RunState:
	get:
		return run.player
var _life: UiButton
var _round_buttons: Array[UiButton] = []
## 代打到第几回合
var target := 0
var _bot_to: UiButton
var _less: UiButton
var _more: UiButton


static func open(page_: AdventureBuild) -> DebugConsole:
	var console := DebugConsole.new()
	console.close_on_outside = true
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


## 代打到第 turn 回合的开始；这一回合是现在的下一回合
func bot_to(turn: int) -> void:
	close()
	page.after_bot(RunBot.new(state).take_over(run, turn))


## 代打到第几回合：加减（在这一回合后面、不超过最后一个回合）
func set_target(turn: int) -> void:
	target = clampi(turn, state.turn + 1, run.rounds())
	_show_state()


## 默认代打到哪：后面第一个天赋或事件的回合，没有就是下一个回合
func default_target() -> int:
	for r in range(state.turn + 1, run.rounds() + 1):
		if run.round_mark(r) in ["talent", "event", "elite"]:
			return r
	return mini(state.turn + 1, run.rounds())


## 拿一张牌：角色、装备、衍生卡，按星级筛，按卡名搜（不管筛选），"觉醒版"的开关（只对角色）；点了进手牌（牌库里有就从牌库拿，没有就凭空给），凑够三张照常合成。
## 选的面板打开时控制台已经关了：点了之后做的事只用 build（页面），不碰控制台
func open_cards() -> ItemChooser:
	close()
	var build := page
	return ItemChooser.open(build, func(id: String) -> void: build.apply(build.state.debug_card(id)), "ui.debug.card",
		cards(), {"filters": card_filters(), "toggle": "ui.debug.awakened", "search": "ui.debug.search_card", "columns": 5})


## 拿一张效果牌：每种列一个按钮，点了进手牌
func open_items() -> ItemChooser:
	close()
	var build := page
	return ItemChooser.open(build, func(id: String) -> void: build.apply(build.state.debug_item(id)), "ui.debug.item", items())


## 指定下一个事件：每个事件一个按钮；下一个事件的回合摆出的两个里有它
func open_events() -> ItemChooser:
	close()
	var build := page
	var pick := func(id: String) -> void:
		if build.apply(build.state.debug_event(id)):
			build.toast(build.tr("ui.event.next") % EventDB.event_name(id))
	return ItemChooser.open(build, pick, "ui.debug.next_event", events())


## 给一条天赋：全部天赋，按品质筛、按编号和说明搜；已经有了、正摆着、删掉了的灰着。拿到的是额外的天赋（来源是调试），飞到牌子的"+N"，拿到时的效果照做
func open_talents() -> ItemChooser:
	close()
	var build := page
	var player := state
	return ItemChooser.open(build, func(id: String) -> void: build.apply(build.state.debug_talent(id)), "ui.debug.talent",
		talents(func(id): return player.talent_pool.left(id) > 0), {"filters": talent_filters(), "search": "ui.debug.search_talent",
		"columns": 2})


## 指定下一次天赋：同上的面板（已经有了、删掉了的灰着）；下一次摆天赋时第一张是它
func open_next_talent() -> ItemChooser:
	close()
	var build := page
	var player := state
	var pick := func(id: String) -> void:
		if build.apply(build.state.debug_next_talent(id)):
			build.toast(build.tr("ui.debug.next_talent_set") % id)
	return ItemChooser.open(build, pick, "ui.debug.next_talent", talents(player.can_get_talent),
		{"filters": talent_filters(), "search": "ui.debug.search_talent", "columns": 2})


func _build() -> void:
	var touch: bool = global_var.touch
	var column := Dialog.frame(self, tr("ui.debug.title"), WIDTH[touch])
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = preload("res://assets/ui/icons/debug.png")
	Dialog.add_close_button(box, close)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", ROWS_GAP[touch])
	column.add_child(rows)
	_life = _button("ui.debug.life", add_life)
	rows.add_child(_group("ui.debug.resources", [_button("ui.debug.gold_10", add_gold.bind(10)), _button("ui.debug.gold_50", add_gold.bind(50)),
		_life]))
	_round_buttons = [_button("ui.debug.win", end_round.bind(true)), _button("ui.debug.lose", end_round.bind(false))]
	rows.add_child(_group("ui.debug.round", _round_buttons))
	target = default_target()
	_less = _button("ui.debug.less", func(): set_target(target - 1))
	_less.name = "Less"
	_more = _button("ui.debug.more", func(): set_target(target + 1))
	_more.name = "More"
	_bot_to = _button("ui.debug.bot_to", func(): bot_to(target))
	for small in [_less, _more]:
		small.custom_minimum_size.x = SMALL_W[global_var.touch]
	rows.add_child(_group("ui.debug.bot", [_button("ui.debug.bot_round", func(): bot_to(state.turn + 1)), _less, _bot_to, _more]))
	rows.add_child(_group("ui.debug.cards", [_button("ui.debug.card", open_cards), _button("ui.debug.item", open_items)]))
	rows.add_child(_group("ui.debug.talents", [_button("ui.debug.next_talent", open_next_talent), _button("ui.debug.talent", open_talents),
		_button("ui.debug.next_event", open_events)]))
	_show_state()


## 一组一行：左边组名，右边一排按钮
func _group(key: String, buttons: Array) -> HBoxContainer:
	var touch: bool = global_var.touch
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ROW_GAP[touch])
	var label := UiLabel.make(tr(key), UiStyle.SERIF_HEAVY, LABEL_FONT[touch], UiStyle.GOLD)
	label.custom_minimum_size.x = LABEL_W[touch]
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(label)
	for button in buttons:
		row.add_child(button)
	return row


func _button(key: String, action: Callable) -> UiButton:
	var touch: bool = global_var.touch
	var button := UiButton.make(key, &"SmallButton", Vector2(0, BUTTON_H[touch]), BUTTON_FONT[touch])
	button.name = key.get_slice(".", 2).to_pascal_case()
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
	if _bot_to:
		_bot_to.text = tr("ui.debug.bot_to") % target
		_bot_to.disabled = target <= state.turn
		_less.disabled = target <= state.turn + 1
		_more.disabled = target >= run.rounds()


# ---------- 选的面板的条目和筛选（ItemChooser 的 entries、filters）----------

## 效果牌：每种一项
static func items() -> Array:
	return ItemDB.all().keys().map(func(id): return {"id": id, "text": ItemDB.item_name(id)})


## 事件：每个一项
static func events() -> Array:
	return EventDB.all().keys().map(func(id): return {"id": id, "text": EventDB.event_name(id)})


## 卡牌：角色、装备、衍生卡，按星级（同一星级按卡牌的先后），角色带觉醒版
static func cards() -> Array:
	var found := []
	for star in range(1, 6):
		for id in CardDB.all().keys() + CardDB.all_derived().keys():
			var card := CardDB.card(id)
			if card.star != star:
				continue
			var kind: String = "derived" if CardDB.is_derived(id) else card.type
			var entry := {"id": id, "text": _card_text(id), "tags": {"kind": kind, "star": star}, "search": CardDB.card_name(id)}
			if kind == "character" and CardDB.awakened_id(id) != "":
				entry.alt = {"id": CardDB.awakened_id(id), "text": _card_text(CardDB.awakened_id(id))}
			found.append(entry)
	return found


## 卡牌的筛选：类型（角色、装备、衍生卡）、星级
static func card_filters() -> Array:
	var stars := [["", {"text": UiLabel.translate("ui.debug.all")}]]
	for star in range(1, 6):
		stars.append([star, {"stars": star}])
	return [
		{"key": "kind", "values": [["character", {"text": UiLabel.translate("ui.debug.kind_character")}],
			["equipment", {"text": UiLabel.translate("ui.debug.kind_equipment")}],
			["derived", {"text": UiLabel.translate("ui.debug.kind_derived")}]]},
		{"key": "star", "values": stars},
	]


## 天赋：全部（按 id），按钮上是图标、id 和说明；can_take(id) 为假的灰着
static func talents(can_take: Callable) -> Array:
	var ids := TalentDB.solo().keys()
	ids.sort()
	return ids.map(func(id): return {"id": id, "text": "%s  %s" % [id, TalentDB.desc(id)], "icon": TalentBadge.texture(id),
		"tags": {"quality": int(TalentDB.talent(id).quality)}, "disabled": not can_take.call(id)})


## 天赋的筛选：品质（银、金、彩）
static func talent_filters() -> Array:
	var values := [["", {"text": UiLabel.translate("ui.debug.all")}]]
	for quality in [1, 2, 3]:
		values.append([quality, {"text": UiLabel.translate("ui.debug.quality_%d" % quality)}])
	return [{"key": "quality", "values": values}]


static func _card_text(id: String) -> String:
	return "%s %d★" % [CardDB.card_name(id), CardDB.card(id).star]
