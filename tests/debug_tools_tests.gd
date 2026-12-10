extends "res://tests/run_state_tests.gd"
## 调试工具的测试（docs/plans/debug-tools.md 第 8 节里逻辑的那几条）：
## 调试控制台的每一项各做一次，状态对，做完文件头有 debug，整局重演对得上；赢、输这一回合（不开战，走平常的结算）；
## 拿一张牌（牌库里有就拿，没有就凭空给）、给一条指定的天赋、指定下一次天赋；机器人代打。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。

const TestFiles := preload("res://tests/test_files.gd")

## 记录写在这个进程的临时目录里
var records_dir := TestFiles.path("records/debug")

var _dir_before := ""


func run() -> Array[String]:
	_dir_before = RunRecord.dir
	RunRecord.dir = records_dir
	RunSave.path = TestFiles.path("debug_run.json")
	_clean()
	_test_resources()
	_test_win_lose()
	_test_win_lose_rules()
	_test_cards()
	_test_talents()
	_test_bot()
	_clean()
	RunRecord.dir = _dir_before
	print("调试工具：%d 组" % _groups)
	return failures


func _clean() -> void:
	RunSave.clear()
	if DirAccess.dir_exists_absolute(records_dir):
		for name in DirAccess.get_files_at(records_dir):
			DirAccess.remove_absolute(records_dir.path_join(name))


## 开一局（正式数据）并接上只在内存里的记录
func _recorded(seed_value: int) -> Array:
	var run := AdventureRun.new(RunConfig.for_adventure(seed_value))
	run.begin()
	return [run, RunRecord.begin(run, false)]


## 记录重演对得上
func _replays(record: RunRecord, label: String) -> void:
	var replayed := RunRecord.replay(JSON.parse_string(JSON.stringify(record.data)))
	_check(replayed.ok, "%s：重演应对得上（第 %d 回合 %s）" % [label, replayed.turn, replayed.reason])


## 资源：金币加多少就多多少；生命加 1、不超过上限，满了不能加（不记）；做完文件头有 debug，重演对得上
func _test_resources() -> void:
	_groups += 1
	var made := _recorded(61)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	_same(record.data.header.debug, false, "开局没用过调试")
	var gold := run.player.gold
	_check(run.player.debug_gold(10).ok() and run.player.debug_gold(50).ok() and run.player.gold == gold + 60, "金币 +10、+50")
	_same([run.player.debug_life(1).reason, run.player.life], ["full", run.player.max_life], "生命满了不能加")
	_same(record.data.rounds[0].ops.map(func(e): return e.op), ["debug_gold", "debug_gold"], "加了的记进记录，没做成的不记")
	_same(record.data.header.debug, true, "文件头记 debug")
	_replays(record, "资源")
	var state := RunState.new(RunConfig.for_adventure(61))
	state.max_life = 5
	state.life = 3
	var out := state.debug_life(1)
	_same([out.events, state.life], [[{"type": "life", "change": 1, "life": 4}], 4], "生命 +1")
	state.debug_life(5)
	_same(state.life, 5, "不超过上限")


## 赢、输这一回合：没选对手时选弱的（选对手自己记一笔），不开战；赢了拿到卡包，输了扣生命；记录里这个回合没有战斗、结果照记、
## 标着 debug；精英的回合是精英、赢了给精英的奖励；输到出局；整局重演对得上
func _test_win_lose() -> void:
	_groups += 1
	var made := _recorded(62)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	var pack: String = run.foes[0].pack
	var hand := run.player.hand.size()
	var out := run.debug_win()
	_check(out.ok() and run.results == ["win"] and run.player.turn == 2, "赢这一回合：结算了，进第 2 回合")
	_check(run.player.hand.size() == hand + 1 and run.player.hand[-1].card == pack, "赢了拿到弱的那个对手的卡包 %s" % pack)
	var first: Dictionary = record.data.rounds[0]
	_same([first.ops.map(func(e): return e.op), first.picked, first.battles, first.result, first.debug, record.data.header.debug],
		[["pick_opponent", "debug_win"], 0, [], "win", true, true], "记录：先选弱的、没有战斗、结果是赢、标着调试")
	var life := run.player.life
	run.pick_opponent(1)
	run.debug_lose()
	_same([run.results, run.player.life, record.data.rounds[1].picked], [["win", "loss"], life - 1, 1], "输这一回合：选了的照用，扣 1 点生命")
	# 第 3 回合有天赋没选：不能用
	_same([run.debug_win().reason, run.debug_lose().reason], ["pending_talent", "pending_talent"], "有天赋没选时不能用")
	run.player.choose_talent(0)
	run.player.debug_event("elite")
	run.debug_win()
	run.debug_win()
	# 第 5 回合：事件摆出的第一个是精英，选了之后下一回合打精英
	_same(run.debug_win().reason, "pending_event", "有事件没处理完时不能用")
	run.player.choose_event(0)
	run.debug_win()
	_check(run.foes.size() == 1 and run.foes[0].get("elite", "") == "elite", "第 6 回合是精英")
	hand = run.player.hand.size()
	out = run.debug_win()
	var gold: Array = out.events.filter(func(e): return e.type == "gold").map(func(e): return e.gold)
	_check(10 in gold and run.player.hand.size() == hand + 2, "赢了精英：给精英的奖励（两个卡包和 10 金币），实际 %s" % [gold])
	while run.end == "":
		if run.player.talent_offer():
			run.player.choose_talent(0)
		elif run.player.event_offer():
			if run.player.event_offer().event == "":
				run.player.choose_event(0)
			else:
				run.player.skip_event()
		elif not run.debug_lose().ok():
			break
	_same([run.end, record.data.header.end], ["out", "out"], "一直输到出局")
	_replays(record, "赢、输这一回合")


## 赢、输这一回合的规则：打完了等结算时不能用；"战斗结束时"的天赋照常触发（t179，场上一个财宝）；财富是 0；最后一个回合输了是止步、不扣生命
func _test_win_lose_rules() -> void:
	_groups += 1
	var run := AdventureRun.new(RunConfig.for_adventure(63))
	run.begin()
	_field(run.player, ["mimic"])
	run.pick_opponent(0)
	run.battle()
	_same(run.debug_win().reason, "fought", "打完了等结算时不能用")
	run.settle()
	TalentEngine.take(run.player, "t179", 1)
	var out := run.debug_lose()
	var triggered: Array = out.events.filter(func(e): return e.type == "trigger").map(func(e): return e.talent)
	_check("t179" in triggered and not out.events.any(func(e): return e.type == "fortune"), "战斗结束时的天赋照常触发、没有财富")
	if run.player.talent_offer():
		run.player.choose_talent(0)
	run.player.turn = run.rounds()
	var life := run.player.life
	run.debug_lose()
	_same([run.end, run.player.life], ["stop", life], "最后一个回合输了是止步，不扣生命")


## 把场上换成 ids（从牌库拿）
func _field(state: RunState, ids: Array) -> void:
	for id in ids:
		state.gain(id)
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, state.first_empty_slot()])


## 拿一张牌：牌库里有从牌库拿（觉醒的 3 张），没有就凭空给、牌库不变成负的；衍生卡不动牌库；凑够三张照常合成；认不得的不给；
## 记进记录、重演对得上
func _test_cards() -> void:
	_groups += 1
	var made := _recorded(64)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	var state := run.player
	var left := state.pool.left("erlang")
	_check(state.debug_card("erlang").ok() and state.hand[-1].card == "erlang" and state.pool.counts.erlang == left - 1, "牌库里有：拿一张")
	state.debug_card("erlang")
	var out := state.debug_card("erlang")
	_check(out.events.any(func(e): return e.type == "awaken") and state.hand.filter(func(item): return item.card.begins_with("erlang")).map(func(item): return item.card) == ["erlang_awakened"], "凑够三张合成觉醒")
	state.pool.take("tiger", state.pool.left("tiger"))
	_check(state.debug_card("tiger").ok() and state.hand[-1].card == "tiger" and state.pool.counts.tiger == 0, "牌库里没有：凭空给，牌库还是 0")
	state.pool.take("soldier", state.pool.left("soldier") - 1)
	state.debug_card("soldier_awakened")
	_same([state.hand[-1].card, state.pool.counts.soldier], ["soldier_awakened", 0], "觉醒的：牌库里只有 1 张就拿 1 张")
	var growth: String = CardDB.all_derived().keys()[0]
	var counts := state.pool.counts.duplicate()
	_check(state.debug_card(growth).ok() and state.hand[-1].card == growth and state.pool.counts == counts, "衍生卡：不动牌库")
	_same([state.debug_card("nothing").reason, state.debug_card("protein").reason], ["unknown", "unknown"], "不是卡牌的不给")
	_same(record.data.header.debug, true, "文件头记 debug")
	_replays(record, "拿一张牌")


## 给一条指定的天赋：来源是调试、是额外的天赋，拿出天赋池；再给同一条、认不得的不行；指定下一次天赋：下一次摆天赋时第一张是它
## （不管品质），用掉就没了；已经有了的不能指定；存读还在；记进记录、重演对得上
func _test_talents() -> void:
	_groups += 1
	var made := _recorded(65)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	var state := run.player
	var given := "t012"
	var out := state.debug_talent(given)
	_check(out.ok() and out.events[0] == {"type": "talent", "talent": given, "source": {"kind": "debug", "id": ""}}, "给一条天赋：来源是调试")
	_same([run.extra_talents().map(func(e): return e.id), state.talent_pool.left(given), state.talent_picks()], [[given], 0, 0],
		"是额外的天赋，拿出了天赋池，不占座")
	_same([state.debug_talent(given).reason, state.debug_talent("t999").reason, state.debug_next_talent(given).reason],
		["unavailable", "unknown", "unavailable"], "已经有了的、认不得的不行")
	# 指定一条彩色的（第 1 次天赋不一定是这个品质，也不一定能出）
	var forced: String = TalentDB.solo().keys().filter(func(id): return int(TalentDB.talent(id).quality) == 3 and id != given)[0]
	_check(state.debug_next_talent(forced).ok() and state.next_talent == forced, "指定下一次天赋")
	_same(RunState.from_dict(_json(state.to_dict()), state.config).next_talent, forced, "存读还在")
	run.debug_win()
	run.debug_win()
	var offer := state.talent_offer()
	var shown: Array = offer.slots.map(func(slot): return slot[0])
	_check(shown[0] == forced and state.next_talent == "" and not forced in shown.slice(1), "第 3 回合摆出的第一张是它，用掉了：%s" % [shown])
	_same(offer.slots.reduce(func(n, slot): return n + slot.size(), 0), RunState.TALENT_OFFER, "照样摆 6 张")
	_replays(record, "天赋")


## 代打：停在第 N 回合刚开始，天赋、事件自己处理；记一笔代打的标记（文件头记 debug），之后机器人的每一步照常记，重演对得上；
## 和不记标记、一个回合一个回合打（play_round，演示用的同一个入口）的结果相同；代打到最后一局结束了就停；不在后面的回合不行
func _test_bot() -> void:
	_groups += 1
	var made := _recorded(66)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	var out := RunBot.new(run.player).take_over(run, 6)
	_check(out.ok() and run.player.turn == 6 and run.picked < 0 and run.player.talents.size() == 1 and run.player.event_log.size() == 1,
		"代打到第 6 回合：停在回合开始，第 3 回合的天赋、第 5 回合的事件处理了（实际第 %d 回合）" % run.player.turn)
	_same([record.data.rounds[0].ops[0].op, record.data.rounds[0].ops[0].args, record.data.header.debug], ["debug_bot", [6], true],
		"记一笔代打的标记，文件头记 debug")
	_check(record.data.rounds.size() == 6 and record.data.rounds.slice(0, 5).all(func(r): return r.battles.size() == 1), "每个回合照常记、照常开战")
	_replays(record, "代打")
	var plain := AdventureRun.new(RunConfig.for_adventure(66))
	plain.begin()
	var bot := RunBot.new(plain.player)
	while plain.player.turn < 6:
		bot.play_round(plain)
	_same(_json(run.to_dict()), _json(plain.to_dict()), "和一个回合一个回合打的结果相同")
	_same(run.debug_bot(6).reason, "invalid", "代打到的回合要在后面")
	RunBot.new(run.player).take_over(run, run.rounds() + 1)
	_check(run.end != "", "代打到最后：这一局结束了（%s）" % run.end)
	_same(record.data.header.end, run.end, "记录也结束了")
	_replays(record, "代打到最后")
