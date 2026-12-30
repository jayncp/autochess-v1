extends "res://tests/run_state_tests.gd"
## 调试工具的测试（逻辑的那几条）：
## 调试控制台的每一项各做一次，状态对，做完文件头有 debug，整局重演对得上；赢、输这一回合（不开战，走平常的结算）；
## 拿一张牌（牌库里有就拿，没有就凭空给）、给一条指定的天赋、指定下一次天赋；机器人代打；从对局记录的某一回合接着打、"接着打"
## （接出来的一局记着 from、跟着存档走，不给局外的奖励，一步都没做就放弃的不写文件）；
## 构造对局（RunBuild，tests/builds/ 的每份脚本都跑得成、哪一步做不成报得清楚）。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。


func _init(prefix := "[debug-tools] ") -> void:
	super(prefix)


func run() -> Array[String]:
	_use_records("records/debug")
	RunSave.path = TestFiles.path("debug_run.json")
	_clean()
	_test_resources()
	_test_win_lose()
	_test_win_lose_rules()
	_test_cards()
	_test_talents()
	_test_bot()
	_test_continue()
	_test_continue_rewards()
	_test_continue_retries()
	_test_continue_rules()
	_test_builds()
	_test_build_errors()
	_clean()
	_restore_records()
	print("调试工具：%d 组" % _groups)
	return failures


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
	run.foes = run._draw_boss()
	var life := run.player.life
	run.debug_lose()
	_same([run.end, run.player.life], ["stop", life], "最后一个回合输了是止步，不扣生命")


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
	_same(RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config).next_talent, forced, "存读还在")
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


## 机器人打到第 6 回合，第 6 回合里加点金币、运营、选了对手，然后放弃（开了新的一局）：返回这一局停下时的状态和记录的路径
func _abandoned(seed_value: int) -> Array:
	var run := AdventureRun.start(seed_value)
	var bot := RunBot.new(run.player)
	while run.player.turn < 6:
		bot.play_round(run)
	run.player.debug_gold(7)
	bot.play(run)
	var stopped: Variant = _json(run.to_dict())
	RunRecord.abandon()
	AdventureRun.current = null
	return [stopped, RunRecord.dir.path_join(RunRecord.files()[0])]


## 状态（to_dict）去掉 from 之后比较用的文字
static func _norm_state(state: Dictionary) -> String:
	var copy := state.duplicate(true)
	copy.erase("from")
	return RecordFiles.norm(copy)


## 从记录的某一回合接着打：接出来的状态和那一回合的 start 除了 from 逐项相同，from 是原记录和那一回合，写了存档；
## 新的记录从那个回合记起、from 对、debug 一律是真；打到底能重演；
## 从接出来的记录再接一次，from 换成指向它的（不沿用读出来的旧的）；接出来的一局一步都没做就放弃，不写文件；
## "接着打"回到记录停下的那一刻（状态除了 from 逐项相同），重做的每一步记进新的记录；有正在打的一局（做过事）时把它记成放弃
func _test_continue() -> void:
	_groups += 1
	_clean()
	var made := _abandoned(67)
	var stopped: Variant = made[0]
	var path: String = made[1]
	var record := RunRecord.read(path)
	_same([record.header.end, record.rounds.size()], ["abandon", 6], "放弃的记录记到第 6 回合")
	_same(record.rounds.map(func(r): return RunRecord.can_continue(record, r)), ["", "", "", "", "", ""], "每个回合都能接")
	var run := AdventureRun.start_from(record, record.rounds[3], path.get_file())
	_same(_norm_state(run.to_dict()), RecordFiles.norm(record.rounds[3].start), "接出来的和第 4 回合的 start 一样（除了 from）")
	_same(run.from, {"file": path.get_file(), "turn": 4}, "接出来的一局记着 from：原记录和第 4 回合")
	_check(AdventureRun.current == run and RunSave.check() == "" and RecordFiles.norm(RunSave.load_run().to_dict()) == RecordFiles.norm(run.to_dict()),
		"放进 current、写了存档")
	var current := RunRecord.read(RunRecord.current_path())
	_same([current.header.from, current.rounds[0].turn, current.rounds.size()], [{"file": path.get_file(), "turn": 4}, 4, 1],
		"新的记录从第 4 回合记起，from 是原记录和第 4 回合")
	_same(current.rounds[0].start.get("from"), {"file": path.get_file(), "turn": 4}, "新的记录里回合开始时的状态带着 from")
	var bot := RunBot.new(run.player)
	while run.end == "":
		bot.play_round(run)
	var second := RunRecord.dir.path_join(RunRecord.files()[0])
	var finished := RunRecord.read(second)
	_same([finished.header.from, finished.rounds[0].turn, finished.header.end], [{"file": path.get_file(), "turn": 4}, 4, run.end],
		"打到底：写成正式文件，from 还在")
	var replayed := RunRecord.replay(finished)
	_check(replayed.ok, "接出来的记录能重演：%s" % replayed)
	_check(FileAccess.file_exists(path), "原记录还在、没动")
	# 从接出来的记录再接一次：读出来的状态里是旧的 from，换成指向这一份
	_same(finished.rounds[2].start.get("from"), {"file": path.get_file(), "turn": 4}, "接出来的记录里的状态带着旧的 from")
	var count := RunRecord.files().size()
	run = AdventureRun.start_from(finished, finished.rounds[2], second.get_file())
	_same([run.player.turn, run.from, RunRecord.read(RunRecord.current_path()).header.from], [6, {"file": second.get_file(), "turn": 6},
		{"file": second.get_file(), "turn": 6}], "再接一次：from 指向上一份")
	_same(RunSave.load_run().from, run.from, "from 跟着存档走（保存并退出、继续之后还在）")
	# 一步都没做就放弃（又接了一次）：不写文件，直接丢掉；做过事（运营、选了对手，写进了 current.json）再放弃：记成放弃
	run = AdventureRun.start_from(finished, finished.rounds[2], second.get_file())
	_same(RunRecord.files().size(), count, "接出来的一局一步都没做就放弃：不写文件")
	RunBot.new(run.player).play(run)
	# "接着打"：有正在打的一局（上面那一局，做过一步）时它记成放弃；回到记录停下的那一刻
	var last: Dictionary = record.rounds[-1]
	_check(RunRecord.redoable(record, last), "最后一个回合的操作重做得下去")
	run = AdventureRun.start_from(record, last, path.get_file(), true)
	_same(RunRecord.files().size(), count + 1, "正在打的那一局（做过一步）记成放弃")
	_same(_norm_state(run.to_dict()), _norm_state(stopped), "接着打：和记录停下时逐项相同（除了 from）")
	var redone: Array = RunRecord.read(RunRecord.current_path()).rounds[0].ops.map(func(e): return e.op)
	_same(redone, RunRecord.redo_ops(last).map(func(e): return e.op), "重做的每一步记进新的记录")
	# "接着打"重做的几步算做过事：放弃时照样记成放弃
	count = RunRecord.files().size()
	RunRecord.abandon()
	_same(RunRecord.files().size(), count + 1, "接着打之后放弃：重做的几步算做过事，记成放弃")
	# 原记录没用过调试：接出来的记录 debug 也是真
	var clean := record.duplicate(true)
	clean.header.debug = false
	AdventureRun.start_from(clean, clean.rounds[3], path.get_file())
	_same(RunRecord.read(RunRecord.current_path()).header.debug, true, "原记录没用过调试：接出来的记录 debug 也是真")
	AdventureRun.current = null
	_clean()


## "接着打"：这一回合的两种重来照原样重做（记录里重打了几次从操作里数），用掉的次数照算、写进存档；"从这里开始"是回合开始，次数是满的
func _test_continue_retries() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(70)
	var bot := RunBot.new(run.player)
	while run.end == "":
		bot.play(run)
		run.battle()
		if run.fight.result != "win":
			break
		run.settle()
	_check(run.fight.get("result", "win") != "win", "要有一场没赢（换个种子）")
	run.rewind()
	run.battle()
	run.retry()
	RunRecord.abandon()
	AdventureRun.current = null
	var path: String = RunRecord.dir.path_join(RunRecord.files()[0])
	var record := RunRecord.read(path)
	var last: Dictionary = record.rounds[-1]
	_same(RunRecord.redos(last), {"rewind": 1, "retry": 1, "rematch": 0}, "这一回合调整阵容、重来这回合各一次")
	run = AdventureRun.start_from(record, last, path.get_file(), true)
	_same([run.retries_used, run.retries_left(), run.snapshot.retries_used, RunSave.load_run().retries_used], [2, -1, 2, 2],
		"接着打：用掉的照算（简单不限），写进存档")
	_same(AdventureRun.start_from(record, last, path.get_file()).retries_used, 0, "从这里开始：回合开始，次数是满的")
	AdventureRun.current = null
	_clean()


## 接出来的一局不给局外的奖励：打到结束，钻石不加、这一档的战绩（开了几局、最远的回合、通关）不变；结算页用的概况里带着 from。
## 不是接出来的一局照常记（对照）
func _test_continue_rewards() -> void:
	_groups += 1
	_clean()
	var path: String = _abandoned(69)[1]
	var record := RunRecord.read(path)
	# 进度存档从空的开始（这一档没打过、没有钻石），测完换回来
	var saved := FileAccess.get_file_as_string(SaveData.path)
	TestFiles.write(SaveData.path, JSON.stringify({"version": SaveData.VERSION, "levels": {}}))
	SaveData.load()
	var run := AdventureRun.start_from(record, record.rounds[1], path.get_file())
	var bot := RunBot.new(run.player)
	while run.end == "":
		bot.play_round(run)
	_check(run.diamond_total() > 0, "这一局要挣到钻石（换个种子）：%d 个，打到第 %d 回合" % [run.diamond_total(), run.player.turn])
	_same([SaveData.adventure_stats("easy"), SaveData.diamonds()], [{"played": 0, "cleared": 0, "best": 0}, 0], "接出来的一局：战绩、钻石都不变")
	_same(run.summary().from, run.from, "结算页用的概况里带着 from")
	AdventureRun.start(69)
	_same(SaveData.adventure_stats("easy"), {"played": 1, "cleared": 0, "best": 1}, "不是接出来的一局照常记")
	if saved:
		TestFiles.write(SaveData.path, saved)
	else:
		DirAccess.remove_absolute(SaveData.path)
	SaveData.load()
	AdventureRun.current = null
	_clean()


## 能不能接（同读档的规则）：对局状态的版本旧了、新了，战斗规则变了，有认不得的卡；"接着打"做不下去时 redoable 为假
## （接的时候停在回合开始）；最后那一笔开战不重做
func _test_continue_rules() -> void:
	_groups += 1
	_clean()
	var path: String = _abandoned(68)[1]
	var record := RunRecord.read(path)
	var cases := [["old", func(r): r.rounds[1].start.player.version = RunState.VERSION - 1],
		["newer", func(r): r.rounds[1].start.player.version = RunState.VERSION + 1],
		["rules", func(r): r.header.battle_version = 0],
		["old", func(r): r.rounds[1].start.player.hand.append({"card": "ghost", "tags": []})]]
	for c in cases:
		var copy := record.duplicate(true)
		c[1].call(copy)
		_same(RunRecord.can_continue(copy, copy.rounds[1]), c[0], "接不了：%s" % c[0])
	var broken := record.duplicate(true)
	broken.rounds[-1].ops.push_front({"op": "buy", "args": [99]})
	_check(not RunRecord.redoable(broken, broken.rounds[-1]), "重做不下去")
	var run := AdventureRun.start_from(broken, broken.rounds[-1], path.get_file())
	_same(_norm_state(run.to_dict()), RecordFiles.norm(broken.rounds[-1].start), "做不下去时停在回合开始")
	var fought := record.duplicate(true)
	fought.rounds[-1].ops.append({"op": "battle", "args": []})
	_same(RunRecord.redo_ops(fought.rounds[-1]).size(), RunRecord.redo_ops(record.rounds[-1]).size(), "最后那一笔开战不重做")
	_same(RunRecord.apply_op(run, "nothing", []).reason, "unknown_op", "不认得的操作")
	_same(RunRecord.apply_op(run, "debug_gold", []).reason, "bad_args", "参数的个数不对")
	AdventureRun.current = null
	_clean()


## tests/builds/ 的每份脚本都跑得成：文件头记 built 和 debug，重演对得上；停在回合中间的那份"接着打"回到停下的那一刻；
## 写成正式文件标着"留着"，不动正在打的 current.json；目录里已经有 LIMIT 局普通的记录时，写进去之后一份都不少
func _test_builds() -> void:
	_groups += 1
	_clean()
	var names := Array(DirAccess.get_files_at("res://tests/builds")).filter(func(n: String): return n.ends_with(".json"))
	_check(names.size() >= 6, "tests/builds/ 里有几份脚本")
	for name in names:
		var script: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/builds".path_join(name)))
		var built := RunBuild.run(script)
		if not built.ok:
			_check(false, "%s：第 %d 步没做成：%s" % [name, built.step, built.reason])
			continue
		var data: Dictionary = _json(built.record.data)
		_same([data.header.built, data.header.debug, data.header.end != ""], [script.name, true, true], "%s：文件头" % name)
		var replayed := RunRecord.replay(JsonIO.ints(data))
		_check(replayed.ok, "%s：重演对得上：%s" % [name, replayed])
	# 停在回合中间的：写成文件、接着打回到停下的那一刻
	var mid := RunBuild.run(JSON.parse_string(FileAccess.get_file_as_string("res://tests/builds/supply_mid.json")))
	var stopped := _norm_state(mid.run.to_dict())
	var filler := []
	for i in RecordFiles.LIMIT:
		var ended := "2026-01-01T%02d:%02d:00" % [i / 60, i % 60]
		filler.append(RunRecord._store({"header": {"end": "out", "ended": ended}, "rounds": [{"turn": 1, "ops": []}]}).get_file())
	FileAccess.open(RunRecord.current_path(), FileAccess.WRITE).store_string("{}")
	var path := RunRecord.store_kept(mid.record.data)
	_check(RecordFiles.kept(path) and FileAccess.file_exists(path) and FileAccess.file_exists(RunRecord.current_path()), "写成正式文件、标着留着，current.json 还在")
	var files := RunRecord.files()
	_same([files.size(), filler.filter(func(name): return not name in files)], [RecordFiles.LIMIT + 1, []],
		"目录里已经有 LIMIT 局普通的记录：写进去之后一份都不少")
	DirAccess.remove_absolute(RunRecord.current_path())
	var record := RunRecord.read(path)
	_check(RunRecord.redoable(record, record.rounds[-1]), "停在回合中间的能接着打")
	var run := AdventureRun.start_from(record, record.rounds[-1], path.get_file(), true)
	_same(_norm_state(run.to_dict()), stopped, "接着打回到脚本停下的那一刻（选了补给、还没办）")
	AdventureRun.current = null
	_clean()


## 脚本做不成时报第几步、为什么：写法不对（第 0 步）、操作做不成、代打到前面的回合、这一局中途结束了
func _test_build_errors() -> void:
	_groups += 1
	var cases := [
		[{"steps": []}, 0, "要有名字（name）"],
		[{"name": "x", "steps": [{"bot_to": 3, "win": 1}]}, 0, "第 1 步：要是 bot_to、bot、win、lose、op 里的一种"],
		[{"name": "x", "steps": [{"op": "debug_gold", "args": [5]}, {"op": "buy", "args": [99]}]}, 2, "buy 没做成（empty）"],
		[{"name": "x", "steps": [{"op": "fly", "args": []}]}, 1, "fly 没做成（unknown_op）"],
		[{"name": "x", "steps": [{"win": 1}, {"bot_to": 2}]}, 2, "代打停在第 2 回合（invalid）"],
		[{"name": "x", "steps": [{"lose": 2}, {"win": 1}]}, 2, "第 3 回合赢没做成（pending_talent）"],
		[{"name": "x", "steps": [{"op": "debug_event", "args": ["elite"]}, {"lose": 2}, {"op": "choose_talent", "args": [0]}, {"lose": 2},
			{"op": "choose_event", "args": [0]}, {"lose": 3}]}, 6, "第 5 回合这一局结束了（out）"],
	]
	for c in cases:
		var built := RunBuild.run(c[0])
		_same([built.ok, built.step, built.reason], [false, c[1], c[2]], "做不成：%s" % c[2])
