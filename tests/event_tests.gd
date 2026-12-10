extends "res://tests/run_record_tests.gd"
## 特殊事件的测试（docs/plans/events.md 第 7 节）：数据的写法和随回合的梯度；摆出、选定、办一步、放弃或停下；没处理完时只挡选对手，
## 和待选的天赋、待选的牌各管各的；每个事件的每个选项；办过的不再出、放弃的可以再出、只剩 1 点生命时不出魔鬼交易；
## 事件用自己的随机数；存档点（选定、办完各存一次，办到一半不存）、魔鬼交易之后退出重进生命没回来、对局记录重演对得上。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。


func run() -> Array[String]:
	records_dir = TestFiles.path("records/events")
	_dir_before = RunRecord.dir
	RunRecord.dir = records_dir
	RunSave.path = TestFiles.path("event_run.json")
	_clean()
	_test_event_data()
	_test_offer_choose()
	_test_supply()
	_test_devil()
	_test_draw_events()
	_test_event_saves()
	_clean()
	RunRecord.dir = _dir_before
	print("特殊事件：%d 组" % _groups)
	return failures


## 正式数据的一个玩家，在第 turn 回合（进入过第 1 回合，回合数直接改），生命 life / 5，50 金币；三次天赋的品质是 3、3、1
func _event_state(seed_value := 1, turn := 5, life := 5) -> RunState:
	var config := RunConfig.for_adventure(seed_value)
	config.talent_order = [3, 3, 1]
	var state := RunState.new(config)
	state.max_life = 5
	state.life = life
	state.start_round()
	state.turn = turn
	state.gold = 50
	return state


## 这件事里得到的牌（gain 的 card）
func _gained(events: Array) -> Array:
	return _values(events, "gain", "card")


func _values(events: Array, type: String, key: String) -> Array:
	return events.filter(func(e): return e.type == type).map(func(e): return e[key])


## 正式数据：每个事件的写法都认得；随回合的梯度（补给的牌包和装备、魔鬼交易的奖励）；事件的回合是第 5、9、13、15 回合；写错的认得出来
func _test_event_data() -> void:
	_groups += 1
	var bad := []
	for id in EventDB.all():
		var problems := EventDB.problems(EventDB.event(id))
		if problems:
			bad.append("%s：%s" % [id, problems])
	_same(bad, [], "事件的写法")
	var supply := EventDB.event("supply")
	var at := func(turn: int, option: int) -> Dictionary: return EventDB.at_turn(supply, turn).options[option].effects[0]
	_same([5, 9, 13, 15].map(func(t): return at.call(t, 0).packs), [["race_low", "equip_low"], ["star_3"], ["race_high", "star_4"], ["race_high", "star_4"]],
		"补给的牌包随回合")
	_same([5, 9, 13, 15].map(func(t): return at.call(t, 4).star), [[3, 4], 4, 5, 5], "补给的装备的星级随回合")
	var devil := func(turn: int) -> Array:
		var effects: Array = EventDB.at_turn(EventDB.event("devil"), turn).effects
		return [effects[1].star, effects[2].star, effects[3].amount]
	_same([5, 9, 13, 15].map(devil), [[4, 4, 0], [5, 4, 0], [5, 5, 10], [5, 5, 10]], "魔鬼交易的奖励随回合：角色、装备的星级，金币")
	var rules := RunConfig.load_adventure("easy")
	var rounds := []
	for r in rules.rounds.size():
		if rules.rounds[r].event:
			rounds.append([r + 1, rules.rounds[r].event])
	_same(rounds, [5, 9, 13, 15].map(func(t): return [t, {"count": 2, "elite_ahead": 4}]), "事件的回合：摆两个，精英往后取 4 个回合")
	var wrong := [
		{"id": "no_way", "steps": 1, "skip": true},
		{"id": "bad_do", "steps": 0, "skip": false, "effects": [{"do": "nothing"}]},
		{"id": "late", "steps": 0, "skip": false, "effects": [{"do": "gold", "amount": {"by_turn": [[5, 1]]}}]},
		{"id": "no_target", "steps": 1, "skip": true, "act": {"do": "copy"}},
		{"id": "bad_type", "steps": 1, "skip": true, "target": {"type": "card"}, "act": {"do": "copy"}},
		{"id": "act_now", "steps": 0, "skip": false, "effects": [{"do": "copy"}]},
		{"id": "passive", "steps": 0, "skip": false, "effects": [{"do": "modifier", "stat": "buy_cost", "op": "add", "value": 1}]},
		{"id": "bad_pack", "steps": 0, "skip": false, "effects": [{"do": "pack", "packs": ["nothing"]}]},
		{"id": "bad_price", "steps": 1, "skip": true, "target": {"type": "character"}, "act": {"do": "copy"}, "price": [1, 2]},
		{"id": "extra", "steps": 0, "skip": false, "whatever": 1},
	]
	_same(wrong.filter(func(e): return EventDB.problems(e).is_empty()).map(func(e): return e.id), [], "写错的事件都认得出来")


## 摆出两个、必须选一个（还没选时不能放弃、不能办）、选了不能改；没处理完时只挡选对手（商店、升级照常）；
## 和待选的天赋、待选的牌并列，各管各的（几样都有时 waiting 按天赋、事件、牌的先后）；一步都没办就放弃：记成 skip，不算办过
func _test_offer_choose() -> void:
	_groups += 1
	var state := _event_state()
	_same(state.offer_events(["supply", "nothing"]).reason, "invalid", "摆不认得的事件")
	var out := state.offer_events(["supply", "devil"])
	_same([out.events, state.waiting()], [[{"type": "offer", "kind": "event", "events": ["supply", "devil"]}], "pending_event"], "摆出两个事件，等着处理")
	_same([state.can_skip_event(), state.can_event_step(0), state.can_event_option(0), state.choose_event(2).reason],
		["invalid", "empty", "empty", "invalid"], "两个里必须选一个：还没选时不能放弃、不能办")
	_check(state.refresh().ok() and state.set_locked(true).ok() and state.set_locked(false).ok() and state.buy_level().ok(),
		"事件没处理完时商店、升级照常")
	var slot := range(state.shop.size()).filter(func(s): return state.can_buy(s) == "")
	_check(slot and state.buy(slot[0]).ok(), "事件没处理完时能买")
	state.offer_talents(1)
	state.gain("star_1")
	_check(state.use(state.hand.size() - 1).ok(), "事件没处理完时能开卡包")
	_same(state.waiting(), "pending_talent", "几样都有时先给天赋")
	_check(state.choose_card(0).ok(), "天赋、事件没处理完时能选待选的牌")
	out = state.choose_event(0)
	_same(out.events[0], {"type": "choose", "kind": "event", "index": 0, "event": "supply"}, "天赋没选时能选事件")
	_same(state.choose_event(1).reason, "invalid", "选了的事件不能改")
	_check(state.choose_talent(0).ok(), "事件没办完时能选天赋")
	_same(state.waiting(), "pending_event", "天赋选了，事件还没办完")
	_same(_types(state.skip_event().events), ["event_end"], "一步都没办就放弃")
	_same([state.waiting(), state.event_log, state.events_done()], ["", [{"event": "supply", "turn": 5, "steps": 0, "end": "skip"}], []],
		"放弃的记成 skip，不算办过")
	_conserved(state, "选事件、放弃之后")


## 补给（第 5、9、13 回合）：五样各选一次，选了就给、就办完；生命满了时"生命"灰着（full）；不对着牌做的不能给目标；办完不能再办、不能放弃
func _test_supply() -> void:
	_groups += 1
	var packs := {
		5: RunConfig.load_pack_groups().race_low + ["equip_low"],
		9: ["star_3"],
		13: RunConfig.load_pack_groups().race_high + ["star_4"],
	}
	var equip_stars := {5: [3, 4], 9: [4], 13: [5]}
	for turn in [5, 9, 13]:
		for option in 5:
			var state := _event_state(turn * 10 + option, turn, 4)
			state.offer_events(["supply", "devil"])
			state.choose_event(0)
			var before := [state.life, state.free_refreshes]
			_same([state.can_event_step(option, [[RunState.LINEUP, 0]]), state.can_event_step(5)], ["invalid", "invalid"], "补给不对着牌做、没有第 6 样")
			var out := state.event_step(option)
			var label := "第 %d 回合补给的第 %d 样" % [turn, option + 1]
			_check(out.ok(), label + "：" + out.reason)
			var gained := _gained(out.events)
			match option:
				0:
					_check(gained.size() == 2 and gained.all(func(id): return id in packs[turn]), "%s：两个卡包 %s" % [label, gained])
				1:
					_same([state.life, _values(out.events, "life", "change")], [5, [1]], label + "：恢复 1 点生命")
				2:
					_same(state.free_refreshes - before[1], 15, label + "：免费刷新")
				3:
					_same(_values(out.events, "xp", "amount"), [15], label + "：经验")
				4:
					_check(gained.size() == 1 and CardDB.card(gained[0]).type == "equipment" and CardDB.card(gained[0]).star in equip_stars[turn],
						"%s：一件 %s★ 装备（%s）" % [label, equip_stars[turn], gained])
			_same([state.pending_events, state.event_log], [[], [{"event": "supply", "turn": turn, "steps": 1, "end": "done"}]], label + "：办完")
			_same([state.can_event_step(0), state.can_skip_event(), state.events_done()], ["empty", "empty", ["supply"]], label + "：办完不能再办")
			_conserved(state, label)
	var full := _event_state(1, 5, 5)
	full.offer_events(["supply", "devil"])
	full.choose_event(0)
	_same(range(5).map(func(o): return full.can_event_option(o)), ["", "full", "", "", ""], "生命满了时恢复生命灰着")
	_same(full.event_step(1).reason, "full", "生命满了不能选恢复生命")


## 魔鬼交易：选了就成交（生命和上限各 −1，奖励随回合），不用办、不能放弃
func _test_devil() -> void:
	_groups += 1
	for row in [[5, 4, 4, 0], [9, 5, 4, 0], [13, 5, 5, 10], [15, 5, 5, 10]]:
		var state := _event_state(row[0], row[0], 4)
		state.offer_events(["supply", "devil"])
		var out := state.choose_event(1)
		var label := "第 %d 回合的魔鬼交易" % row[0]
		var gained := _gained(out.events)
		_same([state.life, state.max_life, _values(out.events, "life", "max_life")], [3, 4, [4]], label + "：生命和上限各 −1")
		_same(gained.map(func(id): return [CardDB.card(id).type, CardDB.card(id).star]), [["character", row[1]], ["equipment", row[2]]], label + "：奖励的牌")
		_same(state.gold - 50, row[3], label + "：奖励的金币")
		_same([state.pending_events, state.event_log, state.can_skip_event()], [[], [{"event": "devil", "turn": row[0], "steps": 0, "end": "done"}], "empty"],
			label + "：选了就办完，不能放弃")
		_conserved(state, label)


## 抽事件（AdventureRun）：事件的回合进商店时摆两个不同的；用自己的随机数（没有事件时对手、商店都一样）；
## 办过的不再出，放弃的可以再出，只剩 1 点生命时不出魔鬼交易
func _test_draw_events() -> void:
	_groups += 1
	var run := AdventureRun.new(RunConfig.for_adventure(61))
	run.begin()
	_play(run, 5)
	var offer: Array = run.player.event_offer().get("offer", [])
	_check(offer.size() == 2 and offer[0] != offer[1] and offer.all(func(id): return EventDB.has(id)), "第 5 回合摆出两个不同的事件：%s" % [offer])
	_same(run.snapshot.player.pending_events, run.player.pending_events, "摆出的事件在回合开始的存档里")
	_same([run.can_pick(0), run.can_pick(1)], ["pending_event", "pending_event"], "事件没处理完时不能选对手")
	var config := RunConfig.for_adventure(61)
	config.events = {}
	var plain := AdventureRun.new(config)
	plain.begin()
	_play(plain, 5)
	_same([plain.foes, plain.player.shop, plain.player.pending_events], [run.foes, run.player.shop, []], "事件用自己的随机数：对手、商店和没有事件时一样")
	var draws := func(times: int) -> Dictionary:
		var seen := {}
		for k in times:
			for id in run._draw_events(2):
				seen[id] = true
		return seen
	run.player.event_log = [{"event": "supply", "turn": 1, "steps": 1, "end": "done"}]
	_check(not draws.call(30).has("supply"), "办过的不再出")
	run.player.event_log = [{"event": "supply", "turn": 1, "steps": 0, "end": "skip"}]
	_check(draws.call(30).has("supply"), "放弃的可以再出")
	run.player.life = 1
	_check(not draws.call(30).has("devil"), "只剩 1 点生命时不出魔鬼交易")
	run.player.life = 2
	_check(draws.call(30).has("devil"), "2 点生命时出魔鬼交易")


## 存档点：选定事件存一次（连同之前的操作），办完（或放弃、停下）再存一次，办到一半不存；选定之前退出回到回合开始；
## 魔鬼交易之后退出重进生命没回来；对局记录里存档点的那一笔带 save，读档退回到它，重演对得上
func _test_event_saves() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(62)
	_play(run, 5)
	var round_start: Variant = _json(run.snapshot)
	run.player.debug_gold(30)
	_buy(run.player)
	run = AdventureRun.resume()
	_same(_json(run.to_dict()), round_start, "选定事件之前退出：回到回合开始")
	var supply: int = run.player.event_offer().offer.find("supply")
	run.player.debug_gold(30)
	_buy(run.player)
	_check(run.player.choose_event(supply).ok(), "选补给")
	var chosen: Variant = _json(run.to_dict())
	_same([_json(run.snapshot), _json(RunSave.load_run().to_dict())], [chosen, chosen], "选定事件时存档，连同之前的操作")
	_buy(run.player)
	run = AdventureRun.resume()
	_same(_json(run.to_dict()), chosen, "选定之后退出：回到选定那一刻")
	_check(run.player.event_step(3).ok(), "补给选经验")
	var done: Variant = _json(run.to_dict())
	_same(_json(RunSave.load_run().to_dict()), done, "事件办完时存档")
	var ops: Array = RunRecord.read(RunRecord.current_path()).rounds[-1].ops
	_same(ops.slice(-3).map(func(e): return [e.op, e.get("event", ""), e.get("save", false)]),
		[["choose_event", "supply", true], ["resume", "", false], ["event_step", "supply", true]], "current.json 里选定、办完两笔都是存档点")
	_play(run)
	var record := RunRecord.read(records_dir.path_join(_finished()[-1]))
	var fifth: Dictionary = record.rounds.filter(func(r): return int(r.turn) == 5)[0]
	_same(fifth.event, {"offer": round_start.player.pending_events[0].offer, "event": "supply", "end": "done", "steps": 1}, "记录里第 5 回合的事件")
	_same([fifth.ops.slice(0, 5).map(func(e): return e.op), RunRecord.effective(fifth.ops).slice(0, 4).map(func(e): return e.op)],
		[["resume", "debug_gold", "buy", "choose_event", "resume"], ["debug_gold", "buy", "choose_event", "event_step"]],
		"选定事件之后读档：退回选定那一刻，选定和之前的操作都算数")
	var replayed := RunRecord.replay(record)
	_check(replayed.ok and replayed.rounds == record.rounds.size(), "选事件、读档过的一局，重演都对上：%s" % replayed)
	AdventureRun.current = null
	_clean()
	# 魔鬼交易：退出重进生命没回来
	for seed_value in range(63, 90):
		run = AdventureRun.new(RunConfig.for_adventure(seed_value))
		run.persist = true
		run.begin()
		_play(run, 5)
		if "devil" in run.player.event_offer().get("offer", []):
			break
	var devil: int = run.player.event_offer().offer.find("devil")
	var life := run.player.life
	run.player.choose_event(devil)
	var loaded := RunSave.load_run()
	_same([loaded.player.life, loaded.player.max_life, loaded.player.events_done()], [life - 1, run.player.max_life, ["devil"]], "魔鬼交易之后退出重进：生命没回来")
	RunSave.clear()
	# 办到一半不存（两步的事件，测试用的）：选定存，办第一步不存，停下存；办够两步也存
	for stop in [true, false]:
		var config := RunConfig.for_adventure(64)
		config.events = {"twice": {"id": "twice", "steps": 2, "skip": true, "options": [{"id": "gold", "effects": [{"do": "gold", "amount": 1}]}]}}
		run = AdventureRun.new(config)
		run.begin()
		run.player.offer_events(["twice"])
		run.player.choose_event(0)
		var at_choose: Variant = _json(run.to_dict())
		run.player.event_step(0)
		_same([_json(run.snapshot), run.is_save_point("event_step")], [at_choose, false], "办到一半不存")
		if stop:
			run.player.skip_event()
		else:
			run.player.event_step(0)
		_same([_json(run.snapshot), run.player.event_log[0].end], [_json(run.to_dict()), "done"], "停下了存" if stop else "办够两步存")
	_same(RunRecord.effective([{"op": "choose_event", "save": true}, {"op": "event_step"}, {"op": "buy"}, {"op": "resume"}]).map(func(e): return e.op),
		["choose_event"], "办到一半退出：退回选定那一刻")
