extends "res://tests/versus_net_tests.gd"
## 多人的对局记录（VersusRecord，格式见 docs/design/save-data.md 第 5 节）：正常的一局、换过人的、房主重开过的、没打完的，都记下来、读回来、
## 重演核对；对不上时说得出第几回合、哪个座位；文件里没有真人的编号、密码；清理、留着、只读文件头。
## 用的是 versus_net_tests 的那一桌（Table：房主、客户端、假的战斗时长）。真的走网络、杀掉房主的在 just versus-lan 里。

const NAME := "^\\d{8}-\\d{4}-(over|abandon)(-\\d+)?(-keep)?\\.json\\.gz$"

var _dir := TestFiles.path("records/versus_logic")


func run() -> Array[String]:
	_prefix = "[versus-record] "
	var old_save := VersusSave.path
	var old_dir := VersusRecord.dir
	VersusSave.path = TestFiles.path("versus_record.json")
	VersusRecord.dir = _dir
	for test in [_test_plain, _test_people, _test_restart, _test_restart_unknown, _test_new_bots, _test_mismatch, _test_replayable, _test_abandon, _test_files, _test_format]:
		_groups += 1
		_empty_dir()
		test.call()
	_empty_dir()
	VersusSave.path = old_save
	VersusRecord.dir = old_dir
	print("多人的对局记录：%d 组" % _groups)
	return failures


func _empty_dir() -> void:
	VersusSave.clear()
	if DirAccess.dir_exists_absolute(_dir):
		for name in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(name))


## 写文件的一桌
func _written(humans: int, players := 6, password := "") -> Table:
	var table := Table.new()
	table.host.persist = true
	for i in humans:
		table.add(i)
	if players == 6:
		table.ask(table.players[0], "set_players", [6])
	if password:
		table.ask(table.players[0], "set_password", [password])
	table.start()
	return table


func _until(table: Table, turn: int, phase: String) -> void:
	while table.host.run.phase != VersusRun.OVER and (table.host.run.turn < turn or table.host.run.phase != phase):
		table.tick(table.step())
		table.play()


func _current() -> Dictionary:
	return VersusRecord.read(RecordFiles.current_path(_dir))


## 重演都对得上
func _replays(record: Dictionary, label: String) -> Dictionary:
	var result := VersusRecord.replay(record)
	_check(result.ok, "%s应能重演：第 %d 回合、座位 %d：%s" % [label, result.turn, result.seat, result.reason])
	return result


func _ops(record: Dictionary, op: String) -> Array:
	var found := []
	for round in record.rounds:
		found.append_array(round.ops.filter(func(e): return e.op == op))
	return found


## 整个文件（解开的文字）里没有编号、密码
func _clean_text(path: String, label: String) -> void:
	var text := RecordFiles.text(path)
	_check(text != "" and not text.contains("device-secret") and not text.contains("letmein"), "%s的文件里不应有编号、密码" % label)


## 新的人机：开局时定，房主重开、开关关掉之后，每个座位还是同一种、性格一样，和没重开的一局打得一样；记录能重演
func _test_new_bots() -> void:
	var was := [GameSettings.dev_mode, GameSettings.new_bots]
	GameSettings.dev_mode = false
	GameSettings.new_bots = true
	_same(_written(1).host.run.bots, "", "开发模式关着：RunBot")
	var ends := []
	for restarts in [[], [3, 5]]:
		_empty_dir()
		GameSettings.dev_mode = true
		var table := _written(1)
		_same(table.host.run.bots, VersusRun.NEW_BOTS, "开着：新策略")
		GameSettings.dev_mode = false  # 开了局再关，这一局不变
		for turn in restarts:
			_idle(table, turn)
			table.pass_(6)  # 人机做到一半
			var before := _bots(table.host.run)
			_check(before.size() == 5 and before.all(func(b): return b[1]), "第 %d 回合都是新的：%s" % [turn, before])
			table.host.run.persist = false  # 就像进程没了
			table.host.record.persist = false
			table = Table.new(true)
			var owner := table.add(0)
			table.ask(owner, "ready", [true])
			table.ask(owner, "start")
			_idle(table, turn)
			_same(_bots(table.host.run), before, "第 %d 回合重开，每个座位的人机、性格一样" % turn)
		_idle(table, 99)
		var record := VersusRecord.read(table.host.record.path)
		_replays(record, "新的人机%s" % ("，重开过" if restarts else ""))
		_same(_ops(record, "resume").size(), restarts.size(), "重开了几次")
		_check(record.rounds.all(func(r): return r.start.bots == VersusRun.NEW_BOTS), "每回合都记着是哪一种")
		ends.append(record.header.seats.map(func(s): return [s.rank, s.life, s.out_turn, s.lineup]))
	_same(ends[1], ends[0], "重开过的和没重开的结果一样")
	GameSettings.dev_mode = was[0]
	GameSettings.new_bots = was[1]


## 真人什么都不做（出手的时刻就不会因为重开而变），走到第 turn 回合的备战或者打完
func _idle(table: Table, turn: int) -> void:
	while table.host.run.phase != VersusRun.OVER and (table.host.run.turn < turn or table.host.run.phase != VersusRun.BUILD):
		table.tick(table.step())


## 备战里每个人机座位是哪一种、什么性格
func _bots(run: VersusRun) -> Array:
	return run.alive().filter(func(s): return s.is_bot()).map(func(s):
		var bot := run._new_bot(s)
		return [s.index, bot is VersusBot, bot.traits if bot is VersusBot else {}])


## 正常的一局：两个真人、别的人机，打完写成正式文件；内容和这一局对得上；接着记和不记，这一局一样
func _test_plain() -> void:
	var table := _written(2, 6, "letmein")
	_until(table, 1, VersusRun.BATTLE)
	var early := _current()
	_same([early.header.end, early.header.turn, early.rounds.size(), early.rounds[0].fights.size()], ["", 1, 1, 3], "开战时写了一次 current.json")
	_clean_text(RecordFiles.current_path(_dir), "正在打的")
	_until(table, 99, "")
	var run := table.host.run
	var files := VersusRecord.files()
	_same([run.phase, files.size(), FileAccess.file_exists(RecordFiles.current_path(_dir))], [VersusRun.OVER, 1, false], "打完：一个正式文件，current.json 删掉")
	if files.is_empty():
		return
	_check(RegEx.create_from_string(NAME).search(files[0]) != null and "-over" in files[0], "文件名：" + files[0])
	var path := _dir.path_join(files[0])
	_same(table.host.record.path, path, "房主知道是哪个文件")
	_clean_text(path, "打完的")
	var record := VersusRecord.read(path)
	var h: Dictionary = record.header
	_same([h.format, h.game_version, h.battle_version, h.state_version, h.fingerprint, h.protocol, h.mode, h.seed, h.players, h.people, h.end, h.turn, h.mine],
		[VersusRecord.FORMAT, GameVersion.number(), BattleSim.VERSION, RunState.VERSION, GameVersion.versus_fingerprint(), VersusWire.PROTOCOL, "versus",
		str(SEED), 6, 2, "over", run.turn, [0]], "文件头")
	_check(h.started != "" and h.ended >= h.started, "开始和结束的时间")
	_same(h.seats.map(func(s): return [s.who, s.name, s.rank, s.life, s.out_turn]),
		run.seats.map(func(s): return ["p%d" % (s.index + 1) if s.index < 2 else "", s.name, s.rank, s.life, s.out_turn]), "每个座位是谁、第几名")
	_same(h.seats.map(func(s): return [s.level, s.talents, s.earned, s.value, s.tally]), run.seats.map(func(s):
		return [s.state.level, s.state.talents.map(func(t): return t.id), s.earned, VersusRun.lineup_value(s.state.lineup() if s.alive else s.lineup), s.tally()]),
		"名次表的几样，出局的座位也有")
	_check(h.seats.all(func(s): return s.talents.size() > 0 and s.value > 0 and s.earned > 50), "都不是空的")
	_same(h.seats.map(func(s): return s.tally.win + s.tally.loss + s.tally.draw), h.seats.map(func(s): return s.out_turn if s.out_turn else h.turn), "战绩：活着的每回合一场")
	_same(VersusRecord.read_header(path), h, "只读文件头和整个读的一样")
	_same(record.rounds.map(func(r): return r.turn), range(1, run.turn + 1), "每回合一项")
	_same(record.rounds.map(func(r): return [r.pairing.pairs, r.pairing.mirror]), run.history.map(func(p): return [p.pairs, p.mirror]), "配对")
	_check(record.rounds.any(func(r): return not r.pairing.mirror.is_empty() and r.fights[-1].mirror), "有镜像的回合")
	_same(record.rounds[-1].after.map(func(a): return a.life), run.seats.map(func(s): return s.life), "最后的生命")
	_same(record.rounds.reduce(func(sum, r): return sum + r.outs.size(), 0), run.seats.filter(func(s): return s.out_turn > 0).size(), "谁出局")
	_check(_ops(record, "auction_award").all(func(e): return e.auto and CardDB.has(e.card)) and _ops(record, "auction_award").size() > 0, "拍卖分的结果")
	# 机器人从商店直接摆上场，记的是 drop
	_check(_ops(record, "drop").size() > 0 and _ops(record, "drop").all(func(e): return not e.has("auto") and CardDB.has(e.card)), "买牌记了是哪张")
	_check(_ops(record, "bid").size() > 0 and _ops(record, "ready").size() > 0, "出价、准备也记")
	var result := _replays(record, "正常的一局")
	_same([result.rounds, result.fights], [run.turn, record.rounds.reduce(func(sum, r): return sum + r.fights.size(), 0)], "每回合、每场都核对了")
	# 接着记不改这一局：同一个种子的人机局，记和不记打出来一样
	var ends := [true, false].map(func(watched):
		var game := VersusRun.new(RunConfig.for_versus(5, 6), Versus.fake_seconds)
		if watched:
			VersusRecord.begin(game, "", false)
		game.begin()
		while game.turn < 5:
			Versus.step(game)
		return JSON.stringify(game.snapshot))
	_check(ends[0] == ends[1], "记录只是旁观")


## 换过人的：掉线、换成人机、他回来、别人接管，到点替人选的，暂停、提前结束
func _test_people() -> void:
	var table := _written(4)
	var owner := table.players[0]
	var run := table.host.run
	_until(table, 3, VersusRun.BUILD)
	table.cut(table.players[1])
	table.ask(owner, "to_bot", [1])
	_until(table, 4, VersusRun.BUILD)
	table.connect_(table.players[1])
	_same(run.seats[1].who, Table.id(1), "回来了，还给他")
	table.cut(table.players[2])
	table.pass_(1)
	_until(table, 5, VersusRun.BUILD)
	var stranger := table.add(7)
	_same([table.ask(owner, "pause"), table.ask(owner, "unpause"), table.ask(owner, "give", [stranger.client.no, 2])], ["", "", ""], "暂停、观战的人接管掉线的座位")
	_until(table, 6, VersusRun.BUILD)
	for i in [0, 1, 2, 3]:  # 都走了，提前结束
		run.leave(i)
	_same(run.finish().reason, "", "提前结束")
	var record := VersusRecord.read(table.host.record.path)
	_same([record.header.people, record.header.end], [5, "over"], "坐过五个真人")
	_same(_ops(record, "take_over").map(func(e): return [e.seat, e.args[0], e.args[1]]), [[1, "p2", "玩家1"], [2, "p5", "玩家7"]], "回来的还是原来的代号，新来的是新的")
	_same(_ops(record, "to_bot").map(func(e): return e.seat), [1], "换成人机")
	_same([_ops(record, "pause").size(), _ops(record, "unpause").size(), _ops(record, "finish").size()], [1, 1, 1], "暂停、继续、提前结束")
	_check(_ops(record, "leave").size() >= 6, "掉线的")
	_clean_text(table.host.record.path, "换过人的")
	_replays(record, "换过人的一局")
	# 一个真人什么都不做，别人都是人机：天赋到点替他选
	var alone := VersusRun.new(RunConfig.for_versus(3, 6), Versus.fake_seconds, [{"who": "device-secret-0", "name": "发呆的", "avatar": "tiger"}])
	var watched := VersusRecord.begin(alone, "device-secret-0", false)
	alone.begin()
	while alone.turn < 6:
		Versus.step(alone)
	_same(_ops(watched.data, "choose_talent").filter(func(e): return e.seat == 0).map(func(e): return e.get("auto", false)), [true], "到点替他选的标着自动")
	_replays(RecordFiles.parse_any(JSON.stringify(watched.data)), "有人发呆的一局")
	# 掉线让备战提前结束（等满 away 秒）、很快又回来（不提前）：重演不看时间，都对得上
	var people := range(2).map(func(i): return {"who": "device-secret-%d" % i, "name": "玩家%d" % i, "avatar": "tiger"})
	var shaky := VersusRun.new(RunConfig.for_versus(4, 6), Versus.fake_seconds, people)
	watched = VersusRecord.begin(shaky, "device-secret-0", false)
	shaky.begin()
	var lengths := []
	for away in [3.0, 60.0]:
		while shaky.phase != VersusRun.BUILD:
			Versus.step(shaky)
		_same(shaky.act(0, "ready", [true]).reason, "", "准备")
		shaky.leave(1)
		var start := shaky.time
		while shaky.phase == VersusRun.BUILD:
			if not shaky.seats[1].online and shaky.time - start >= away:
				shaky.rejoin(1)
			shaky.advance(maxf(shaky._outside, 0.0) + 0.5)
		lengths.append(shaky.fights.size() > 0 and shaky.deadline > 0 and shaky.phase_start - start < shaky.build_seconds(shaky.turn) - 1)
		if not shaky.seats[1].online:
			shaky.rejoin(1)
	_same(lengths, [false, true], "很快回来的走满，没回来的提前开战")
	while shaky.turn < 4:
		Versus.step(shaky)
	_replays(RecordFiles.parse_any(JSON.stringify(watched.data)), "有人掉线、提前开战的一局")


## 房主重开：备战中途、开战之后各停一次，换过人的代号对得上，接着同一份记，打完能重演
func _test_restart() -> void:
	var table := _written(3)
	_until(table, 3, VersusRun.BUILD)
	table.cut(table.players[2])
	table.ask(table.players[0], "to_bot", [2])
	table.pass_(3)
	table.play()
	table.host.run.persist = false  # 就像进程没了：之后不再写
	table.host.record.persist = false
	var again := Table.new(true)
	_same(again.host.record.data.rounds.map(func(r): return r.turn), [1, 2, 3], "接着同一份记")
	var owner := again.add(0)
	var one := again.add(1)
	var two := again.add(2)
	_same(again.host.run.seats[2].who, Table.id(2), "人机代打的还给原来的人")
	for p in [owner, one, two]:
		again.ask(p, "ready", [true])
	_same(again.ask(owner, "start"), "", "接着打")
	_until(again, 4, VersusRun.BATTLE)
	again.pass_(1)
	_same(_current().rounds[-1].fights.size() > 0, true, "这一回合开过战了")
	again.host.run.persist = false
	again.host.record.persist = false
	var third := Table.new(true)
	owner = third.add(0)
	third.ask(owner, "ready", [true])
	_same([third.ask(owner, "start"), third.ask(owner, "to_bot", [1])], ["", ""], "没等人就接着打，把没回来的换成人机")
	_until(third, 7, VersusRun.BUILD)
	third.host.run.leave(0)
	third.host.run.leave(2)
	third.host.run.finish()
	var record := VersusRecord.read(third.host.record.path)
	_same(_ops(record, "resume").size(), 2, "重开了两次")
	_same([record.header.people, record.header.seats.slice(0, 3).map(func(s): return s.who), record.header.mine], [3, ["p1", "", "p3"], [0]], "代号没有乱")
	_same(record.rounds.map(func(r): return r.turn), range(1, record.header.turn + 1), "一个回合一项，不重复")
	_clean_text(third.host.record.path, "重开过的")
	_replays(record, "房主重开过的一局")


## 重开时 current.json 不是这一局的（没有、别的种子、别的回合）：原来的记成没打完，从这一回合重新记
func _test_restart_unknown() -> void:
	var table := _written(1)
	_until(table, 3, VersusRun.BUILD)
	table.host.run.persist = false
	table.host.record.persist = false
	var saved := _current()
	saved.header.seed = "7"
	TestFiles.write(RecordFiles.current_path(_dir), JSON.stringify(saved))
	var again := Table.new(true)
	_same([VersusRecord.files().size(), _current().rounds.map(func(r): return r.turn)], [1, [3]], "别的一局记成没打完，从这一回合记起")
	var owner := again.add(0)
	again.ask(owner, "ready", [true])
	again.ask(owner, "start")
	_until(again, 5, VersusRun.BUILD)
	_replays(_current(), "从第 3 回合记起的")


## 改一处就对不上，说得出第几回合、哪个座位
func _test_mismatch() -> void:
	var game := VersusRun.new(RunConfig.for_versus(2, 6), Versus.fake_seconds)
	var watched := VersusRecord.begin(game, "", false)
	game.begin()
	while game.turn < 6:
		Versus.step(game)
	var text := JSON.stringify(watched.data)
	var broken := func(change: Callable) -> Array:
		var record := RecordFiles.parse_any(text)
		change.call(record.rounds)
		var result := VersusRecord.replay(record)
		return [result.ok, result.turn, result.seat]
	_replays(RecordFiles.parse_any(text), "没改过的")
	_same(broken.call(func(r): r[2].start.seats[4].state.gold += 1), [false, 3, 4], "回合开始时的金币")
	_same(broken.call(func(r): r[1].after[3].life -= 1), [false, 2, 3], "打完之后的生命")
	_same(broken.call(func(r): r[3].start.pool.counts.tiger += 1), [false, 4, -1], "牌库")
	_same(broken.call(func(r): r[1].lineups[2].pop_back()), [false, 2, 2], "开战时的阵容")
	var fight: Dictionary = watched.data.rounds[0].fights[1]
	_same(broken.call(func(r): r[0].fights[1].result = "draw" if fight.result != "draw" else "win"), [false, 1, fight.a], "一场的结果")
	var award: Dictionary = _ops(watched.data, "auction_award")[0]
	_same(broken.call(func(r): r[4].ops.filter(func(e): return e.op == "auction_award")[0].args[1] += 1), [false, 5, award.seat], "拍卖付的钱")
	_same(broken.call(func(r): r[0].ops.remove_at(r[0].ops.find_custom(func(e): return e.op == "drop" and e.args[0][0] == RunState.SHOP))).slice(0, 2), [false, 1], "少一步买牌")


func _test_replayable() -> void:
	var game := VersusRun.new(RunConfig.for_versus(2, 6), Versus.fake_seconds)
	var watched := VersusRecord.begin(game, "", false)
	game.begin()
	var why := func(change: Callable) -> String:
		var record: Dictionary = watched.data.duplicate(true)
		change.call(record)
		return VersusRecord.replayable(record)
	_same([why.call(func(_r): pass), why.call(func(r): r.header.battle_version += 1), why.call(func(r): r.header.state_version += 1),
		why.call(func(r): r.rounds.clear()), why.call(func(r): r.rounds[0].fingerprint = "x"),
		why.call(func(r): r.rounds[0].ops.append({"op": "resume", "fingerprint": "x"}))], ["", "battle", "state", "empty", "data", "mixed"], "能不能重演")


## 没打完的：开了新的一局、存档接不上了；一个回合都没记到的不写
func _test_abandon() -> void:
	var table := _written(1)
	_until(table, 2, VersusRun.BATTLE)
	table.host.close()
	VersusRecord.sweep()
	_same(VersusRecord.files(), [], "存档还能继续：不算没打完")
	VersusSave.clear()
	VersusRecord.sweep()
	_same([VersusRecord.files().size(), FileAccess.file_exists(RecordFiles.current_path(_dir))], [1, false], "存档没有了：写成没打完的")
	var record := VersusRecord.read(_dir.path_join(VersusRecord.files()[0]))
	_check("-abandon" in VersusRecord.files()[0] and record.header.ended != "", "文件名带着没打完")
	_same(record.header.seats.map(func(s): return s.tally.win + s.tally.loss + s.tally.draw), range(6).map(func(_i): return 1), "战绩写到当时为止")
	_same([record.header.end, record.header.turn, VersusRecord.my_rank(record.header), record.rounds[-1].after], ["abandon", 2, 0, []], "停在第 2 回合的战斗里，没有名次")
	_replays(record, "没打完的一局")
	_written(1)
	_written(1)
	_same(VersusRecord.files().map(func(n): return "-abandon" in n), [true, true], "开了新的一局：上一局写成没打完的")
	_empty_dir()
	TestFiles.write(RecordFiles.current_path(_dir), JSON.stringify({"header": record.header, "rounds": []}))
	VersusRecord.abandon()
	_same(DirAccess.get_files_at(_dir).size(), 0, "一个回合都没有的不写")
	# 名次表的先后：还活着的按生命在前面，出局的按名次
	_same(VersusRecord.ranking([{"rank": 6, "life": -3}, {"rank": 0, "life": 40}, {"rank": 5, "life": -1}, {"rank": 0, "life": 70}, {"rank": 0, "life": 40}]), [3, 1, 4, 2, 0], "名次表的先后")
	var ranks := [{"rank": 6}, {"rank": 0}, {"rank": 1}]
	_same([[0], [0, 1], [0, 2], []].map(func(mine): return VersusRecord.my_rank({"mine": mine, "seats": ranks})), [6, 0, 1, -1], "自己第几名")


## 清理和留着：规矩和冒险的是同一份（RecordFiles），这里只核对多人的目录也走它、不碰冒险的
func _test_files() -> void:
	var adventure := RunRecord.files().size()
	var small := {"header": {"mode": "versus", "format": VersusRecord.FORMAT, "end": "over", "ended": ""}, "rounds": [{"turn": 1, "ops": []}]}
	var kept := ""
	for i in RecordFiles.LIMIT + 2:
		small.header.ended = "2026-01-%02dT%02d:00:00" % [i / 24 + 1, i % 24]
		var path := RecordFiles.store(_dir, small)
		if i == 0:
			kept = RecordFiles.set_kept(path, true)
	var files := VersusRecord.files()
	_same([files.size(), kept.get_file() in files, files[0]], [RecordFiles.LIMIT + 1, true, "20260105-0500-over.json.gz"], "留最近 100 局，留着的不算")
	_same(RunRecord.files().size(), adventure, "不碰冒险的记录")
	# 别人的文件放进来就是一局记录
	DirAccess.copy_absolute(_dir.path_join(files[0]), _dir.path_join("20991231-0000-over.json.gz"))
	_same(VersusRecord.files()[0], "20991231-0000-over.json.gz", "放进来的也列出来")


## 只读当前格式；冒险的记录、坏的文件认得出来；名字里写着像回合开头的文字也不会认错
func _test_format() -> void:
	var name := '怪名字,"rounds":['
	var record := {"header": {"mode": "versus", "format": VersusRecord.FORMAT, "end": "over", "ended": "2026-01-01T00:00:00", "seats": [{"name": name}]}, "rounds": [{"turn": 1}]}
	var path := RecordFiles.store(_dir, record)
	_same([VersusRecord.read_header(path).seats[0].name, VersusRecord.read(path).rounds.size(), VersusRecord.format_of(path)], [name, 1, VersusRecord.FORMAT], "读文件头")
	record.header.format += 1
	path = RecordFiles.store(_dir, record)
	_same([VersusRecord.read(path), VersusRecord.read_header(path), VersusRecord.format_of(path)], [{}, {}, VersusRecord.FORMAT + 1], "别的格式：读不了，说得出是第几个")
	record.header.mode = "adventure"
	path = RecordFiles.store(_dir, record)
	_same([VersusRecord.read(path), VersusRecord.read_header(path), VersusRecord.format_of(path)], [{}, {}, 0], "冒险的记录不认")
	var broken := _dir.path_join("20260101-0000-over-9.json.gz")
	TestFiles.write(broken, "不是压缩的")
	_same([VersusRecord.read_header(broken), VersusRecord.read_header(_dir.path_join("没有.json.gz"))], [{}, {}], "坏的、没有的")
