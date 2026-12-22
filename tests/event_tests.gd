extends "res://tests/run_record_tests.gd"
## 特殊事件的测试：数据的写法和随回合的梯度；摆出、选定、办一步、放弃或停下；没处理完时只挡选对手，
## 和待选的天赋、待选的牌各管各的；每个事件的每个选项；办过的不再出、放弃的可以再出、只剩 1 点生命时不出魔鬼交易；
## 事件用自己的随机数；存档点（选定、办完各存一次，办到一半不存）、魔鬼交易之后退出重进生命没回来、对局记录重演对得上；
## 额外的天赋（不占座的：别的天赋给的、事件给的）的列表和来源。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。


func _init(prefix := "[event] ") -> void:
	super(prefix)


func run() -> Array[String]:
	_use_records("records/events")
	RunSave.path = TestFiles.path("event_run.json")
	_clean()
	_test_event_data()
	_test_offer_choose()
	_test_supply()
	_test_devil()
	_test_copy()
	_test_training()
	_test_change()
	_test_smelt()
	_test_elite()
	_test_battle_end()
	_test_draw_events()
	_test_event_saves()
	_test_extra_talents()
	_clean()
	_restore_records()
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


## 正式数据：每个事件的写法都认得；补给给的数；随回合的梯度（魔鬼交易的奖励）；事件的回合是第 5、9、13、15 回合；写错的认得出来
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
	_same([0, 4].map(func(o): return at.call(5, o)), [{"do": "card", "count": 3, "odds": 0, "filter": {"type": "character"}},
		{"do": "card", "count": 3, "odds": 0, "filter": {"type": "equipment"}}], "补给的角色、装备：按当前等级的商店概率各 3 张")
	_same([at.call(5, 2).amount, at.call(5, 3).amount], [5, 8], "补给的免费刷新、经验")
	var devil := func(turn: int) -> Array:
		var effects: Array = EventDB.at_turn(EventDB.event("devil"), turn).effects
		return [effects[1].star, effects[2].star, effects[3].amount]
	_same([5, 9, 13, 15].map(devil), [[4, 4, 0], [5, 4, 0], [5, 5, 10], [5, 5, 10]], "魔鬼交易的奖励随回合：角色、装备的星级，金币")
	var rules := RunConfig.load_adventure("easy")
	var rounds := []
	for r in rules.rounds.size():
		if rules.rounds[r].event:
			rounds.append([r + 1, rules.rounds[r].event])
	_same(rounds, [5, 9, 13, 15].map(func(t): return [t, {"count": 2, "elite_plus": 0.3}]), "事件的回合：摆两个，精英比下一回合的强对手高 0.3 分")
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


## 补给（第 5、9、13 回合，等级 1、3、7）：五样各选一次，选了就给、就办完（角色、装备各 3 张，星级按当前等级的商店概率）；生命满了时"生命"灰着（full）；不对着牌做的不能给目标；办完不能再办、不能放弃
func _test_supply() -> void:
	_groups += 1
	var levels := {5: 1, 9: 3, 13: 7}
	for turn in [5, 9, 13]:
		for option in 5:
			var state := _event_state(turn * 10 + option, turn, 4)
			state.level = levels[turn]
			var stars: Array = range(1, 6).filter(func(star): return state.odds_at(state.level)[star - 1] > 0)
			var cards_ok := func(ids: Array, type: String) -> bool:
				return ids.size() == 3 and ids.all(func(id): return CardDB.card(id).type == type and CardDB.card(id).star in stars)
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
					_check(cards_ok.call(gained, "character"), "%s：3 张 %s★ 的角色 %s" % [label, stars, gained])
				1:
					_same([state.life, _values(out.events, "life", "change")], [5, [1]], label + "：恢复 1 点生命")
				2:
					_same(state.free_refreshes - before[1], 5, label + "：免费刷新")
				3:
					_same(_values(out.events, "xp", "amount"), [8], label + "：经验")
				4:
					_check(cards_ok.call(gained, "equipment"), "%s：3 件 %s★ 的装备 %s" % [label, stars, gained])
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


## 一个选了 id 的玩家（第 turn 回合，50 金币），手牌、场上先摆好（_deal）
func _chosen(id: String, hand: Array, lineup := {}, turn := 5) -> RunState:
	var state := _event_state(turn, turn)
	_deal(state, hand, lineup)
	state.offer_events([id, "supply"])
	state.choose_event(0)
	return state


## 复制：角色、装备（单独的、角色身上的）都能选，按星级付钱（1、3、6、10、15），得到一张普通版（觉醒的给原卡，按星级付），选一次就办完；
## 钱不够灰着（no_gold），没有牌时 no_target；能放弃
func _test_copy() -> void:
	_groups += 1
	var state := _chosen("copy", [_item("minotaur_awakened"), _item("venom_sac")], {0: _item("tiger", "lionheart"), 1: _item("erlang")})
	var L := RunState.LINEUP
	var H := RunState.HAND
	_same(state.event_targets(0), [[L, 0], [L, 0, RunState.EQUIP], [L, 1], [H, 0], [H, 1]], "复制能选的：场上的角色和身上的装备、手牌的角色和装备")
	_same([[L, 0], [L, 1], [H, 0], [H, 1], [L, 0, RunState.EQUIP]].map(func(at): return state.event_price(0, [at])), [1, 15, 6, 3, 1], "价格按星级")
	var out := state.event_step(0, [[H, 0]])
	_same([_gained(out.events), state.gold, state.event_log[0].end], [["minotaur"], 44, "done"], "复制觉醒的：给原卡，按星级付")
	_conserved(state, "复制之后")
	state = _chosen("copy", [], {0: _item("tiger", "lionheart")})
	out = state.event_step(0, [[L, 0, RunState.EQUIP]])
	_same(_gained(out.events), ["lionheart"], "复制角色身上的装备")
	state = _chosen("copy", [], {0: _item("erlang")})
	state.gold = 14
	_same([state.can_event_option(0), state.event_targets(0), state.event_step(0, [[L, 0]]).reason], ["no_gold", [], "no_gold"], "钱不够灰着")
	state = _chosen("copy", [])
	_same(state.can_event_option(0), "no_target", "没有牌时没有目标")
	_same(_types(state.skip_event().events), ["event_end"], "复制能放弃")


## 特训：三样（战斗力 +15、基础技能 +2、附加一个随机的时机）各选一次，付 7 金币；没有基础技能的角色不能选"基础技能"，
## 时机都有的不能选"附加时机"；钱不够灰着；装备、手牌里的角色也能选（手牌的角色是），装备不能
func _test_training() -> void:
	_groups += 1
	_same(EventCard.lines(EventDB.event("training"))[0][0], "战斗力 · 基础技能 · 时机", "特训卡下面只列名字（数在弹窗右边的选项上）")
	_same(EventCard.lines(EventDB.event("supply"))[0][0], "角色 · 生命 · 刷新 · 经验 · 装备", "补给卡下面列名字")
	var L := RunState.LINEUP
	for option in 3:
		var state := _chosen("training", [_item("lionheart")], {0: _item("tiger"), 1: _item("pixie")})
		var targets := state.event_targets(option)
		_same(targets, [[L, 0]] if option == 1 else [[L, 0], [L, 1]], "特训第 %d 样能选的角色" % (option + 1))
		var out := state.event_step(option, [[L, 0]])
		var tags: Array = state.lineup_slots[0].tags
		_same([state.gold, tags.size(), state.event_log[0].end], [43, 1, "done"], "特训第 %d 样：付 7 金币、打上一条标签" % (option + 1))
		_same(tags[0].kind, ["strength", "skills", "timing"][option], "特训第 %d 样的标签" % (option + 1))
		_same(tags[0].source, "training", "标签的来源是特训")
		_check(_types(out.events).has("tag"), "特训打标签")
	var poor := _chosen("training", [], {0: _item("pixie")})
	poor.gold = 6
	_same(range(3).map(func(o): return poor.can_event_option(o)), ["no_gold", "no_target", "no_gold"], "钱不够、没有基础技能的")


## 变化：角色（觉醒的换完还是觉醒的）、装备（角色身上的也行）换成同类型、同星级的三选一（摆在待选的牌里，选中的原地换掉，
## 标签和身上的装备留着）；三张没选之前不能办下一步；最多两次，做一次可以停（算办过）；一步都没办可以放弃；不收钱
func _test_change() -> void:
	_groups += 1
	var L := RunState.LINEUP
	var state := _chosen("change", [], {0: _item("minotaur_awakened", "lionheart")})
	state.lineup_slots[0].tags.append({"kind": "strength", "amount": 5, "source": "x"})
	var out := state.event_step(0, [[L, 0]])
	var offer := state.card_offer()
	_same([offer.kind, offer.source, offer.cards.size(), state.gold], ["swap", "change", 3, 50], "变化摆出三张、不收钱")
	_check(offer.cards.all(func(id): return CardDB.is_awakened(id) and CardDB.card(id).star == 3 and id != "minotaur_awakened"),
		"觉醒的换成同星级的觉醒版：%s" % [offer.cards])
	_same([state.can_event_option(0), state.event_step(0, [[L, 0]]).reason], ["pending_cards", "pending_cards"], "三张没选之前不能办下一步")
	_check(state.choose_card(1).ok(), "选一张")
	_same([state.lineup_slots[0].card, RunState.equip_id(state.lineup_slots[0]), state.lineup_slots[0].tags.size()], [offer.cards[1], "lionheart", 1],
		"原地换掉，装备、标签留着")
	_same([state.pending_events.size(), state.event_offer().steps], [1, 1], "做了一次还没办完")
	_conserved(state, "变化一次之后")
	state.event_step(0, [[L, 0, RunState.EQUIP]])
	offer = state.card_offer()
	_check(state.event_log.size() == 1 and state.event_log[0].end == "done" and state.event_log[0].steps == 2, "做两次就办完")
	_check(offer.cards.all(func(id): return CardDB.card(id).type == "equipment" and CardDB.card(id).star == 1 and id != "lionheart"), "装备换成同星级的装备")
	state.choose_card(0)
	_same([RunState.equip_id(state.lineup_slots[0]), state.swapping_at()], [offer.cards[0], []], "角色身上的装备原地换掉")
	_conserved(state, "变化两次之后")
	state = _chosen("change", [_item("tiger")])
	state.event_step(0, [[RunState.HAND, 0]])
	state.choose_card(0)
	_same([state.skip_event().ok(), state.event_log[0].end, state.event_log[0].steps], [true, "done", 1], "做一次停下：算办过")
	state = _chosen("change", [_item("tiger")])
	_same([state.skip_event().ok(), state.event_log[0].end], [true, "skip"], "一步都没办放弃")


## 熔炼：两张同类型、同星级的（1★–4★，觉醒的不行）回牌库，换成高 1 星的三选一（摆在待选的牌里，选中的进手牌）；第一张只能选有伴的，
## 第二张只能选和它配的；装备（角色身上的也行）同样；最多两次；不收钱
func _test_smelt() -> void:
	_groups += 1
	var L := RunState.LINEUP
	var H := RunState.HAND
	var state := _chosen("smelt", [_item("soldier"), _item("tiger_awakened"), _item("erlang"), _item("thorns")],
		{0: _item("tiger", "lionheart"), 1: _item("tiger_man"), 2: _item("erlang")})
	_same(state.event_targets(0), [[L, 0], [L, 0, RunState.EQUIP], [H, 0], [H, 3]], "第一张：有伴的（觉醒的、5★、没伴的 2★ 不行）")
	_same(state.event_targets(0, [[L, 0]]), [[H, 0]], "第二张：和第一张同类型、同星级")
	_same(state.can_event_step(0, [[L, 0], [H, 3]]), "invalid", "角色和装备不能一起熔炼")
	var out := state.event_step(0, [[L, 0], [H, 0]])
	var offer := state.card_offer()
	_same([_values(out.events, "lose", "card"), offer.kind, offer.source, state.gold], [["soldier", "tiger"], "event", "smelt", 50], "两张回牌库，摆出高 1 星的")
	_check(offer.cards.size() == 3 and offer.cards.all(func(id): return CardDB.card(id).type == "character" and CardDB.card(id).star == 2), "三张 2★ 角色：%s" % [offer.cards])
	_same([state.hand.size(), RunState.equip_id(state.hand[-1])], [4, ""], "场上的角色带的装备回手牌")
	_same(state.can_event_step(0, [[H, 2], [H, 3]]), "pending_cards", "三张没选之前不能办下一步")
	_check(state.choose_card(0).ok() and state.hand[-1].card == offer.cards[0], "选中的进手牌")
	_conserved(state, "熔炼一次之后")
	state.lineup_slots[1] = _item("tiger_man", "thorns")
	state.pool.take("thorns")
	var thorns: Array = state.event_targets(0).filter(func(at): return state.item_at(at).card == "thorns")
	out = state.event_step(0, [thorns[0], thorns[1]])
	_check(state.card_offer().cards.all(func(id): return CardDB.card(id).type == "equipment" and CardDB.card(id).star == 2), "两件装备换 2★ 装备")
	_same([state.event_log[0].end, state.event_log[0].steps], ["done", 2], "做两次就办完")
	state.choose_card(0)
	_conserved(state, "熔炼两次之后")


## 精英：选了就办完，这一回合照常两个对手；下一回合只有一个（这一回合强对手的目标分加 0.3，均衡的），标着 elite、没有卡包，只能选它；
## 两种重来读回来的还是它；赢了给两个 3★ 包和 10 金币（跟着回合变），输了照样扣生命、没有奖励；第 15 回合选的第 16 回合打
func _test_elite() -> void:
	_groups += 1
	var run := AdventureRun.new(RunConfig.for_adventure(_seed_offering("elite", 70)))
	run.begin()
	_play(run, 5)
	run.player.choose_event(run.player.event_offer().offer.find("elite"))
	_same([run.player.event_log[-1].end, run.player.event_log[-1].steps, run.foes.size(), run.elite_event()], ["done", 0, 2, ""],
		"精英选了就办完，这一回合照常两个对手")
	_same([run.round_mark(5), run.round_mark(6), run.round_mark(7)], ["event", "elite", "talent"], "回合标记：下一回合是精英（再下一回合是天赋）")
	_play(run, 6)
	var expect := func(r: AdventureRun) -> float:
		return float(r.round_info().strong) + 0.3
	var elite: Dictionary = run.foes[0]
	_same([run.foes.size(), elite.elite, AdventureRun.foe_kind(elite), elite.pack, elite.gold, elite.kind], [1, "elite", "elite", "", 0, "meta"],
		"下一回合只有一个精英，从均衡的里抽")
	_check(absf(elite.rating - expect.call(run)) <= 0.3, "精英是这一回合的强对手加 0.3 分：%s" % [elite])
	_check(not elite.code in run.used.slice(0, -1), "精英是没出现过的阵容")
	_same([run.round_mark(6), run.elite_round()], ["elite", 6], "这一回合是精英")
	_same([run.can_pick(1), run.pick_opponent(0).reason], ["invalid", ""], "只能选精英")
	for undo in ["retry", "rewind"]:
		run.battle()
		run.fight.result = "loss"
		run.call(undo)
		_same([run.foes, run.picked], [[elite], 0], "%s 之后还是这个精英" % undo)
	var copy := AdventureRun.from_dict(_json(run.snapshot), run.config)
	copy.battle()
	copy.fight.result = "loss"
	var life := copy.player.life
	var lost := copy.settle()
	_same([copy.player.life, _values(lost.events, "gold", "gold"), _gained(lost.events)], [life - 1, [7], []], "精英没赢：扣生命、给 7 金币，没有奖励")
	run.battle()
	run.fight.result = "win"
	var won := run.settle()
	_same([_gained(won.events).filter(func(id): return id == "star_3").size(), _values(won.events, "gold", "gold")], [2, [10]],
		"精英赢了（第 6 回合）：两个 3★ 包、10 金币")
	_same(run.foes.size(), 2, "再下一回合照常两个对手")
	_conserved(run.player, "精英之后")
	run.player.turn = 16
	run.player.event_log.append({"event": "elite", "turn": 15, "steps": 0, "end": "done"})
	_check(absf(run._draw_elite()[0].rating - expect.call(run)) <= 0.3, "第 15 回合选的第 16 回合打")
	# 奖励跟着打精英的那个回合：这一回合的卡包那一档（最低 3★，纯的星级包）两个，强对手的金币加 6；事件卡上（办精英的回合）写的是下一回合的
	var at := func(turn: int) -> Array:
		run.player.turn = turn
		run.player.event_log.append({"event": "elite", "turn": turn - 1, "steps": 0, "end": "done"})
		var reward := run.elite_reward()
		return [reward[0].packs, reward[1].amount]
	var expected := [[["star_3"], 10], [["star_3"], 14], [["star_4"], 14], [["star_5"], 16]]
	_same([6, 10, 14, 16].map(at), expected, "精英的奖励：第 6、10、14、16 回合")
	var card := func(turn: int) -> Array:
		run.player.turn = turn
		var reward: Array = run.player.event_def("elite").reward
		return [reward[0].packs, reward[1].amount]
	_same([5, 9, 13, 15].map(card), expected, "事件卡上（第 5、9、13、15 回合办精英）写的是下一回合打精英时给的")


## 战斗结束时（battle_end）：草稿 201（t179）只在第 1 次天赋（第 3 回合）出现；每上场 1 名财宝，每场战斗结束后获得 1 金币，最多 3；
## 赢、平、输都算；手牌里的不算
func _test_battle_end() -> void:
	_groups += 1
	var state := _event_state(1, 11)
	_same([1, 2, 3].map(func(stage): return TalentEngine.offerable(state, "t179", stage, 1)), [true, false, false], "t179 在第 1 次天赋能出")
	state.level = RunState.MAX_LEVEL
	TalentEngine.take(state, "t179", 1)
	_same(TalentDB.desc("t179"), "每上场 1 名财宝，每场战斗结束后获得 1 金币（最多 3）", "草稿 201 的说明")
	_deal(state, [_item("mimic")], {0: _item("mimic"), 1: _item("leopard"), 2: _item("tiger")})
	var gold := func(result: String) -> Array: return _values(state.after_battle(result, 0, 0).events, "gold", "gold")
	_same(["win", "draw", "loss"].map(gold), [[2], [2], [2]], "两名财宝：每场 2 金币，赢、平、输都算（手牌里的不算）")
	state.lineup_slots[3] = _item("golden_elf")
	state.lineup_slots[4] = _item("fortune_god")
	_same(gold.call("win"), [3], "四名财宝：最多 3 金币")
	for k in 5:
		state.lineup_slots[k] = {}
	_same(gold.call("win"), [], "没有财宝：不给")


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
	# 调试控制台指定下一个事件：下一次摆的第一个就是它（办过的也行），用掉；认不得的不行
	run.player.event_log = [{"event": "copy", "turn": 1, "steps": 1, "end": "done"}]
	_same([run.player.debug_event("nothing").reason, run.player.debug_event("copy").reason, run.player.next_event], ["unknown", "", "copy"],
		"指定下一个事件")
	var forced := run._draw_events(2)
	_same([forced[0], forced.size(), run.player.next_event, run._draw_events(2).has("copy")], ["copy", 2, "", false], "指定的先摆、用掉；之后办过的照样不出")


## 从 start 起第一个第 5 回合会摆出 id 的种子（事件用自己的随机数，第 5 回合摆的两个只看种子；生命不到 2 时没有魔鬼交易，
## 机器人打前 4 个回合不会掉到 1 点）
func _seed_offering(id: String, start: int) -> int:
	for seed_value in range(start, start + 200):
		if id in AdventureRun.new(RunConfig.for_adventure(seed_value))._draw_events(2):
			return seed_value
	return start


## 存档点：选定事件存一次（连同之前的操作），办完（或放弃、停下）再存一次，办到一半不存；选定之前退出回到回合开始；
## 魔鬼交易之后退出重进生命没回来；对局记录里存档点的那一笔带 save，读档退回到它，重演对得上
func _test_event_saves() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(_seed_offering("supply", 62))
	_play(run, 5)
	var round_start: Variant = _json(run.snapshot)
	run.player.debug_gold(30)
	_buy(run.player)
	run = AdventureRun.resume()
	_same(_json(run.to_dict()), round_start, "选定事件之前退出：回到回合开始")
	var supply: int = run.player.event_offer().offer.find("supply")
	run.player.debug_gold(30)
	run.player.debug_item("level_up")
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
		[["resume", "debug_gold", "debug_item", "choose_event", "resume"], ["debug_gold", "debug_item", "choose_event", "event_step"]],
		"选定事件之后读档：退回选定那一刻，选定和之前的操作都算数")
	var replayed := RunRecord.replay(record)
	_check(replayed.ok and replayed.rounds == record.rounds.size(), "选事件、读档过的一局，重演都对上：%s" % replayed)
	AdventureRun.current = null
	_clean()
	# 魔鬼交易：退出重进生命没回来
	run = AdventureRun.new(RunConfig.for_adventure(_seed_offering("devil", 63)))
	run.persist = true
	run.begin()
	_play(run, 5)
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


## 天赋池里还有的、不再给天赋的第一条（按天赋的先后；调试拿一条用）
func _spare_talent(state: RunState) -> String:
	for id in state.talent_pool.counts:
		if state.talent_pool.left(id) > 0 and not state.config.talents[id].effects.any(func(e): return e.do == "random_talent"):
			return id
	return ""


## 额外的天赋：别的天赋给的（random_talent，来源是 talent 和那条天赋）、调试拿的（debug_talent，来源是 debug）都不占座，
## 按拿到的先后列在 extra_talents 里，补偿不算；来源存档读回来还在，来自认不得的事件、天赋的作废；对局记录里调试过、重演对得上
func _test_extra_talents() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(62, "easy", false)
	_play(run, 3)
	var state := run.player
	var stage: int = state.talent_offer().stage
	for slot in state.pending_talents[0].slots:
		slot.erase("t132")
	if state.talent_pool.counts.get("t132", 0) > 0:
		state.talent_pool.take("t132")
	state.pending_talents[0].slots[0].push_front("t132")
	_check(state.choose_talent(0).ok(), "选随机另一条天赋的 t132")
	var given: Dictionary = state.talents[-1]
	_same([run.talent_seats()[0], run.extra_talents(), given.stage, state.talent_picks()],
		["t132", [{"id": given.id, "source": {"kind": "talent", "id": "t132"}}], stage, 1], "t132 在座上，它给的那条是额外的天赋、来自 t132")
	var stars := state.talent_stars()
	var out := state.debug_talent(_spare_talent(state))
	var extra: Dictionary = state.talents[-1]
	var debug := {"kind": "debug", "id": ""}
	_check(out.ok() and out.events[0] == {"type": "talent", "talent": extra.id, "source": debug}, "调试：拿一条，来源是调试")
	_same([run.extra_talents().map(func(e): return [e.id, e.source]), extra.stage, state.talent_stars(), run.summary().extras],
		[[[given.id, {"kind": "talent", "id": "t132"}], [extra.id, debug]], 1, stars, [given.id, extra.id]],
		"两条额外的天赋按先后；调试拿的第几次天赋按选了几次算，补偿不算")
	_same(state.talent_pool.counts.get(extra.id, 0), 0, "调试拿的天赋拿出了天赋池")
	var loaded := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(loaded.talents.map(func(e): return [e.id, e.source]), state.talents.map(func(e): return [e.id, e.source]), "存读：来源还在")
	var data: Dictionary = _json(RunStateCodec.to_dict(state))
	data.talents[-1].source = {"kind": "event", "id": "nothing"}
	_same(RunStateCodec.unknown(data, TalentDB.all(), EventDB.all()), ["nothing"], "存档里额外的天赋来自认不得的事件：作废")
	data.talents[-1].source = {"kind": "talent", "id": "t999"}
	_same(RunStateCodec.unknown(data, TalentDB.all(), EventDB.all()), ["t999"], "来自认不得的天赋：作废")
	# 对局记录：调试拿的额外的天赋记在那个回合里，重演对得上
	run = AdventureRun.start(62)
	_play(run, 4)
	run.player.debug_talent(_spare_talent(run.player))
	var fourth_talent: String = run.player.talents[-1].id
	_play(run)
	var record := RunRecord.read(records_dir.path_join(_finished()[-1]))
	var fourth: Dictionary = record.rounds.filter(func(r): return int(r.turn) == 4)[0]
	_same([record.header.debug, fourth.talents], [true, [fourth_talent]], "对局记录：调试过，第 4 回合拿到的天赋是额外的那条")
	var replayed := RunRecord.replay(record)
	_check(replayed.ok and replayed.rounds == record.rounds.size(), "拿过额外的天赋的一局，重演都对上：%s" % replayed)
	AdventureRun.current = null
	_clean()
