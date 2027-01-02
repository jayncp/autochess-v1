extends "res://tests/run_harness.gd"
## 多人的人机的新策略（VersusBot）：纸面估算（BotSense）和 Python 那份算的一样、说得出的道理站得住；打完整的一局不出错、时间的账不超、
## 同一个种子两次一样、中途存读接着打一样；性格由种子定；天赋、换装备、换人的几步

const Versus := preload("res://cli/versus_common.gd")

## 几套阵容值多少，和 tools/tests/test_bots.py 的是同一份数（改了估算两边一起改）
const KNOWN := [
	[[["tiger", ""], ["soldier", "war_horn"], ["angel", "halo"]], 22.0444],
	[[["chanter", "golden_serpent_head"], ["yum_kaax", "tiger_tally"], ["phantom_blade", "holy_sword"], ["knight_king", "general_token"]], 421.6048],
	[[["dryad_awakened", "clockwork_box"], ["spider_lily", "moon_dial"], ["archdruid", "sludge_bolt"], ["shaman", "golden_bell"], ["dream_mushroom", ""]], 308.3823],
]


func _init() -> void:
	super._init("[versus_bot] ")


func run() -> Array[String]:
	for test in [_test_known, _test_reasons, _test_traits, _test_replace, _test_trade, _test_third, _test_camp, _test_scarce, _test_hopeless, _test_busy, _test_peek, _test_talent, _test_game]:
		_groups += 1
		test.call()
	print("多人的人机：%d 组" % _groups)
	return failures


func _worth(lineup: Array) -> float:
	return BotSense.worth(lineup.map(func(u): return BotSense.unit(u[0], u[1])))


func _test_known() -> void:
	for entry in KNOWN:
		_check(absf(_worth(entry[0]) - entry[1]) < 0.001, "%s 值 %.4f，应为 %.4f" % [entry[0], _worth(entry[0]), entry[1]])
	_same(BotSense.worth([]), 1.0, "空场")


## 估算说得出的道理
func _test_reasons() -> void:
	var filler := [["minotaur", ""], ["scorpion", ""], ["mammoth", ""]]
	_check(_worth([["angel", ""]] + filler) > _worth(filler + [["angel", ""]]), "振奋全队的放前面")
	_check(_worth(filler + [["ninja", "iron_sword"]]) > _worth([["ninja", "iron_sword"]] + filler), "协战的放后面")
	_check(_worth([["scorpion", "holy_shield"], ["ninja", "iron_sword"]]) > _worth([["scorpion", "iron_sword"], ["ninja", "holy_shield"]]), "带特殊技能的装备不盖掉协战")
	_same(BotSense.route([["sludge", ""], ["toad", "venom_sac"]].map(func(u): return BotSense.unit(u[0], u[1]))), BotSense.Taste.CORRODE, "走的是腐蚀")


func _test_traits() -> void:
	_same(VersusBot.draw_traits(5, 2), VersusBot.draw_traits(5, 2), "同一个种子、座位的性格一样")
	var many := range(40).map(func(i): return VersusBot.draw_traits(1, i).likes)
	_check(range(-1, 6).all(func(k): return k in many), "各种偏爱都抽得到")
	_check(VersusBot.draw_traits(1, 0).keys().all(func(k): return VersusBot.DEFAULTS.has(k)), "抽的都是认得的参数")


## 一局，第 0 个座位的人机拿在手里，别的真人不动
func _bot(hand: Array, field: Array) -> VersusBot:
	var people := range(8).map(func(i): return {"who": "p%d" % i, "name": "玩家%d" % i, "avatar": "tiger"})
	var run := VersusRun.new(RunConfig.for_versus(1, 8), func(_sim): return 10.0, people)
	run.begin()
	run.advance(0)
	var state := run.seats[0].state
	state.gold = 0
	state.shop.fill("")
	for i in field.size():
		state.lineup_slots[i] = RunState.new_item(field[i][0])
		if field[i][1]:
			state.lineup_slots[i].equip = RunState.new_item(field[i][1])
	state.hand.assign(hand.map(func(id): return RunState.new_item(id)))
	var bot := VersusBot.new(run, 0)
	bot.set_meta("run", run)  # 时间的账只弱引用这一局，测试里替它留着
	bot.entry = func(op, args): return run.act(0, op, args)
	bot.begin(true)
	return bot


func _play(bot: VersusBot) -> int:
	var steps := 0
	while steps < 60 and bot.next():
		steps += 1
	return steps


## 换人：旧的带着装备回手牌，卖掉，装备留给新的；不来回换
func _test_replace() -> void:
	var bot := _bot(["general"], [["tiger", "iron_sword"], ["soldier", ""], ["pixie", ""], ["sludge", ""]])
	var steps := _play(bot)
	_check(steps < 10, "几步就做完：%d 步" % steps)
	_check(bot.state.lineup().any(func(u): return u[0] == "general"), "强的上场了")
	_same(bot.state.hand, [], "换下来的卖了，装备没有剩在手里")
	_check(bot.state.lineup().any(func(u): return u[1] == "iron_sword"), "装备给了别人")


## 装备互换：几步做完，两件都还在场上
func _test_trade() -> void:
	var bot := _bot([], [["scorpion", "iron_sword"], ["mammoth", ""], ["ninja", "holy_shield"]])
	_play(bot)
	var worn := {}
	for u in bot.state.lineup():
		worn[u[0]] = u[1]
	_same([worn.ninja, bot.state.hand], ["iron_sword", []], "剑给协战的，手牌里没剩")


## 两张都在场上时刷到第三张：空出来的一格能补人、装备退得回来，所以合成是好事
func _test_third() -> void:
	var bot := _bot([], [["panda_hero", "wolf_fang_necklace"], ["scorpion", ""], ["panda_hero", "iron_sword"], ["mammoth", ""]])
	var look := bot.appraise("panda_hero", 4)
	_check(look.gain > 0, "第三张有好处：%.3f" % look.gain)
	_same(look.at, -1, "先进手牌，自己合成")


## 卡级：停在 5 级刷觉醒，凑够了、到了回合就不卡了
func _test_camp() -> void:
	var bot := _bot([], [["scorpion", ""]])
	bot.traits.merge({"camp": 5, "camp_awake": 1, "camp_until": 11}, true)
	bot.state.level = 5
	bot.state.turn = 8
	bot.state.gold = 200
	_same([bot._camping(), bot._level()], [true, false], "卡着不升")
	bot.state.lineup_slots[0].card = "scorpion_awakened"
	_same(bot._camping(), false, "凑够了")
	bot.state.lineup_slots[0].card = "scorpion"
	bot.state.turn = 11
	_same(bot._camping(), false, "到时候了")


## 别人手里拿着的越多越不想买；自己拿着的不算
func _test_scarce() -> void:
	var bot := _bot([], [["scorpion", ""]])
	var all := bot.state.total_copies("phantom_blade")
	bot.state.pool.counts.phantom_blade = all
	_same(bot._free("phantom_blade"), 1.0, "没人拿")
	bot.state.pool.counts.phantom_blade = all - 4
	_same(bot._free("phantom_blade"), float(all - 4) / all, "别人拿了四张")
	bot.state.lineup_slots[1] = RunState.new_item("phantom_blade")
	_same(bot._free("phantom_blade"), float(all - 4) / (all - 1), "其中一张是自己的")
	bot.state.gold = 4
	bot.state.shop[0] = "phantom_blade"
	bot.state.lineup_slots[1] = {}
	bot.state.pool.counts.phantom_blade = all - 1
	_check(bot._buy(), "没人抢就买")
	bot = _bot([], [["scorpion", ""]])
	bot.state.gold = 4
	bot.state.shop[0] = "phantom_blade"
	bot.state.pool.counts.phantom_blade = 1
	_check(not bot._buy(), "快被拿光了就不买")


## 凑第三张没指望的对子不留：牌库里快没了，或者看到两家在用；第三张不避
func _test_hopeless() -> void:
	var bot := _bot([], [["phantom_blade", ""]])
	_same(bot._hopeless("phantom_blade"), false, "牌库里还多")
	bot.state.pool.counts.phantom_blade = VersusBot.HOPE_LEFT - 1
	_same(bot._hopeless("phantom_blade"), true, "快没了")
	bot.state.pool.counts.phantom_blade = 8
	bot._users = {"phantom_blade": 2}
	_same(bot._hopeless("phantom_blade"), true, "两家在用")
	bot = _bot(["phantom_blade"], [["phantom_blade", ""], ["scorpion", ""]])
	bot.state.pool.counts.phantom_blade = 3
	bot.state.gold = 4
	bot.state.shop[0] = "phantom_blade"
	_check(bot._buy(), "第三张别人拿得再多也买")


## 做够了步数就不逛了；上场不受限制
func _test_busy() -> void:
	var bot := _bot(["general"], [["tiger", ""]])
	bot.state.gold = 60
	bot._steps = 99
	_check(bot.next(), "还能上场")
	_check(bot.state.lineup().any(func(u): return u[0] == "general"), "上场了")
	_play(bot)
	_same([bot.state.gold >= 60, bot.clock.cut], [true, false], "没再花钱，也不是时间不够")


## 看别人：到了回合、时间够才看，看几家记几笔，数出几家在用
func _test_peek() -> void:
	var bot := _bot([], [["scorpion", ""]])
	_play(bot)
	_same(bot.clock.looked, [], "前期不看")
	bot = _bot([], [["scorpion", ""]])
	var run: VersusRun = bot.get_meta("run")
	bot.state.turn = VersusBot.PEEK_TURN
	run.seats[1].life += 5
	run.seats[1].state.lineup_slots[0] = RunState.new_item("phantom_blade")
	run.seats[1].state.lineup_slots[1] = RunState.new_item("phantom_blade")
	_play(bot)
	_same([bot.clock.looked.size(), bot.clock.looked[0]], [3, 1], "看三家，先看生命多的")


## 天赋：弃掉别的看盖着的，选类别最好的
func _test_talent() -> void:
	var bot := _bot([], [["tiger", ""]])
	bot.state.offer_talents(1)
	var shown: Array = bot.state.talent_offer().slots.duplicate(true)
	_play(bot)
	_check(bot.state.talents.size() == 1 and bot.state.waiting() == "", "选完了")
	var worth := func(id): return VersusBot.TALENT_WORTH[TalentDB.talent(id).category][0]
	_check(worth.call(bot.state.talents[0].id) >= shown.map(func(s): return worth.call(s[0])).max(), "不比明着的三条差")


## 全是新策略打一局：张数对、时间的账不超、同一个种子一样、中途存读接着打一样
func _test_game() -> void:
	var brain := func(r, i): return VersusBot.new(r, i, VersusBot.draw_traits(r.config.rng_seed, i))
	var ends := []
	for restore in [false, true]:
		var run := VersusRun.new(RunConfig.for_versus(11, 8), Versus.fake_seconds)
		run.brain = brain
		run.begin()
		run.advance(0)
		var late := [0]
		run.on_op = func(_seat, op, _args, _events, auto): late[0] += 1 if run.frozen and not auto and op != "ready" else 0
		while run.phase != VersusRun.OVER:
			Versus.step(run)
			if restore and run.turn == 6:
				run.on_op = Callable()
				run = VersusRun.from_dict(_json(run.snapshot), Versus.fake_seconds)
				run.brain = brain
				run.begin()
				run.advance(0)
				restore = false
		_same(late[0], 0, "最后几秒不动")
		_same(Versus.count_problem(run), "", "全桌的牌")
		ends.append(run.standings().map(func(s): return [s.index, s.life, s.lineup]))
		run.on_op = Callable()
		run.brain = Callable()
	_same(ends[1], ends[0], "中途存读接着打，结果一样")
