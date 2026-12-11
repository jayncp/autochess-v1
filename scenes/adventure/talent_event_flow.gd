class_name TalentEventFlow
extends RefCounted
## 备战页面上选天赋、特殊事件的流程（docs/plans/talent-popup.md 第 4 节、events.md 第 6 节）：两个可以收起的弹窗（TalentLayer、EventLayer）
## 开着没有，跟着状态重画、选完了办完了关掉；选、删、办一步（对着牌做的先点选目标）、放弃或完成都交给 RunState，结果交给页面的 apply 重新摆。
## 先处理哪一个、什么时候自动打开由页面定（AdventureBuild._waiting）。

var page: AdventureBuild
var state: RunState:
	get:
		return page.state
var board: BuildBoard:
	get:
		return page.board
## 选天赋的弹窗（开着时；收起了是 null 或已经关掉的）
var talent_layer: TalentLayer
## 特殊事件的弹窗（同上）
var event_layer: EventLayer


func _init(page_: AdventureBuild) -> void:
	page = page_


## 弹窗开着时跟着状态重画（删除的动画），选完了、办完了关掉
func sync(events: Array) -> void:
	if talent_open():
		if state.talent_offer().is_empty():
			talent_layer.close()
		else:
			talent_layer.show_state(state, events)
	if event_open():
		if state.event_offer().is_empty():
			event_layer.close()
		else:
			event_layer.show_state(state)


## 选天赋的弹窗（已经开着就是它）：点一张就是选它，叉是删掉；收起就是关掉这一层。没有天赋要选时是 null
func open_talent() -> TalentLayer:
	if talent_open():
		return talent_layer
	if state.talent_offer().is_empty():
		return null
	talent_layer = TalentLayer.open(page, state, page.battle.start_button, page.open_menu)
	talent_layer.chose.connect(_choose_talent)
	talent_layer.discarded.connect(func(i: int): page.apply(state.discard_talent(i)))
	return talent_layer


## 选第 i 个位置的天赋：逻辑立刻生效、主按钮跟着变；那张飞到左下角牌子上这一次的座，弹窗退掉，播完再按发生了什么重新摆
## （天赋给的牌飞进手牌、金币变了）
func _choose_talent(i: int) -> void:
	var stage := int(state.talent_offer().get("stage", 0))
	var out := state.choose_talent(i)
	if not out.ok():
		page.apply(out)
		return
	page.show_buttons()
	talent_layer.play_chosen(i, page.plaque.seat_rect(stage), page.apply.bind(out))


func talent_open() -> bool:
	return _is_open(talent_layer)


## 事件的弹窗（已经开着就是它）：还没选时点一张就是选它（魔鬼交易、精英先确认一次），选了之后点选项办一步（对着牌做的先选目标），
## 右上角放弃（确认一次）或完成；收起就是关掉这一层。没有事件时是 null
func open_event() -> EventLayer:
	if event_open():
		return event_layer
	if state.event_offer().is_empty():
		return null
	event_layer = EventLayer.open(page, state, page.battle.start_button, page.open_menu)
	event_layer.chose.connect(_choose_event)
	event_layer.stepped.connect(_event_step)
	event_layer.finished.connect(_finish_event)
	return event_layer


func event_open() -> bool:
	return _is_open(event_layer)


## 选摆出来的第 i 个事件：主动选的风险（选了就成交：魔鬼交易、精英）先确认一次，红色的确定
func _choose_event(i: int) -> void:
	var id: String = state.event_offer().offer[i]
	var def := state.event_def(id)
	if EventCard.is_risky(def):
		var text := "\n".join(EventCard.lines(def).map(func(line): return line[0]))
		var ok: bool = await Dialog.confirm(page, "%s：%s" % [EventDB.event_name(id), tr("ui.event.deal_title")], text, "ui.dialog.confirm", true,
			EventCard.icon(id)).closed
		if not ok:
			return
	page.apply(state.choose_event(i))


## 办选了的事件的第 option 个选项：不对着牌做的直接办；对着牌做的收起弹窗、进入点选目标的状态（熔炼选两张）
func _event_step(option: int) -> void:
	var opt: Dictionary = state.event_options()[option]
	if not opt.has("act"):
		page.apply(state.event_step(option), event_layer.options[option] if event_open() else null)
		return
	event_layer.close()
	_pick_event_target(option, [])


## 点选事件的目标（能选的写"选这张"）：已经选了 chosen（青色的框包着）；够了（熔炼两张，别的一张）就办。再点已选的那张是不要它、重新选第一张；
## 取消（提示上的叉、空白处、右键、Esc）是整个不办：回到事件的弹窗，选了的清掉，状态没动过（选够了才办这一步、付钱）
func _pick_event_target(option: int, chosen: Array) -> void:
	var id: String = state.event_offer().event
	var zones := board.chosen_zones(chosen) + board.zones_for(state.event_targets(option, chosen), "ui.pick.choose")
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
	board.start_pick(zones, TargetLayer.texture_icon(EventCard.icon(id)), "ui.pick.second" if chosen else "ui.pick.target", on_pick, open_event)


## 对着选好的目标办一步：复制出来的牌从目标那里飞进手牌（同 use_target）
func _do_event_step(option: int, targets: Array) -> void:
	var node = board.card_at(targets[0].slice(0, 2))
	board.gain_origin = node.position if node else page.size / 2
	var out := state.event_step(option, targets)
	board.gain_origin = page.size / 2
	if not page.apply(out):
		open_event()


## 放弃（一步都没办，确认一次：这一次就没了）或完成（办过一步之后）
func _finish_event() -> void:
	if state.event_offer().get("steps", 0) == 0:
		var ok: bool = await Dialog.confirm(page, tr("ui.event.skip_title"), tr("ui.event.skip_text"), "ui.event.skip", true).closed
		if not ok:
			return
	page.apply(state.skip_event())


## 弹窗开着（不是 null、没有在关；可能已经释放了，所以参数不标类型）
func _is_open(layer) -> bool:
	return is_instance_valid(layer) and not layer.is_queued_for_deletion()
