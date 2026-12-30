class_name AdventureBuild
extends BuildPage
## 冒险模式的备战页面（docs/design/ui.md 6.8，样稿 design-workspace/mockups/shop/、mockups/adventure/）：三条横带、商店、拖放这些在 BuildPage，
## 这里是冒险自己的：左下角的牌子（回合、生命、天赋的座，点开这一局的概况），右下的战斗区（这一回合的对手 FoeRow；查看对手、
## 特殊事件（有事件没处理完时亮，打开事件的弹窗）、整理手牌；选对手 / 开始战斗），收起商店后的对方一排 FoeStrip，
## 收起下面的"调试"（开发模式开着时，打开调试控制台）。
## 状态是唯一的事实：备战那一半问 RunState，一局的流程问 AdventureRun；页面不另存金币、商店、手牌、队列、对手，每个操作调它们的方法，
## 按 Outcome 给反馈、按事件重新摆卡（apply）；数和"能不能"都问它们的查询。存不存档是 AdventureRun 的事。
## 这一局（AdventureRun.current）在场景之间共用：开战时战斗盖在这一页上面，打完回来。

## 这一局结束了（出局、止步、通关）：去结算页
signal run_over
## 重新载入这一页（调试的代打之后：状态整个变了，不演动画）；note 不为空时载入之后提示一句
signal reload(note: String)

const SAVE_ICON := preload("res://assets/ui/icons/save.png")
const DEBUG_ICON := preload("res://assets/ui/icons/debug.png")
const PLAY_ICON := preload("res://assets/ui/icons/play.png")
const RETRY_ICON := preload("res://assets/ui/icons/refresh.png")
const REWIND_ICON := preload("res://assets/ui/icons/back.png")
const CROWN := preload("res://assets/ui/adventure/crown.png")
const BROKEN_HEART := preload("res://assets/ui/adventure/life_sealed.png")

var run: AdventureRun
## 战斗区：这一回合的对手、查看对手、特殊事件、整理手牌，主按钮
var battle := BattleColumn.new()
## 选天赋、特殊事件的两个弹窗和它们的流程
var flow: TalentEventFlow
## 收起商店后的对方一排（设置"收起商店后显示"是"完整对手""商店和对手"时）
var foe_strip := FoeStrip.new()
## 收起下面的"调试"（开发模式开着时才有，打开调试控制台）
var debug_button: HitButton
## 开战了还没回来
var _in_battle := false
## 战斗页面里点了结束的按钮之后（结算、重来）发生了什么：回到这一页时按它重新摆
var _after_battle: RunState.Outcome


func _init() -> void:
	plaque = RunPlaque.new()
	side = battle
	strip = foe_strip


func _get_state() -> RunState:
	return run.player


func _perform(op: String, args: Array) -> RunState.Outcome:
	return state.callv(op, args)


func _ready() -> void:
	run = AdventureRun.current
	flow = TalentEventFlow.new(self)
	foe_strip.name = "FoeStrip"
	foe_strip.setup(run, self, peek)
	foe_strip.chose.connect(func(i: int, button: UiButton): apply(run.pick_opponent(i), button))
	battle.build(RIGHT_W[global_var.touch] - 10)
	battle.foe_row.pressed.connect(func(): open_view() if run.picked >= 0 else open_pick())
	battle.view_button.pressed.connect(open_view)
	battle.event_button.pressed.connect(flow.open_event)
	battle.sort_button.pressed.connect(func(): act("sort_hand"))
	battle.start_button.pressed.connect(_on_start_pressed)
	plaque.pressed.connect(open_status)
	_build()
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

## 按状态重画整页。选天赋、事件的弹窗开着时跟着重画（删除的动画），选完了、办完了关掉；来了天赋、事件时打开在等的那一层（_waiting）
func refresh(events: Array = []) -> void:
	_show_offers()
	flow.sync(events)
	if events.any(func(e): return e.type == "offer" and (e.kind == "talent" or e.kind == "event" and e.has("events"))):
		_open_waiting()
	_show_board(events)
	plaque.show_info(_plaque_info())
	_fly_extras(events)
	battle.foe_row.show_run(run)
	foe_strip.show_run()
	show_buttons()


## 左下角的牌子要的数（RunPlaque.info）
func _plaque_info() -> Dictionary:
	var turn := state.turn
	return {"turn": turn, "rounds": run.rounds(), "life": state.life, "hearts": RunLook.hearts_of(run),
		"marks": range(turn, mini(turn + RunPlaque.AHEAD, run.rounds() + 1)).map(func(r): return [run.round_mark(r), run.is_finale(r)]),
		"talent_rounds": run.talent_rounds(), "seats": run.talent_seats(), "extras": run.extra_talents().map(func(e): return e.id)}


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


## 选待选的牌：事件摆的（变化、熔炼）选完了、事件还能接着办时再打开事件的弹窗
func choose_pending(i: int, to := [], k := -1) -> bool:
	var head := state.card_offer()
	var from_event: bool = head.get("kind", "") == "event" or head.get("kind", "") == "swap" and EventDB.has(head.get("source", ""))
	var done := super(i, to, k)
	if from_event and state.event_in_progress() and not flow.event_open() and Modal.top(get_tree()) == null:
		flow.open_event()
	return done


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


func _layout() -> void:
	super()
	# 收起下面是调试
	debug_button.position = fold_button.position + Vector2(0, GameMenu.GEAR_SIZE + FOLD_GAP[global_var.touch])
	debug_button.size = fold_button.size


func _build_bar() -> void:
	super()
	debug_button = HitButton.make(DEBUG_ICON, GameMenu.GEAR_SIZE)
	debug_button.name = "Debug"
	debug_button.visible = GameSettings.dev_mode
	debug_button.pressed.connect(open_console)
	add_child(debug_button)
