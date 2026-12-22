extends "res://tests/page_harness.gd"
## 截图（capture.gd 调用）：特殊事件（cards_events、adv_event_*、adv_elite_*）和额外的天赋（adv_extra_*）。

const CaptureAdventure := preload("res://tests/tools/capture_adventure.gd")

## 摆成样稿的那一局用它的
var _adventure: CaptureAdventure


func _init(test_runner) -> void:
	super(test_runner)
	_adventure = CaptureAdventure.new(test_runner)


## 特殊事件（docs/design/ui.md 6.9）：七张事件卡一览；弹窗里摆出的两张（补给、魔鬼交易）、魔鬼交易的确认；
## 选了之后的内容（补给的五样，生命满了那一样灰着；特训的三样）；复制的点选目标（虎人身上的战旗是那一小块）；熔炼选第二张；
## 变化摆出的三张、选完之后弹窗再打开（还能做 1 次、完成）；收起之后的主按钮和指南针、选对手那一层"先处理事件"；
## 这一局的概况里选过的事件；精英的回合（牌子、对手那一行、选对手那一层、选了之后）；调试控制台的"指定下一个事件"
## 额外的天赋：见 _extra_shots
func run(manager: Node) -> void:
	var sheet := ColorRect.new()
	sheet.color = Color(0.03, 0.04, 0.09)
	sheet.size = Vector2(runner.view.size)
	var probe := RunState.new(RunConfig.for_adventure(1))
	probe.turn = 13
	# 两排（4 + 3），第 13 回合的数
	var ids := EventDB.all().keys()
	var h := (sheet.size.y - 3 * 30) / 2
	var w := h * TalentCard.ASPECT
	for i in ids.size():
		var row := i / 4
		var count := 4 if row == 0 else ids.size() - 4
		var left := (sheet.size.x - count * w - (count - 1) * 30) / 2
		var card := EventCard.make(probe.event_def(ids[i]))
		sheet.add_child(card)
		card.position = Vector2(left + (i % 4) * (w + 30), 30 + row * (h + 30))
		card.size = Vector2(w, h)
	runner.view.add_child(sheet)
	await _frames(4)
	await runner.shot("cards_events")
	sheet.free()
	var run := await _adventure.mockup_run(manager, ["lionheart"], [["tiger_man", "war_banner"], ["soldier", "holy_water"], ["porcupine", ""], ["fairy", ""]])
	var page: Control = manager.current_scene
	var state := run.player
	state.turn = 5
	await _offer_events(page, ["supply", "devil"])
	await runner.shot("adv_event_two")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_event_two")
	page.flow.event_layer.chose.emit(1)
	await _frames(5)
	await runner.shot("adv_event_confirm")
	for dialog in page.find_children("*", "Dialog", true, false):
		dialog.free()
	await _frames(2)
	state.life = 5
	state.max_life = 5
	page.flow.event_layer.chose.emit(0)
	await _frames(5)
	await runner.shot("adv_event_supply")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_event_supply")
	page.flow.event_layer.close()
	await _frames(3)
	await runner.shot("adv_event_folded")
	page.open_pick()
	await _frames(4)
	await runner.shot("adv_pick_event_wait")
	for layer in page.find_children("*", "PickLayer", true, false):
		layer.free()
	await _offer_events(page, ["training", "copy"])
	page.flow.event_layer.chose.emit(0)
	await _frames(5)
	await runner.shot("adv_event_training")
	await _offer_events(page, ["copy", "elite"])
	page.flow.event_layer.chose.emit(0)
	await _frames(3)
	page.flow.event_layer.stepped.emit(0)
	await _frames(3)
	page.board.picker.point(page.board.slots[0].position + Vector2(-60, 20))
	await _frames(4)
	await runner.shot("adv_event_pick")
	page.board.end_pick(false)
	await _offer_events(page, ["smelt", "supply"])
	page.flow.event_layer.chose.emit(0)
	await _frames(3)
	page.flow.event_layer.stepped.emit(0)
	await _frames(3)
	page.board.pick_at(page.board.slots[1].position)
	await _frames(4)
	await runner.shot("adv_event_pick_second")
	page.board.end_pick(false)
	await _offer_events(page, ["change", "supply"])
	page.flow.event_layer.chose.emit(0)
	await _frames(3)
	page.flow.event_layer.close()
	page.flow._do_event_step(0, [[RunState.LINEUP, 3]])
	await _frames(6)
	await runner.shot("adv_event_change_cards")
	page.choose_pending(0)
	await runner.create_timer(0.4).timeout
	await runner.shot("adv_event_change_again")
	page.flow.event_layer.finished.emit()
	await _frames(3)
	page.open_status()
	await _frames(5)
	await runner.shot("adv_event_status")
	for status in page.find_children("*", "RunStatus", true, false):
		status.free()
	page.open_console().open_events()
	await _frames(4)
	await runner.shot("adv_event_debug")
	for chooser in page.find_children("*", "ItemChooser", true, false):
		chooser.free()
	# 精英：这一回合办了精英，牌子上下一回合是"精英"；下一回合只有一个对手
	state.event_log.append({"event": "elite", "turn": 5, "steps": 0, "end": "done"})
	page.refresh()
	await _frames(3)
	await runner.shot("adv_elite_next")
	state.turn = 6
	run.foes = [CaptureAdventure.FOES[1].duplicate()]
	run.foes[0].merge({"tier": "elite", "pack": "", "gold": 0, "elite": "elite", "rating": -3.4}, true)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_elite_build")
	page.open_pick()
	await _frames(4)
	await runner.shot("adv_elite_pick")
	if global_var.touch:
		await runner.safe_shot(page, "adv_safe_elite_pick")
	for layer in page.find_children("*", "PickLayer", true, false):
		layer.free()
	run.pick_opponent(0)
	page.refresh()
	await _frames(4)
	await runner.shot("adv_elite_picked")
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
	await _extra_shots(manager)


## 额外的天赋（不占座的），三种来源各一条：样稿的那一局里第 3 回合选的换成 t132（随机给了另一条），第 5 回合魔鬼交易给一条（现在的事件不给天赋，
## 直接记一条），再用调试入口拿一条（天赋池里的第一条）：牌子上的"+3"（压着右边框）、PC 悬停在"+N"上右边的小牌子、概况里"额外"一行（徽章、说明、来源）
func _extra_shots(manager: Node) -> void:
	var run := await _adventure.mockup_run(manager)
	var page: Control = manager.current_scene
	var state := run.player
	var turn := state.turn
	state.talents = []
	state.turn = 3
	TalentEngine.take(state, "t132", 1)
	state.turn = 5
	if state.talent_pool.counts.get("t010", 0) > 0:
		state.talent_pool.take("t010")
	TalentEngine.take(state, "t010", 1, {"kind": "event", "id": "devil"})
	state.turn = turn
	state.debug_talent(state.talent_pool.counts.keys().filter(func(id): return state.talent_pool.left(id) > 0)[0])
	state.gold = 21
	page.refresh()
	await _frames(4)
	await runner.shot("adv_extra_plaque")
	if not global_var.touch:
		var motion := InputEventMouseMotion.new()
		motion.position = page.plaque._extra.get_center()
		page.plaque._gui_input(motion)
		await _frames(3)
		await runner.shot("adv_extra_tip_pc")
		page.plaque._hover_talent("")
	page.open_status()
	await _frames(4)
	await runner.shot("adv_extra_status")
	Modal.top(runner).free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 截图用：直接摆出这两个事件（换掉待处理的），打开事件的弹窗
func _offer_events(page: Control, pair: Array) -> void:
	if page.flow.event_open():
		page.flow.event_layer.free()
	page.state.pending_events = []
	page.state.offer_events(pair)
	page.refresh()
	page.flow.open_event()
	await _frames(5)
